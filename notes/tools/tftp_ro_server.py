#!/usr/bin/env python3
"""Read-only TFTP server that answers from its listening port (69).

Why: Docker Desktop on Windows only forwards UDP replies that come from the published port.
Standard servers (tftpd-hpa, Tftpd64) answer from a new random port, so the client never
sees the data. Clients lock onto the port of the first reply, so replying from port 69 works.
Read requests only (no upload, no paths outside ROOT). Supports blksize/tsize options
(RFC 2347/2348/2349). One transfer per client address at a time; lock-step, with retransmit.
Usage: tftp_ro_server.py <root dir> [port]
"""
import os, socket, struct, sys, time

ROOT = os.path.realpath(sys.argv[1] if len(sys.argv) > 1 else '.')
PORT = int(sys.argv[2]) if len(sys.argv) > 2 else 69
RRQ, WRQ, DATA, ACK, ERROR, OACK = 1, 2, 3, 4, 5, 6
s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
s.bind(('0.0.0.0', PORT))
s.settimeout(0.5)
xfers = {}  # addr -> dict(f, blk, size, last, sent, tries, start, bytes)


def log(*a):
    print(time.strftime('%H:%M:%S'), *a, flush=True)


def err(addr, code, msg):
    s.sendto(struct.pack('!HH', ERROR, code) + msg.encode() + b'\0', addr)


def send_block(addr, x):
    x['f'].seek((x['blk'] - 1) * x['bs'])
    data = x['f'].read(x['bs'])
    x['last'] = struct.pack('!HH', DATA, x['blk'] & 0xffff) + data
    x['final'] = len(data) < x['bs']
    x['bytes'] = (x['blk'] - 1) * x['bs'] + len(data)
    s.sendto(x['last'], addr); x['sent'] = time.time(); x['tries'] = 0


log(f'serving {ROOT} read-only on udp/{PORT}')
while True:
    try:
        pkt, addr = s.recvfrom(65536)
    except socket.timeout:
        now = time.time()
        for a, x in list(xfers.items()):
            if now - x['sent'] > 1.0:
                x['tries'] += 1
                if x['tries'] > 8:
                    log(a, 'gave up at block', x['blk']); x['f'].close(); del xfers[a]
                else:
                    s.sendto(x['last'], a); x['sent'] = now
        continue
    if len(pkt) < 4:
        continue
    op = struct.unpack('!H', pkt[:2])[0]
    if op == RRQ:
        parts = pkt[2:].split(b'\0')
        name = parts[0].decode(errors='replace').lstrip('/')
        opts = {parts[i].decode().lower(): parts[i + 1].decode() for i in range(2, len(parts) - 1, 2) if parts[i]}
        base = os.path.basename(name)
        path = os.path.realpath(os.path.join(ROOT, base))
        if not os.path.isfile(path):  # also look one level down (images/, images_fallback1g/)
            hits = [os.path.realpath(os.path.join(ROOT, d, base)) for d in sorted(os.listdir(ROOT))
                    if os.path.isfile(os.path.join(ROOT, d, base))]
            path = hits[0] if len(hits) == 1 else path
        if not path.startswith(ROOT + os.sep) or not os.path.isfile(path):
            log(addr, 'not found', name); err(addr, 1, 'File not found'); continue
        if addr in xfers:
            xfers[addr]['f'].close()
        x = {'f': open(path, 'rb'), 'bs': 512, 'blk': 0, 'start': time.time(), 'name': name, 'tries': 0}
        size = os.path.getsize(path); oack = b''
        if 'blksize' in opts:
            x['bs'] = max(8, min(int(opts['blksize']), 65464)); oack += b'blksize\0%d\0' % x['bs']
        if 'tsize' in opts:
            oack += b'tsize\0%d\0' % size
        if 'timeout' in opts:
            oack += b'timeout\0' + opts['timeout'].encode() + b'\0'
        xfers[addr] = x
        log(addr, 'RRQ', name, size, 'bytes, opts', opts)
        if oack:
            x['last'] = struct.pack('!H', OACK) + oack; x['final'] = False
            s.sendto(x['last'], addr); x['sent'] = time.time()
        else:
            x['blk'] = 1; send_block(addr, x)
    elif op == ACK and addr in xfers:
        x = xfers[addr]; n = struct.unpack('!H', pkt[2:4])[0]
        if n != x['blk'] & 0xffff:
            continue  # duplicate/old ACK
        if x['final'] and x['blk'] > 0:
            dt = time.time() - x['start']
            log(addr, 'done', x['name'], x['bytes'], 'bytes in %.1f s (%.1f Mbit/s)' % (dt, x['bytes'] * 8 / dt / 1e6))
            x['f'].close(); del xfers[addr]; continue
        x['blk'] += 1; send_block(addr, x)
    elif op == WRQ:
        err(addr, 2, 'Read-only server')
    elif op == ERROR and addr in xfers:
        log(addr, 'client error', pkt[4:-1]); xfers[addr]['f'].close(); del xfers[addr]

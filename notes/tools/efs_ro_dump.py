#!/usr/bin/env python3
# Read-only copy of the modem's EFS (files inside efs2) over DIAG, using QCSuper's transport. Owner request 2026-12-10
# ("just copy efs2 for my record" / "use safest method"): the raw /dev/mtd2 read from the modem's Linux hangs the modem,
# so instead the modem itself reads its own files and sends them (like Qualcomm's EFS Explorer).
# SAFETY GUARD: every DIAG request passes guard() first. Allowed: EFS HELLO, OPENDIR, READDIR, CLOSEDIR, OPEN with
# oflag 0 (O_RDONLY) only, READ, CLOSE, GET (item read). Anything else (WRITE, UNLINK, MKDIR, RENAME, CHMOD, PUT, ...)
# raises before it is sent.
# Run inside the suncomm-qcsuper image:  python3 efs_ro_dump.py <host:port> <out_dir>
import sys, os, struct, json, time, threading
sys.path.insert(0, '/opt/qcsuper/src')
from qcsuper.inputs.tcp_connector import TcpConnector
from qcsuper.protocol.messages import DIAG_SUBSYS_CMD_F
from qcsuper.protocol.subsystems import DIAG_SUBSYS_FS
from qcsuper.protocol.efs2 import (EFS2_DIAG_HELLO, EFS2_DIAG_OPENDIR, EFS2_DIAG_READDIR, EFS2_DIAG_CLOSEDIR,
                                   EFS2_DIAG_OPEN, EFS2_DIAG_READ, EFS2_DIAG_CLOSE, EFS2_DIAG_GET)

ALLOWED = {EFS2_DIAG_HELLO, EFS2_DIAG_OPENDIR, EFS2_DIAG_READDIR, EFS2_DIAG_CLOSEDIR,
           EFS2_DIAG_OPEN, EFS2_DIAG_READ, EFS2_DIAG_CLOSE, EFS2_DIAG_GET}

class Dumper:
    def __init__(self, diag, out):
        self.diag, self.out, self.index, self.errors = diag, out, [], []

    def guard(self, opcode, payload):
        if opcode != DIAG_SUBSYS_CMD_F: raise RuntimeError('GUARD: non-EFS DIAG opcode %r' % opcode)
        sub, code = struct.unpack('<BH', payload[:3])
        if sub != DIAG_SUBSYS_FS or code not in ALLOWED: raise RuntimeError('GUARD: refused EFS op %d' % code)
        if code == EFS2_DIAG_OPEN and struct.unpack('<i', payload[3:7])[0] != 0:
            raise RuntimeError('GUARD: OPEN with write flags refused')

    def req(self, payload, accept_error=True):
        self.guard(DIAG_SUBSYS_CMD_F, payload)
        return self.diag.send_recv(DIAG_SUBSYS_CMD_F, payload, accept_error=accept_error)

    def hello(self):
        p = struct.pack('<BH6I3II', DIAG_SUBSYS_FS, EFS2_DIAG_HELLO, *([0x100000] * 6), 1, 1, 1, 0xFFFFFFFF)
        self.req(p, accept_error=False)

    def listdir(self, path):
        op, pl = self.req(struct.pack('<BH', DIAG_SUBSYS_FS, EFS2_DIAG_OPENDIR) + path.encode('latin1') + b'\0')
        if op != DIAG_SUBSYS_CMD_F: return None
        _, _, fd, err = struct.unpack('<BHIi', pl[:11])
        if err: return None
        ents, seq = [], 1
        try:
            while True:
                op, pl = self.req(struct.pack('<BHIi', DIAG_SUBSYS_FS, EFS2_DIAG_READDIR, fd, seq))
                f = '<BHI8i'; n = struct.calcsize(f)
                _, _, _, seq_r, err, etype, mode, size, at, mt, ct = struct.unpack(f, pl[:n])
                name = pl[n:].split(b'\0')[0].decode('latin1')
                if err or not name: break
                ents.append((name, etype, mode, size, mt)); seq += 1
        finally:
            self.req(struct.pack('<BHI', DIAG_SUBSYS_FS, EFS2_DIAG_CLOSEDIR, fd))
        return ents

    def readfile(self, path):
        op, pl = self.req(struct.pack('<BHii', DIAG_SUBSYS_FS, EFS2_DIAG_OPEN, 0, 0) + path.encode('latin1') + b'\0')
        if op == DIAG_SUBSYS_CMD_F:
            _, _, fd, err = struct.unpack('<BHIi', pl[:11])
            if not err:
                data = b''
                try:
                    while True:
                        op, pl = self.req(struct.pack('<BHiII', DIAG_SUBSYS_FS, EFS2_DIAG_READ, fd, 1024, len(data)))
                        f = '<BHiIii'; n = struct.calcsize(f)
                        _, _, _, _, nb, err = struct.unpack(f, pl[:n])
                        if err or nb <= 0: break
                        data += pl[n:n + nb]
                finally:
                    self.req(struct.pack('<BHi', DIAG_SUBSYS_FS, EFS2_DIAG_CLOSE, fd))
                return data, 'open'
        # item files: GET (read-only)
        op, pl = self.req(struct.pack('<BHIH', DIAG_SUBSYS_FS, EFS2_DIAG_GET, 4096, 1) + path.encode('latin1') + b'\0')
        if op == DIAG_SUBSYS_CMD_F and len(pl) >= 13:
            _, _, nb, err, _ = struct.unpack('<BHiiH', pl[:13])
            if not err and nb >= 0: return pl[13:13 + nb], 'get'
        return None, 'failed'

    def walk(self, path='/', depth=0):
        if depth > 20: return
        ents = self.listdir(path)
        if ents is None: self.errors.append(('listdir', path)); return
        for name, etype, mode, size, mt in ents:
            if name in ('.', '..'): continue
            full = (path.rstrip('/') + '/' + name)
            kind = (mode & 0o170000)
            if etype == 1 or kind == 0o040000:
                self.index.append({'path': full, 'type': 'dir'}); self.walk(full, depth + 1)
            elif kind == 0o120000 or etype == 2:
                self.index.append({'path': full, 'type': 'link'})
            else:
                data, how = self.readfile(full)
                rec = {'path': full, 'type': 'item' if kind == 0o160000 else 'file', 'size': size, 'mtime': mt, 'how': how}
                if data is not None:
                    dst = os.path.join(self.out, 'files', full.lstrip('/'))
                    os.makedirs(os.path.dirname(dst), exist_ok=True)
                    open(dst, 'wb').write(data); rec['got'] = len(data)
                else:
                    self.errors.append(('read', full))
                self.index.append(rec)

    def on_init(self):
        try:
            self.hello(); self.walk('/')
        except Exception as e:
            self.errors.append(('fatal', repr(e)))
        finally:
            json.dump({'entries': self.index, 'errors': self.errors}, open(os.path.join(self.out, 'index.json'), 'w'), indent=1)
            print('EFS RO DUMP: %d entries, %d files read, %d errors' % (
                len(self.index), sum(1 for r in self.index if 'got' in r), len(self.errors)), flush=True)
            with self.diag.shutdown_event:
                self.diag.shutdown_event.notify()

    # QCSuper module interface (unused callbacks)
    def on_log(self, *a, **k): pass
    def on_message(self, *a, **k): pass
    def on_deinit(self): pass

if __name__ == '__main__':
    host, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    d = TcpConnector(host)
    d.add_module(Dumper(d, out))
    d.run()

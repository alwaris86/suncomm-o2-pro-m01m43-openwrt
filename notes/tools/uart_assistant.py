#!/usr/bin/env python3
"""UART-day assistant for the Suncomm O2 Pro (read-only U-Boot session).

What it does:
  1. Opens the serial port (auto-detects a USB-serial adapter, or --port COMx), 115200 8N1.
  2. Logs EVERYTHING (with timestamps) to recon/uart/session_<date>.log.
  3. Waits for power-on; when it sees "Hit any key to stop autoboot" it sends keys at once
     (the O2 has only bootdelay=1), and keeps sending for a short window as a fallback.
  4. At the U-Boot prompt it runs ONLY the read-only commands below and saves each answer.
  5. Never sends anything else. Writes (saveenv, sf erase/write, nand erase/write, bootrecovery,
     fuse..., mw, reset) are refused by a built-in blocklist even if added by mistake.

Usage:
  python uart_assistant.py --list                      # show serial ports
  python uart_assistant.py [--port COM5]               # then switch the router on
  python uart_assistant.py --port loop:// --selftest   # offline test with a simulated U-Boot
"""
import argparse, datetime, os, re, sys, time
import serial, serial.tools.list_ports

READ_ONLY_CMDS = [
    'version', 'printenv', 'bdinfo', 'smeminfo', 'coninfo', 'help',
    'mmc list', 'sf probe', 'nand info', 'mtdparts',
]
BLOCK = re.compile(r'\b(saveenv|setenv\s+\S+\s+\S+.*;\s*saveenv|env\s+save|sf\s+(erase|write|update)|nand\s+(erase|write|scrub|markbad)'
                   r'|ubi\s+(write|create|remove)|mw(\.[bwlq])?|mm\b|nm\b|bootrecovery|fuseipq|secure_authenticate|reset'
                   r'|bootm|bootipq|boot\b|go\s|tftpboot|dhcp|run\s)', re.I)
PROMPT = re.compile(rb'(IPQ5018#|=> |# )\s*$')
STOP = b'Hit any key to stop autoboot'
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def pick_port():
    ports = [p for p in serial.tools.list_ports.comports()
             if any(k in (p.description or '') + (p.manufacturer or '') for k in
                    ('USB', 'CH34', 'CP210', 'FTDI', 'FT232', 'PL2303', 'Serial'))]
    if len(ports) == 1:
        return ports[0].device
    print('Ports found:', [f'{p.device} ({p.description})' for p in serial.tools.list_ports.comports()])
    sys.exit('Please give --port COMx (none or several USB-serial ports found).')


class Log:
    def __init__(self, path):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        self.f = open(path, 'ab'); self.path = path

    def w(self, data: bytes):
        sys.stdout.write(data.decode('utf-8', 'replace')); sys.stdout.flush()
        self.f.write(data); self.f.flush()

    def note(self, text):
        self.w(f'\n[{datetime.datetime.now():%H:%M:%S} assistant] {text}\n'.encode())


def read_until(ser, log, pattern, timeout):
    buf = b''; end = time.time() + timeout
    while time.time() < end:
        chunk = ser.read(ser.in_waiting or 1)
        if chunk:
            log.w(chunk); buf += chunk
            if (pattern.search(buf) if hasattr(pattern, 'search') else pattern in buf):
                return buf
    return None


def run(ser, log, boot_timeout):
    log.note('waiting for power-on / boot messages (switch the router on now)')
    buf = read_until(ser, log, STOP, boot_timeout)
    if buf is None:
        log.note('no autoboot prompt seen; sending Enter in case U-Boot is already at its prompt')
    for _ in range(20):                       # bootdelay=1: hammer a few keys fast
        ser.write(b'\r'); time.sleep(0.03)
    # the prompt may already have arrived in the same burst as the autoboot message
    already = buf is not None and PROMPT.search(buf.split(STOP)[-1].rstrip(b'\r\n ') + b' ')
    if not already and read_until(ser, log, PROMPT, 5) is None:
        log.note('NO U-Boot prompt. Stop here: power-cycle and try again (nothing was changed).')
        return False
    log.note('U-Boot prompt reached. Draining queued prompts, then running read-only commands only.')
    # the Enter burst leaves many queued "=> " prompts: drain them, then get one fresh prompt
    end = time.time() + 1.5
    while time.time() < end:
        d = ser.read(ser.in_waiting or 1)
        if d:
            log.w(d); end = time.time() + 0.5
    ser.write(b'\r')
    read_until(ser, log, PROMPT, 5)
    for cmd in READ_ONLY_CMDS:
        if BLOCK.search(cmd):
            log.note(f'REFUSED (blocklist): {cmd}'); continue
        log.note(f'>>> {cmd}')
        ser.write(cmd.encode() + b'\r')
        # wait for the echo of THIS command, then for a prompt that comes after it
        echo_then_prompt = re.compile(re.escape(cmd.encode()) + rb'.*?(IPQ5018#|=> |# )\s*$', re.S)
        if read_until(ser, log, echo_then_prompt, 20) is None:
            log.note(f'(no prompt after "{cmd}" within 20 s; continuing)')
    log.note('done. Leave U-Boot at the prompt, or power-cycle to boot stock normally.')
    return True


class FakeUboot:
    """Minimal serial-like fake U-Boot for --selftest: answers each command with a line and a prompt."""
    def __init__(self):
        self.out = bytearray(b'\r\nU-Boot 2016.01 (Nov 27 2022)\r\nHit any key to stop autoboot:  1 ')
        self.line = b''; self.stopped = False; self.seen = []

    @property
    def in_waiting(self):
        return len(self.out)

    def read(self, n=1):
        d = bytes(self.out[:n]); del self.out[:n]
        if not d:
            time.sleep(0.01)
        return d

    def write(self, data):
        for b in data:
            if b == 13:
                cmd = self.line.decode().strip(); self.line = b''
                if not self.stopped:
                    self.stopped = True; self.out += b'\r\nIPQ5018# '
                elif cmd:
                    self.seen.append(cmd); self.out += f'{cmd}\r\n(fake output of {cmd})\r\nIPQ5018# '.encode()
                else:
                    self.out += b'\r\nIPQ5018# '
            else:
                self.line += bytes([b])

    def close(self):
        pass


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--port'); ap.add_argument('--baud', type=int, default=115200)
    ap.add_argument('--list', action='store_true'); ap.add_argument('--selftest', action='store_true')
    ap.add_argument('--boot-timeout', type=int, default=120)
    a = ap.parse_args()
    if a.list:
        for p in serial.tools.list_ports.comports():
            print(p.device, '-', p.description)
        return
    port = a.port or pick_port()
    log = Log(os.path.join(ROOT, 'recon', 'uart', f'session_{datetime.datetime.now():%Y%m%d_%H%M%S}.log'))
    if a.selftest:
        for bad in ('saveenv', 'sf erase 0 1000', 'nand write 0 0 0', 'bootrecovery', 'mw.b 44000000 0 1', 'reset'):
            assert BLOCK.search(bad), bad
        for good in READ_ONLY_CMDS:
            assert not BLOCK.search(good), good
        log.note('blocklist self-check OK; simulated U-Boot')
        ser = FakeUboot(); a.boot_timeout = 3
    else:
        ser = serial.serial_for_url(port, baudrate=a.baud, bytesize=8, parity='N', stopbits=1, timeout=0.05)
    log.note(f'port {"(fake)" if a.selftest else port} @ {a.baud} 8N1, log {log.path}')
    ok = run(ser, log, a.boot_timeout)
    if a.selftest:
        log.note(f'fake U-Boot received: {ser.seen}')
        assert ser.seen == READ_ONLY_CMDS, 'unexpected command set'
    ser.close()
    sys.exit(0 if ok else 1)


if __name__ == '__main__':
    main()

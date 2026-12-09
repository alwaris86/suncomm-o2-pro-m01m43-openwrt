#!/usr/bin/env python3
"""Read-only watch of GPIO input levels (TLMM IN_OUT register bit 0) and LED brightness for N seconds.
Prints only changes. Usage on router: arun2 python3 /tmp/gpio_watch.py <seconds> <gpio> [<gpio> ...]
"""
import mmap, os, struct, sys, time, glob

SEC = float(sys.argv[1]); GPIOS = [int(g) for g in sys.argv[2:]]
BASE = 0x01000000; STEP = 0x1000
fd = os.open('/dev/mem', os.O_RDONLY | os.O_SYNC)
maps = {g: mmap.mmap(fd, 0x1000, mmap.MAP_SHARED, mmap.PROT_READ, offset=BASE + STEP * g) for g in GPIOS}
leds = sorted(glob.glob('/sys/class/leds/*/brightness'))

def state():
    s = {f'gpio{g}': struct.unpack('<I', m[4:8])[0] & 1 for g, m in maps.items()}
    for p in leds:
        try:
            s[p.split('/')[4]] = open(p).read().strip()
        except OSError:
            pass
    return s

t0 = time.time(); last = state()
print('start', ' '.join(f'{k}={v}' for k, v in last.items()), flush=True)
while time.time() - t0 < SEC:
    time.sleep(0.2)
    now = state()
    ch = [f'{k}:{last[k]}->{v}' for k, v in now.items() if last.get(k) != v]
    if ch:
        print(f'{time.time() - t0:6.1f}s', ' '.join(ch), flush=True)
    last = now
print('end', flush=True)

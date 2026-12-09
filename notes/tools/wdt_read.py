# Read-only dump of the IPQ5018 APSS watchdog registers (0x0B017000, stock DT "qcom,kpss-wdt-ipq5018") via /dev/mem.
# Runs ON the router with toolbox-2 python3:  /tmp/tools/arun2 /tmp/alpine2/usr/bin/python3 /tmp/wdt_read.py
import mmap, os, struct, time
fd = os.open('/dev/mem', os.O_RDONLY | os.O_SYNC)
for n in (1, 2):
    m = mmap.mmap(fd, 0x1000, mmap.MAP_SHARED, mmap.PROT_READ, offset=0x0B017000)
    v = struct.unpack('<16I', m[0:64]); m.close()
    print('read%d ' % n + ' '.join('+%02x=%08x' % (i * 4, x) for i, x in enumerate(v)))
    time.sleep(2)

# Read-only dump of IPQ5018 TLMM GPIO registers (cfg + in/out) via /dev/mem. Runs ON the router
# with toolbox-2 python3:  /tmp/tools/arun2 /tmp/alpine2/usr/bin/python3 /tmp/gpioreg_read.py 33 39
# TLMM base 0x01000000, 0x1000 per GPIO: +0 CFG (pull[1:0], func[5:2], drive[8:6], oe[9]), +4 IN_OUT (in[0], out[1]).
import mmap, os, struct, sys
gpios = [int(a) for a in sys.argv[1:]] or [33, 39]
fd = os.open('/dev/mem', os.O_RDONLY | os.O_SYNC)
for g in gpios:
    m = mmap.mmap(fd, 0x1000, mmap.MAP_SHARED, mmap.PROT_READ, offset=0x01000000 + g * 0x1000)
    cfg, io = struct.unpack('<II', m[0:8]); m.close()
    print('gpio%d cfg=0x%08x func=%d pull=%d drive=%d oe=%d in=%d out=%d'
          % (g, cfg, (cfg >> 2) & 0xf, cfg & 3, (cfg >> 6) & 7, (cfg >> 9) & 1, io & 1, (io >> 1) & 1))

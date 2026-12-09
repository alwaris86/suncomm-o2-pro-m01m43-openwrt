#!/usr/bin/env python3
"""Build U-Boot environment blocks for the Suncomm O2 Pro settings area 0:APPSBLENV (mtd10, 64 KiB, NOR).

Format (U-Boot 2016.01, non-redundant env): 4-byte CRC32 (little endian) over ENV_SIZE data bytes, then the
data = "key=value\\0" ... "\\0", padded to ENV_SIZE. ENV_SIZE = 0x10000 - 4 (vendor /etc/fw_env.config: 0x10000).
Defaults are copied 1:1 from the stock U-Boot (mtd11 APPSBL default-environment block).

Output (recon/uboot_env/, never on the router until the owner approves the exact write):
  env_marker.bin    defaults + " suncomm_envtest=1" at the end of bootargs (boot flow unchanged)  -> step P5
  env_ramboot.bin   defaults + netretry=no + TFTP-then-stock bootcmd                              -> step P6/P7
  env_original.bin  copy of the backup (all 0x00) = how it is now                                 -> step P8
Usage: python notes/tools/make_uboot_env.py
"""
import binascii, hashlib, os, re, shutil, sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
BK = os.path.join(ROOT, 'recon', 'suncomm_recon_20261128_221106', 'mtd_backup')
OUT = os.path.join(ROOT, 'recon', 'uboot_env')
SIZE = 0x10000
ENV_SIZE = SIZE - 4


def stock_defaults():
    d = open(os.path.join(BK, 'mtd11_0_APPSBL.bin'), 'rb').read()
    s = d.find(b'bootargs=console=')           # first entry of the default-environment block
    assert s > 0 and d.find(b'bootargs=console=', s + 1) == -1, 'default env block not unique'
    e = d.find(b'\x00\x00', s)
    env = {}
    for kv in d[s:e].split(b'\x00'):
        k, _, v = kv.decode('latin1').partition('=')
        if k and re.fullmatch(r'[a-z_0-9]+', k):
            env[k] = v
    want = {'bootargs', 'bootcmd', 'bootdelay', 'baudrate', 'ipaddr', 'serverip', 'netmask'}
    assert want <= set(env), f'default env not found completely: {sorted(env)}'
    return env


def build(env):
    data = b''.join(f'{k}={v}'.encode() + b'\x00' for k, v in env.items()) + b'\x00'
    assert len(data) < ENV_SIZE
    data = data.ljust(ENV_SIZE, b'\x00')
    crc = binascii.crc32(data) & 0xffffffff
    return crc.to_bytes(4, 'little') + data


def save(name, blob):
    p = os.path.join(OUT, name)
    open(p, 'wb').write(blob)
    print(f'{name:18s} {len(blob)} B  md5 {hashlib.md5(blob).hexdigest()}')


os.makedirs(OUT, exist_ok=True)
base = stock_defaults()
print('stock defaults:', ', '.join(f'{k}={v}' for k, v in base.items()))

# Stock Linux reads `serverip` with fw_printenv (/etc/init.d/qca-acfg -> acfg_tool -t <ip>; q6/breakpad crash-dump
# upload). Today it is "not defined" (bad CRC). Keep it that way: no ipaddr/serverip in the stored blocks.
for k in ('ipaddr', 'serverip'):
    base.pop(k)

m = dict(base)
m['bootargs'] = base['bootargs'] + ' suncomm_envtest=1'
save('env_marker.bin', build(m))

r = dict(base)
r['netretry'] = 'no'
r['bootfile'] = 'suncomm-test.itb'
r['rb_net'] = 'setenv ipaddr 192.168.2.1; setenv serverip 192.168.2.88'   # only inside U-Boot (not saved)
r['bootcmd'] = 'run rb_net; if ping ${serverip} && tftpboot 0x44000000 suncomm-test.itb; then bootm 0x44000000#config@mp03.5-c1; fi; bootipq'
save('env_ramboot.bin', build(r))

# ---- NAND method (no cable, no PC): test image as UBI volume "kernel" in the SPARE slot (mtd16 rootfs_1 =
# physical 0x80000, 0x3e00000 bytes), loaded ONCE. The flag rb_armed is cleared and SAVED before anything is
# loaded (`if saveenv`), so after any hang a power cycle runs plain bootipq = stock. bootcmd itself is never
# modified while it runs. NAND device 0 = what stock bootipq uses (spi_nand_available absent in U-Boot DT -> 0).
SLOT_A = 'nand device 0 && setenv mtdids nand0=nand0 && setenv mtdparts mtdparts=nand0:0x3e00000@0x80000(fs) && ubi part fs && ubi read 0x44000000 kernel && bootm 0x44000000#config@mp03.5-c1'
ONCE = 'if test "${rb_armed}" = yes; then setenv rb_armed done; if saveenv; then run rb_go; fi; fi; bootipq'

o = dict(base)                       # step N2: prove test + saveenv on the real U-Boot, nothing loaded
o['rb_armed'] = 'yes'
o['rb_go'] = 'echo rb_go-would-run-here'
o['bootcmd'] = ONCE
save('env_once_test.bin', build(o))

n = dict(base)                       # step N4: the NAND RAM test
n['rb_armed'] = 'yes'
n['rb_go'] = SLOT_A
n['bootcmd'] = ONCE
save('env_nand_ramtest.bin', build(n))

# ---- W: hardware-watchdog proof (no image loaded). Arms the APSS watchdog (0x0B017000, kpss layout:
# RST +4, EN +8, BARK +0x10, BITE +0x14; 32768 Hz) for 60 s, records rb_wdt=armed (saved), sleeps 90 s.
# Watchdog works -> board resets during the sleep -> next boot: rb_armed=done -> bootipq; fw_printenv rb_wdt = armed.
# Watchdog does not fire -> after the sleep rb_wdt=nobite is saved -> bootipq. Every path ends in stock.
WDT_ARM = 'mw.l 0x0b017008 0; mw.l 0x0b017004 1; mw.l 0x0b017010 0x1e0000; mw.l 0x0b017014 0x1e0000; mw.l 0x0b017008 1'
w = dict(base)
w['rb_armed'] = 'yes'
w['rb_go'] = WDT_ARM + '; setenv rb_wdt armed; saveenv; sleep 90; setenv rb_wdt nobite; saveenv'
w['bootcmd'] = ONCE
save('env_wdt_test.bin', build(w))

# ---- N4-auto: like env_nand_ramtest, but the hardware watchdog is armed as the LAST step before bootm
# (W showed the BITE register is 20 bits -> max ~32 s, so it cannot cover the ~29 MB ubi read). Linux 6.18
# qcom-wdt takes a running watchdog over at probe (WDOG_HW_RUNNING + HANDLE_BOOT_ENABLED) within seconds.
# Any later freeze -> bite -> reboot -> rb_armed=done -> stock. 0xF0000 = 983040 ticks = 30 s @32768 Hz.
WDT_ARM30 = 'mw.l 0x0b017008 0; mw.l 0x0b017004 1; mw.l 0x0b017010 0xf0000; mw.l 0x0b017014 0xf0000; mw.l 0x0b017008 1'
a = dict(base)
a['rb_armed'] = 'yes'
a['rb_wdt_arm'] = WDT_ARM30
# Modem power GPIO 27 ON first (TLMM 0x0101b000 cfg / +4 out; 0x2c3 = OE, 8 mA, pull-up, func gpio = what stock
# bootipq writes for its LEDs). Stock bootipq drives 27 LOW; our one-shot path skips bootipq, so power it here,
# ~20 s before Linux probes PCIe (run 5: "qcom-pcie 80000000.pcie: Device not found").
a['rb_modem_on'] = 'mw.l 0x0101b004 2; mw.l 0x0101b000 0x2c3'
a['rb_go'] = 'run rb_modem_on; ' + SLOT_A.replace(' && bootm ', ' && run rb_wdt_arm && bootm ')
a['bootcmd'] = ONCE
assert 'ubi read 0x44000000 kernel && run rb_wdt_arm && bootm 0x44000000#config@mp03.5-c1' in a['rb_go']
save('env_n4auto.bin', build(a))

# ---- U-Boot capture (no OpenWrt): U-Boot reads what only it can reach and stores it in the spare slot's
# "testlog" volume (34 LEBs = 4,317,184 B), then boots stock. Layout of the captured blob (0x3E0000 bytes):
#   0x000000  NOR 0x3b0000..0x400000 (320 KiB, never read before)
#   0x050000  NAND 0x7c80000..0x8000000 (3.5 MiB tail after rootfs, never read before; U-Boot ECC = stock)
#   0x3d0000  `env export -t` text of U-Boot's live environment (64 KiB area)
# Reads use ';' so one failing capture does not stop the others; the ubi write needs `ubi part fs` OK.
CAP = ('nand device 0 && setenv mtdids nand0=nand0 && setenv mtdparts mtdparts=nand0:0x3e00000@0x80000(fs) && ubi part fs && '
       'mw.b 0x44000000 0 0x3e0000; sf probe; sf read 0x44000000 0x3b0000 0x50000; '
       'nand read 0x44050000 0x7c80000 0x380000; env export -t 0x443d0000; '
       'ubi write 0x44000000 testlog 0x3e0000')
c = dict(base)
c['rb_armed'] = 'yes'
c['rb_go'] = CAP
c['bootcmd'] = ONCE
save('env_ubcapture.bin', build(c))

# ---- C10 slot-switch rehearsal dead-man (2026-12-01). Armed together with BOOTCONFIG primaryboot = 0.
# Boot 1 (rb_armed=yes): flag saved as done, then plain bootipq -> old stock 1.5.2 in slot A (its one-shot script
# writes primaryboot = 1 back and reboots). Every later boot (rb_armed=done): rb_fix reads the first 4 KiB of
# BOOTCONFIG (NOR 0x40000) and BOOTCONFIG1 (0x50000); if the rootfs selector byte 0x80 is still 0 it sets it to 1
# in that copy only, saves rb_fixed=<copy>, and resets (SBL1 must re-read BOOTCONFIG); one copy per boot.
# If both bytes are already 1 nothing is written -> bootipq = 3.4.2. No itest in this U-Boot -> cmp.b against a
# reference byte. Offsets checked live 2026-12-01 (mtd2 offset 262144, mtd3 327680, erasesize 4096).
def fix_copy(off, tag, rd, er, wr, rst):
    return (f'{rd(off)}; if cmp.b 0x44000080 0x44100000 1; then mw.b 0x44000080 1 1; {er(off)}; {wr(off)}; '
            f'setenv rb_fixed {tag}; saveenv; {rst}; fi')
REAL = dict(rd=lambda o: f'sf read 0x44000000 {o} 0x1000', er=lambda o: f'sf erase {o} 0x1000',
            wr=lambda o: f'sf write 0x44000000 {o} 0x1000', rst='reset')
REH_BOOT = ('if test "${rb_armed}" = yes; then setenv rb_armed done; if saveenv; then bootipq; fi; fi; '
            'if test "${rb_armed}" = done; then run rb_fix; fi; bootipq')
h = dict(base)
h['rb_armed'] = 'yes'
h['rb_fix'] = 'sf probe; mw.b 0x44100000 0 1; ' + fix_copy('0x40000', 'bc0', **REAL) + '; ' + fix_copy('0x50000', 'bc1', **REAL)
h['bootcmd'] = REH_BOOT
assert h['rb_fix'].count('sf erase') == 2 and 'sf erase 0x40000 0x1000' in h['rb_fix'] and 'sf erase 0x50000 0x1000' in h['rb_fix']
save('env_rehearse.bin', build(h))
# QEMU-only twin: NOR simulated in RAM at 0x48000000 (+0x40000 / +0x50000), reset replaced by a marker (no real
# flash, no real reset). Same command text otherwise -> proves the hush/cmp logic (test: uboot_rehearse_test.py).
SIM = dict(rd=lambda o: f'cp.b {hex(0x48000000 + int(o, 16))} 0x44000000 0x1000',
           er=lambda o: f'mw.b {hex(0x48000000 + int(o, 16))} 0xff 0x1000',
           wr=lambda o: f'cp.b 0x44000000 {hex(0x48000000 + int(o, 16))} 0x1000', rst='echo RESET-HERE')
q = dict(h)
q['rb_fix'] = 'mw.b 0x44100000 0 1; ' + fix_copy('0x40000', 'bc0', **SIM) + '; ' + fix_copy('0x50000', 'bc1', **SIM)
save('env_rehearse_qemu.bin', build(q))

# ---- FALLBACK for the real install (design 2026-12-01, PC-tested only): A/B boot counter that this U-Boot lacks.
# OpenWrt lives in slot A (primaryboot 0), stock 3.4.2 stays in slot B. Every boot: fb_count 0 -> 1 -> 2 -> 3 (saved
# before booting; no setexpr in this U-Boot -> a chain of `test` from the highest value down). OpenWrt resets
# fb_count=0 once it is up (fw_setenv from an init script). At fb_count 3 (= 3 starts in a row never confirmed)
# fb_go_stock sets primaryboot 0 -> 1 in each BOOTCONFIG copy that still says 0 (same per-copy rb_fix pattern,
# QEMU-tested), saves fb_fell=yes, resets -> stock 3.4.2. The watchdog is armed before bootipq (OpenWrt takes it
# over), so a hang before Linux runs also ends in a reset = a counted failed start.
def to_stock_copy(off, tag, rd, er, wr, rst):
    return (f'{rd(off)}; if cmp.b 0x44000080 0x44100000 1; then mw.b 0x44000080 1 1; {er(off)}; {wr(off)}; '
            f'setenv fb_fixed {tag}; saveenv; {rst}; fi')
FB_BOOT = ('if test "${fb_fell}" = yes; then bootipq; fi; '                    # after a fallback: plain stock boot
           # only constructs proven live on this U-Boot (plain if/fi, setenv, saveenv, run) - no elif/else
           'setenv fb_next 1; '
           'if test "${fb_count}" = 1; then setenv fb_next 2; fi; '
           'if test "${fb_count}" = 2; then setenv fb_next 3; fi; '
           'if test "${fb_count}" = 3; then run fb_go_stock; fi; '
           'setenv fb_count ${fb_next}; saveenv; run fb_wdt; bootipq')
fb = dict(base)
fb['fb_count'] = '0'
fb['fb_wdt'] = WDT_ARM30
fb['fb_go_stock'] = ('sf probe; mw.b 0x44100000 0 1; ' + to_stock_copy('0x40000', 'bc0', **REAL) + '; '
                     + to_stock_copy('0x50000', 'bc1', **REAL) + '; setenv fb_count 0; setenv fb_fell yes; saveenv; reset')
fb['bootcmd'] = FB_BOOT
save('env_fallback.bin', build(fb))
fq = dict(fb)
fq['fb_wdt'] = 'echo WDT-ARMED'
fq['fb_go_stock'] = ('mw.b 0x44100000 0 1; ' + to_stock_copy('0x40000', 'bc0', **SIM) + '; '
                     + to_stock_copy('0x50000', 'bc1', **SIM) + '; setenv fb_count 0; setenv fb_fell yes; echo RESET-HERE')
save('env_fallback_qemu.bin', build(fq))

# ---- STEP 0 of the install rehearsal (2026-12-01): prove U-Boot's `sf erase` / `sf write` / `cmp` live on an UNUSED
# NOR area before the A/B fallback ever relies on them for BOOTCONFIG. Area: 0x3F0000 (4 KiB) inside the NOR tail
# 0x3B0000-0x400000, proven 100 % 0xFF by the U-Boot capture (2026-11-30) and outside every partition (mtd0-14).
# One-shot: flag saved first; then write a pattern (0xA5), read back + compare, erase again (0xFF), read back +
# compare, save the two results (sfw_write, sfw_erase) and boot stock. Stock reads the results with fw_printenv and
# checks the area with a read of /dev/mtd* is not possible (unpartitioned) -> the results live in the env only.
SFW = ('sf probe; mw.b 0x44000000 0xa5 0x1000; sf erase 0x3f0000 0x1000; sf write 0x44000000 0x3f0000 0x1000; '
       'mw.b 0x44100000 0 0x1000; sf read 0x44100000 0x3f0000 0x1000; '
       'if cmp.b 0x44000000 0x44100000 0x1000; then setenv sfw_write ok; else setenv sfw_write FAIL; fi; '
       'sf erase 0x3f0000 0x1000; mw.b 0x44000000 0xff 0x1000; mw.b 0x44100000 0 0x1000; sf read 0x44100000 0x3f0000 0x1000; '
       'if cmp.b 0x44000000 0x44100000 0x1000; then setenv sfw_erase ok; else setenv sfw_erase FAIL; fi; saveenv')
sw = dict(base)
sw['rb_armed'] = 'yes'
sw['rb_go'] = SFW
sw['bootcmd'] = ONCE
assert '0x3f0000' in SFW and SFW.count('sf erase') == 2 and '0x40000' not in SFW.replace('0x3f0000', '')
save('env_sfwrite_test.bin', build(sw))
swq = dict(sw)
swq['rb_go'] = (SFW.replace('sf probe; ', '').replace('sf erase 0x3f0000 0x1000', 'mw.b 0x483f0000 0xff 0x1000')
                .replace('sf write 0x44000000 0x3f0000 0x1000', 'cp.b 0x44000000 0x483f0000 0x1000')
                .replace('sf read 0x44100000 0x3f0000 0x1000', 'cp.b 0x483f0000 0x44100000 0x1000'))
assert 'sf ' not in swq['rb_go']
save('env_sfwrite_test_qemu.bin', build(swq))
swb = dict(swq)   # QEMU negative test: the 'write' lands 4 KiB off target -> compare must report FAIL
swb['rb_go'] = swq['rb_go'].replace('cp.b 0x44000000 0x483f0000 0x1000', 'cp.b 0x44000000 0x483f1000 0x1000', 1)
assert swb['rb_go'] != swq['rb_go']
save('env_sfwrite_test_qemu_bad.bin', build(swb))

# ---- INSTALL design v2 "env boot" (2026-12-01, after the install rehearsal findings T15/T16):
# BOOTCONFIG stays primaryboot 1 (stock) and is NEVER written. U-Boot's env decides every boot:
#   fb_fell=yes            -> bootipq (= stock 3.4.2)                      [also: bad env CRC -> defaults -> bootipq]
#   fb_count 0/1/2 -> +1   -> fb_owrt: modem power ON (GPIO 27), slot-A UBI "kernel" -> watchdog -> bootm OpenWrt
#   fb_count 3             -> fb_fell=yes, saveenv, bootipq (fallback without any NOR write except the env itself)
# OpenWrt confirms a good boot with `fw_setenv fb_count 0`. Same load path as N4-auto runs 1-10 (modem found every
# time); bootargs = stock default + what bootipq adds for a NAND rootfs (ubi.mtd=rootfs rootfstype=squashfs rootwait),
# set in RAM only (after the last saveenv), so the stored bootargs never grow.
FB2_BOOT = ('if test "${fb_fell}" = yes; then bootipq; fi; '
            'setenv fb_next 1; '
            'if test "${fb_count}" = 1; then setenv fb_next 2; fi; '
            'if test "${fb_count}" = 2; then setenv fb_next 3; fi; '
            'if test "${fb_count}" = 3; then setenv fb_fell yes; saveenv; bootipq; fi; '
            'setenv fb_count ${fb_next}; saveenv; run fb_owrt; bootipq')
OWRT = ('setenv bootargs ${fb_args}; run rb_modem_on; ' + SLOT_A.replace(' && bootm ', ' && run fb_wdt && bootm '))
v2 = dict(base)
v2['fb_count'] = '0'
v2['fb_args'] = base['bootargs'] + ' ubi.mtd=rootfs rootfstype=squashfs rootwait'
v2['fb_wdt'] = WDT_ARM30
v2['rb_modem_on'] = 'mw.l 0x0101b004 2; mw.l 0x0101b000 0x2c3'
v2['fb_owrt'] = OWRT
v2['bootcmd'] = FB2_BOOT
assert 'sf ' not in FB2_BOOT + OWRT and 'ubi read 0x44000000 kernel && run fb_wdt && bootm 0x44000000#config@mp03.5-c1' in OWRT
save('env_install_v2.bin', build(v2))
v2q = dict(v2)
v2q['fb_owrt'] = 'echo OWRT-BOOT-HERE ${fb_args}'
v2q['fb_wdt'] = 'echo WDT-ARMED'
save('env_install_v2_qemu.bin', build(v2q))

orig = open(os.path.join(BK, 'mtd10_0_APPSBLENV.bin'), 'rb').read()
assert len(orig) == SIZE and orig == b'\x00' * SIZE, 'backup is not the expected 64 KiB of zeros'
save('env_original.bin', orig)
print('original backup md5 must be fcd6bcb56c1689fcef28b57c22475bad')

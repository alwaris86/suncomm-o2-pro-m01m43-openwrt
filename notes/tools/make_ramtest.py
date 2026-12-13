#!/usr/bin/env python3
"""P4: prepare the SAFE RAM-test variant (network RAM boot, no UART).

1. notes/dts/ipq5018-suncomm-o2.ramtest.dts  (in git) = main DTS +
     - EVERY flash partition read-only (also "rootfs"), so the RAM test cannot write any flash
     - 4G blue light (GPIO 46) = kernel "heartbeat" -> visible proof the kernel runs, even without network
2. recon/ramtest/files/  (PRIVATE, never in git) = extra files for the test image only:
     - /etc/uci-defaults/99-ramtest: hostname Suncomm-RAMTEST, 2.4 GHz test Wi-Fi "Suncomm-TEST" (WPA2,
       random key in recon/ramtest/wifi_key.txt), so there is a second way in if the switch ports fail
Usage: python notes/tools/make_ramtest.py            (P4/N1 RAM test: everything read-only)
       python notes/tools/make_ramtest.py --auto     (N4-auto "ramtest2", see below)

--auto (Method 3, N4-auto, 2026-11-30):
  - writes notes/dts/ipq5018-suncomm-o2.ramtest2.dts = same as above, EXCEPT the NAND partition at physical
    offset 0x80000 (label "rootfs" in our DTS = the SPARE slot = stock mtd16 "rootfs_1") stays writable, so the
    test can store its results in the UBI volume "testlog" there. Asserts exactly ONE writable partition.
  - writes recon/ramtest2/files/ (PRIVATE): 99-ramtest (same Wi-Fi key file recon/ramtest/wifi_key.txt),
    /etc/init.d/n4auto + /usr/sbin/n4auto.sh (from notes/tools/n4auto/), /usr/share/n4/p7_ramtest_checks.sh
"""
import os, re, secrets, shutil, string, sys
AUTO = '--auto' in sys.argv[1:]

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, 'build', 'port', 'dts', 'ipq5018-suncomm-o2.dts')   # run hardware/assemble.py first
DST = os.path.join(ROOT, 'hardware', '00-board', 'dts', 'variants', 'ipq5018-suncomm-o2.ramtest2.dts' if AUTO else 'ipq5018-suncomm-o2.ramtest.dts')
KEYDIR = os.path.join(ROOT, 'recon', 'ramtest')            # Wi-Fi key file is shared by both variants
PRIV = os.path.join(ROOT, 'recon', 'ramtest2' if AUTO else 'ramtest')
SPARE = 'partition@80000'                                   # spare slot (stock mtd16 "rootfs_1", physical 0x80000)
ENVP = 'partition@1e0000'                                   # NOR 0:APPSBLENV (run 3: fallback result store)

s = open(SRC, encoding='utf-8').read()

# 1a. every partition read-only: add "read-only;" after each reg line inside a partition@ node that lacks it
out, n_added = [], 0
for block in re.split(r'(?=\n\t*partition@)', s):
    m = re.match(r'\n(\t*)partition@[0-9a-f]+ \{', block)
    if m and AUTO and block.startswith('\n' + m.group(1) + SPARE + ' {'):
        # N4-auto: the ONLY writable partition. It is the spare NAND slot (physical 0x80000, stock mtd16
        # "rootfs_1", currently holding only our test UBI). The test writes its results into the UBI volume
        # "testlog" there; stock (slot B, 0x3e80000) and every NOR partition stay read-only.
        block, n_sp = re.subn(r'(reg = <0x0080000 [^>]+>;\n)', r'\1' + m.group(1) +
                              '\t/* N4-auto: deliberately WRITABLE = spare slot (stock mtd16), only for the \"testlog\" UBI volume */\n',
                              block, count=1)
        assert n_sp == 1, 'spare-slot reg line not found'
    elif m and AUTO and block.startswith('\n' + m.group(1) + ENVP + ' {'):
        # N4-auto run 3: NOR 0:APPSBLENV also writable = fallback store for a short result summary (64 KiB).
        # Garbage there only means "bad CRC -> U-Boot defaults -> stock"; it is zeroed again afterwards.
        block = re.sub(r'\n\t*read-only;[^\n]*', '', block, count=1)
        block = block.replace('label = "0:APPSBLENV";', 'label = "0:APPSBLENV";\n' + m.group(1) + '\t/* N4-auto run 3: deliberately WRITABLE (result summary fallback) */', 1)
    elif m:
        body_end = block.find('};')
        if 'read-only;' not in block[:body_end]:
            block = re.sub(r'(reg = <[^>]+>;\n)', r'\1' + m.group(1) + '\tread-only;   /* RAM test: no flash writes */\n', block, count=1)
            n_added += 1
    out.append(block)
s = ''.join(out)

# 1b. heartbeat on the 4G blue light
s, n_hb = re.subn(r'(wwan-4g-blue \{\n(\t*)color = <LED_COLOR_ID_BLUE>;\n)',
                  r'\1\2linux,default-trigger = "heartbeat";   /* RAM test: kernel alive */\n', s)
assert n_hb == 1, '4G LED node not found'
# 1c. N4-auto run 4: NAND ECC experiment. Run 3 showed ECC errors (-74) reading stock-written NAND with strength 4.
#     Other IPQ5018 boards booted by stock QSDK U-Boot use 8 (Xiaomi AX6000) or the driver default (Linksys, WPX8324).
#     N4_ECC=8 (default) | 4 | none  -> only the test image changes; the normal DTS stays until proven.
if AUTO:
    ecc = os.environ.get('N4_ECC', 'keep')
    if ecc == 'keep':
        n_e = 1
    elif ecc == 'none':
        s, n_e = re.subn(r'\n\t*nand-ecc-strength = <4>;', '\n\t\t/* N4 ECC test: strength left to the driver */', s)
        s = re.sub(r'\n\t*nand-ecc-step-size = <512>;', '', s)
    else:
        s, n_e = re.subn(r'nand-ecc-strength = <[0-9]+>;', f'nand-ecc-strength = <{ecc}>;   /* N4 ECC test (normal DTS: 4) */', s)
    assert n_e == 1, 'nand-ecc-strength line not found'
    print(f'ramtest2: NAND ECC strength for this test image = {ecc}')
tag ='RAM-TEST 2 (N4-auto) VARIANT generated by notes/tools/make_ramtest.py --auto' if AUTO else 'RAM-TEST VARIANT generated by notes/tools/make_ramtest.py'
s = s.replace('/dts-v1/;', '/dts-v1/;\n/* ' + tag + ' - NOT for flashing */', 1)
open(DST, 'w', encoding='utf-8', newline='\n').write(s)
total = len(re.findall(r'partition@', s)); ro = len(re.findall(r'read-only;', s))
print(f'ramtest DTS: {total} partitions, {ro} read-only (+{n_added} added), heartbeat on 4G blue -> {DST}')
if AUTO:
    writable = []
    for blk in re.findall(r'(partition@[0-9a-f]+ \{.*?\n\t*\};)', s, re.S):
        if 'read-only;' not in blk:
            writable.append(re.search(r'reg = <(0x[0-9a-f]+) ', blk).group(1))
    print(f'ramtest2: writable partitions: {writable}')
    assert sorted(writable) == ['0x0080000', '0x1e0000'], f'expected exactly spare slot 0x0080000 + APPSBLENV 0x1e0000 writable, got {writable}'
    assert ro == total - 2, 'all other partitions must be read-only'
else:
    assert ro >= total, 'not every partition is read-only'

# 2. private test files
key_file = os.path.join(KEYDIR, 'wifi_key.txt')
os.makedirs(os.path.join(PRIV, 'files', 'etc', 'uci-defaults'), exist_ok=True)
if not os.path.exists(key_file):
    key = ''.join(secrets.choice(string.ascii_letters + string.digits) for _ in range(16))
    open(key_file, 'w').write(key + '\n')
key = open(key_file).read().strip()
ud = f"""#!/bin/sh
# RAM-TEST ONLY (private, never in git): second way in = test Wi-Fi, plus a clear hostname.
uci set system.@system[0].hostname='Suncomm-RAMTEST'
uci commit system
for r in $(uci -q show wireless | sed -n "s/^wireless\\.\\([^.=]*\\)=wifi-device$/\\1/p"); do
	[ "$(uci -q get wireless.$r.band)" = "2g" ] || continue
	uci set wireless.$r.disabled='0'; uci set wireless.$r.country='MY'; uci set wireless.$r.channel='1'
	IF=default_$r
	uci -q get wireless.$IF >/dev/null || {{ uci set wireless.$IF=wifi-iface; uci set wireless.$IF.device=$r; }}
	uci set wireless.$IF.mode='ap'; uci set wireless.$IF.network='lan'
	uci set wireless.$IF.ssid='Suncomm-TEST'; uci set wireless.$IF.encryption='psk2'; uci set wireless.$IF.key='{key}'
	uci set wireless.$IF.disabled='0'   # run 8f: AP enabled like a normal setup; /etc/init.d/wifi24-late (final-image T9b fix) holds the 2.4 GHz radio until 130 s
done
uci commit wireless
exit 0
"""
open(os.path.join(PRIV, 'files', 'etc', 'uci-defaults', '99-ramtest'), 'w', newline='\n').write(ud)
if AUTO:
    src = os.path.join(ROOT, 'notes', 'tools')
    for a, b in (('n4auto/n4auto.sh', 'usr/sbin/n4auto.sh'), ('n4auto/n4auto.init', 'etc/init.d/n4auto'),
                 ('p7_ramtest_checks.sh', 'usr/share/n4/p7_ramtest_checks.sh')):
        d = os.path.join(PRIV, 'files', *b.split('/'))
        os.makedirs(os.path.dirname(d), exist_ok=True)
        open(d, 'w', newline='\n').write(open(os.path.join(src, *a.split('/')), encoding='utf-8').read().replace('\r\n', '\n'))
print(f'private test files in {PRIV}/files (test Wi-Fi key: {len(key)} chars, in wifi_key.txt, not shown)')

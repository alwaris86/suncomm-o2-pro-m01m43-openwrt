#!/usr/bin/env python3
"""Software test of our OpenWrt add-ons on a REAL 64-bit OpenWrt (official armsr/armv8 initramfs) in QEMU.

Runs inside a Debian container with qemu-system-aarch64 + python3-pexpect. Mounts:
  /port = F:/p-suncomm/notes (read-only)   /out = results folder
Tests (no secrets used; the first-boot template is filled with fake SSIDs/key):
  1. first-boot uci-defaults script on real OpenWrt uci (with 2 fake radios + the image's own network/system)
  2. TTL/hop-limit nft include loaded by the real fw4 + kernel nftables; rule visible on a dummy 'wwan0'
  3. signal-leds.sh: busybox syntax check + one --once run with fake LED folders and a fake mmcli
  4. init script syntax
"""
import base64, os, re, sys, time, urllib.request
import pexpect

BASE = 'https://downloads.openwrt.org/snapshots/targets/armsr/armv8/'
OUT = '/out'
LOG = open(os.path.join(OUT, 'qemu_test_console.log'), 'w')
results = []


def fetch_kernel():
    idx = urllib.request.urlopen(BASE, timeout=60).read().decode()
    m = re.search(r'href="(openwrt-armsr-armv8-generic-initramfs-kernel\.bin)"', idx)
    if not m:
        sys.exit('armsr initramfs kernel not found on ' + BASE)
    path = '/tmp/k.bin'
    urllib.request.urlretrieve(BASE + m.group(1), path)
    return path


def sh(p, cmd, timeout=60):
    """run a command in the guest; return its output (between markers)."""
    p.sendline(f'echo __S__; {cmd}; echo __E__ $?')
    p.expect(r'__E__ (\d+)', timeout=timeout)
    out = re.split(r'\r*\n__S__\r*\n', p.before)[-1]
    return out.strip(), int(p.match.group(1))


def put(p, local, remote):
    """copy a TEXT file into the guest and verify its md5.
    OpenWrt's busybox has no base64 applet, and the shell's line editor would eat tabs, so the lines
    are typed into `head -n N` (plain terminal input), slowly, one at a time."""
    import hashlib
    raw = open(local, 'rb').read()
    want = hashlib.md5(raw).hexdigest()
    lines = raw.decode('utf-8').split('\n')
    if lines and lines[-1] == '':
        lines = lines[:-1]
    sh(p, f'mkdir -p $(dirname {remote}); rm -f {remote}')
    p.sendline(f'head -n {len(lines)} > {remote}; echo __PUT__ $?')
    time.sleep(0.5)
    for line in lines:
        p.sendline(line)
        time.sleep(0.03)
    p.expect(r'__PUT__ ' + chr(92) + 'd', timeout=60)
    got, _ = sh(p, f'md5sum {remote}')
    if want not in got:
        sys.exit(f'upload of {local} damaged: {got!r} vs {want}')


def check(name, ok, detail=''):
    results.append((name, ok, detail))
    print(('PASS ' if ok else 'FAIL ') + name + (': ' + detail if detail else ''), flush=True)


kernel = fetch_kernel()
p = pexpect.spawn('qemu-system-aarch64', ['-M', 'virt', '-cpu', 'cortex-a53', '-m', '256', '-nographic',
                  '-kernel', kernel, '-append', 'console=ttyAMA0', '-netdev', 'user,id=n0',
                  '-device', 'virtio-net-pci,netdev=n0,romfile='], encoding='utf-8', codec_errors='replace', timeout=240)
p.logfile_read = LOG
p.expect('Please press Enter to activate this console', timeout=300)
time.sleep(5)
p.sendline('')
p.expect(r'root@[^:]*:[^#]*#', timeout=60)
time.sleep(20)                                   # let module loading finish
sh(p, 'dmesg -n 1; export PS1="# "')              # stop kernel messages mixing into our commands
check('boots real OpenWrt aarch64', True, sh(p, 'cat /etc/openwrt_release | grep DESCRIPTION')[0])

# ---- 1. first-boot script ----
tmpl = open('/port/openwrt-port/final-image/files/etc/uci-defaults/99-suncomm-firstboot').read()
tmpl = tmpl.replace('__SSID24__', 'TEST24').replace('__SSID5__', 'TEST5').replace('__WIFIKEY__', 'testkey123')
open('/tmp/99-test', 'w').write(tmpl)
put(p, '/tmp/99-test', '/tmp/99-test')
sh(p, "touch /etc/config/wireless; uci set wireless.radio0=wifi-device; uci set wireless.radio0.band=2g; "
      "uci set wireless.radio1=wifi-device; uci set wireless.radio1.band=5g; uci commit wireless")
info, _ = sh(p, 'wc -c /tmp/99-test; head -c 60 /tmp/99-test | head -2')
check('first-boot file arrived intact', str(len(tmpl.encode())) in info, info)
out, rc = sh(p, 'sh /tmp/99-test > /tmp/fb.out 2>&1; echo rc=$?; tail -5 /tmp/fb.out', timeout=120)
check('first-boot script runs (exit 0)', 'rc=0' in out, out[-300:])
want = {
    'network.lan.ipaddr': "'192.168.100.1'", 'network.lan.ip6assign': "'64'",
    'network.globals.packet_steering': "'1'", 'network.wwan.proto': "'modemmanager'",
    'network.wwan.allowedmode': "'5g'", 'network.wwan.apn': "'yes'",
    'dhcp.asus.ip': "'192.168.100.73'", 'wireless.radio0.channel': "'1'", 'wireless.radio1.channel': "'128'",
    'wireless.default_radio1.encryption': "'sae-mixed'", 'system.@system[0].hostname': "'Suncomm-O2'",
}
for k, v in want.items():
    got, _ = sh(p, f'uci -q get {k}')
    check(f'uci {k}', got.strip("'") == v.strip("'"), got)
fw, _ = sh(p, "uci show firewall | grep \"network=.*wwan\"")
check('wwan in firewall wan zone', "'wwan'" in fw or ' wwan' in fw, fw)

# ---- 2. TTL / hop-limit rule in the real firewall ----
put(p, '/port/openwrt-port/files/etc/nftables.d/10-suncomm-ttl.nft', '/etc/nftables.d/10-suncomm-ttl.nft')
sh(p, 'ip link add wwan0 type dummy 2>/dev/null; ip link set wwan0 up')
chk, _ = sh(p, 'fw4 check 2>&1 | tail -5')       # (fw4 print shows only the include line, not its content)
check('fw4 check: ruleset with the TTL include is valid', 'passes nftables check' in chk, chk[-300:])
out, rc = sh(p, 'fw4 reload 2>&1 | tail -3; nft list chain inet fw4 suncomm_ttl 2>&1', timeout=90)
check('fw4 loads the TTL include', rc == 0 and 'ttl set 64' in out and 'hoplimit set 64' in out, out[-300:])

# ---- 3./4. signal lights script + init script ----
put(p, '/port/openwrt-port/final-image/signal-leds.sh', '/usr/sbin/signal-leds.sh')
put(p, '/port/openwrt-port/final-image/files/etc/init.d/signal-leds', '/etc/init.d/signal-leds')
out, rc = sh(p, 'sh -n /usr/sbin/signal-leds.sh && sh -n /etc/init.d/signal-leds && echo syntax-ok')
check('signal-leds scripts: busybox syntax', rc == 0 and 'syntax-ok' in out, out)
open('/tmp/mmcli', 'w').write(r'''#!/bin/sh
case "$*" in *signal-get*) printf "modem.signal.5g.rsrp : -103.00\nmodem.signal.5g.snr : 17.00\n";; esac
exit 0
''')
open('/tmp/mkleds', 'w').write(r'''mkdir -p /tmp/leds /tmp/bin
for l in blue:wan-5 yellow:wan-5 blue:wan-4 yellow:wan-4 blue:status red:status; do
 mkdir -p /tmp/leds/$l; echo 0 > /tmp/leds/$l/brightness; echo 1 > /tmp/leds/$l/max_brightness; echo "[none]" > /tmp/leds/$l/trigger
done
sed "s#/sys/class/leds#/tmp/leds#g" /usr/sbin/signal-leds.sh > /tmp/sl.sh
''')
# the script only asks mmcli when a ModemManager process exists (as on the real router) -> fake one
open('/tmp/fakemm', 'w').write('#!/bin/sh\nwhile :; do sleep 60; done\n')
put(p, '/tmp/mmcli', '/tmp/bin/mmcli')
put(p, '/tmp/mkleds', '/tmp/mkleds')
put(p, '/tmp/fakemm', '/tmp/bin/ModemManager')
sh(p, 'chmod +x /tmp/bin/mmcli /tmp/bin/ModemManager; sh /tmp/mkleds; '
      '(/tmp/bin/ModemManager >/dev/null 2>&1 &); sleep 1; pidof ModemManager')
out, rc = sh(p, 'PATH=/tmp/bin:$PATH sh /tmp/sl.sh --once 2>&1 | tail -2; cat /tmp/leds/blue:wan-5/brightness /tmp/leds/yellow:wan-5/brightness')
check('signal-leds --once: -103 dBm / SINR 17 -> 5G blue', out.split()[-2:] == ['1', '0'], out)

p.sendline('poweroff'); time.sleep(3); p.terminate(force=True)
passed = sum(r[1] for r in results)
summary = f'{passed}/{len(results)} checks passed'
print(summary)
with open(os.path.join(OUT, 'qemu_test_result.txt'), 'w') as f:
    for n, ok, d in results:
        f.write(f"{'PASS' if ok else 'FAIL'}  {n}  {d[:200]!r}\n")
    f.write(summary + '\n')

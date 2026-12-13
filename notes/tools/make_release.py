#!/usr/bin/env python3
"""Build the release asset for GitHub (PC only; the result goes to dist/, which is not in git).
  python notes/tools/make_release.py 0.1.0
Creates dist/suncomm-o2-openwrt-port-v<ver>.zip (device tree, kernel patches, board files, final-image config,
key tools, docs) + dist/SHA256SUMS. Only files tracked by git are packed (so nothing private can slip in), and every
text file is scanned for secrets before packing; the script refuses to build if anything matches."""
import hashlib, io, os, re, subprocess, sys, zipfile

VER = sys.argv[1] if len(sys.argv) > 1 else '0.1.0'
NAME = f'suncomm-o2-openwrt-port-v{VER}'
INCLUDE = ['README.md', 'LICENSE', 'CHANGELOG.md', 'SECURITY.md', 'CONTRIBUTING.md',
           'hardware/', 'notes/openwrt-port/', 'docs/',
           'notes/tools/make_uboot_env.py', 'notes/tools/slot_rehearsal/', 'notes/tools/n4auto/',
           'notes/tools/docker/openwrt_build.sh', 'notes/tools/docker/openwrt_build_final.sh',
           'notes/tools/docker/fix_caldata_case.py', 'notes/tools/docker/uboot_rehearse_test.py',
           'notes/tools/docker/uboot_fallback_test.py', 'notes/tools/backup_check/verify_backup.ps1',
           'notes/tools/backup_check/VERIFY_BACKUP.bat', 'notes/tools/backup_check/README_BACKUP.txt',
           'notes/tools/n5_restore_spare_slot.sh', 'notes/tools/memwatch.sh']
SECRET = re.compile(r'(?i)(\b\d{15}\b|8960\d{15,16}|imei\s*[:=]\s*\d|iccid\s*[:=]\s*\d|tskey-[a-z]+-[A-Za-z0-9]{8,}|privkey|'
                    r'BEGIN (RSA|OPENSSH|EC) PRIVATE|58:48:49:[0-9a-f]{2}:[0-9a-f]{2}:[0-9a-f]{2}|584849[0-9a-f]{6}|'
                    r'2402:b400:[0-9a-f]{1,4}:[0-9a-f]{1,4}:[0-9a-f]{1,4}|100\.119\.\d+\.\d+|\b[A-Za-z0-9._%+-]+@(?!users\.noreply\.github\.com)(?:[A-Za-z0-9-]+\.)+[A-Za-z]{2,}\b(?![.-]?\d)|password\s*=\s*\S{6,})')

root = subprocess.check_output(['git', 'rev-parse', '--show-toplevel'], text=True).strip()
os.chdir(root)
tracked = subprocess.check_output(['git', 'ls-files'], text=True).splitlines()
files = sorted(f for f in tracked if any(f == i or (i.endswith('/') and f.startswith(i)) for i in INCLUDE))
# own wifi key (if present locally) must never appear
own = []
for k in ('recon/ramtest/wifi_key.txt',):
    if os.path.exists(k):
        v = open(k, encoding='utf-8').read().strip()
        if v: own.append(v)
bad = []
for f in files:
    data = open(f, 'rb').read()
    try: t = data.decode('utf-8')
    except UnicodeDecodeError: continue
    for m in SECRET.finditer(t):
        line = t[t.rfind(chr(10), 0, m.start()) + 1:t.find(chr(10), m.start())]
        if f.endswith('.patch') and '@' in m.group(0) and re.match(r'^(From|Signed-off-by|Co-developed-by|Reviewed-by):', line):
            continue   # public authorship lines of kernel patches
        if '@' in m.group(0) and re.search(r'(?i)copyright', line):
            continue   # public copyright line of an upstream file (e.g. ModemManager init script)
        if re.search(r"password\s*=\s*'?CHANGE_ME'?", m.group(0)):
            continue   # documented placeholder, not a real password
        bad.append(f'{f}: {m.group(0)[:30]}')
    for v in own:
        if v in t: bad.append(f'{f}: contains the private test Wi-Fi key')
if bad:
    print('REFUSED - possible secrets:'); print('\n'.join(bad[:40])); sys.exit(1)
os.makedirs('dist', exist_ok=True)
out = f'dist/{NAME}.zip'
with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED) as z:
    for f in files:
        z.write(f, f'{NAME}/{f}')
h = hashlib.sha256(open(out, 'rb').read()).hexdigest()
open('dist/SHA256SUMS', 'w', newline='\n').write(f'{h}  {NAME}.zip\n')
print(f'{out}: {len(files)} files, {os.path.getsize(out)} bytes, sha256 {h}')

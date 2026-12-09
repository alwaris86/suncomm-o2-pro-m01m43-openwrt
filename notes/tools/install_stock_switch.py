"""Install (or remove) the "Start OpenWrt" button on the SUNCOMM 3.4.2 side (the owner's request 2026-12-05).

CHANGES THE ROUTER (adds files to Suncomm's settings area /overlay). Run --yes ONLY after the owner says yes to it.
Run it after the real OpenWrt install, so the fingerprint matches the OpenWrt that is really in slot A.

  python notes/tools/install_stock_switch.py              dry run: shows what would be copied (default, nothing sent)
  python notes/tools/install_stock_switch.py --yes        install
  python notes/tools/install_stock_switch.py --remove --yes   remove again (Suncomm exactly as before)
  options: --image <sysupgrade.bin>  (default recon/openwrt_build_main/images_final/*sysupgrade.bin)
  For remote use set SUNCOMM_VIA=ts.

Files placed on Suncomm (all new, nothing of Suncomm's own is replaced):
  /usr/sbin/suncomm-start-openwrt                    the guarded switch (check | go)
  /usr/lib/lua/luci/controller/suncomm_switch.lua    menu entry System > Start OpenWrt (behind the Suncomm LuCI login)
  /usr/lib/lua/luci/view/suncomm_switch.htm          the page
  /etc/suncomm-switch/env_install_v2.bin             the install settings block (md5 7fdf7589...)
  /etc/suncomm-switch/openwrt_kernel.sha256          "<size> <sha256>" of the installed OpenWrt kernel
"""
import glob
import hashlib
import os
import subprocess
import sys
import tarfile
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, 'notes', 'openwrt-port', 'stock-switch')
ENV = os.path.join(ROOT, 'recon', 'uboot_env', 'env_install_v2.bin')
ENV_MD5 = '7fdf75893e85cb8dba9a99e3e75e5f79'
PY = sys.executable

FILES = [  # (local, router temp name, final path, mode)
    (os.path.join(SRC, 'usr/sbin/suncomm-start-openwrt'), 'ss_sw', '/usr/sbin/suncomm-start-openwrt', '755'),
    (os.path.join(SRC, 'usr/lib/lua/luci/controller/suncomm_switch.lua'), 'ss_ctl', '/usr/lib/lua/luci/controller/suncomm_switch.lua', '644'),
    (os.path.join(SRC, 'usr/lib/lua/luci/view/suncomm_switch.htm'), 'ss_view', '/usr/lib/lua/luci/view/suncomm_switch.htm', '644'),
    (ENV, 'ss_env', '/etc/suncomm-switch/env_install_v2.bin', '644'),
]


def run(cmd, allow_write=False):
    args = [PY, os.path.join(ROOT, 'suncomm_run.py')] + (['--allow-write'] if allow_write else []) + [cmd]
    r = subprocess.run(args, capture_output=True, text=True)
    return (r.stdout + r.stderr).strip()


def kernel_fingerprint(image):
    with tarfile.open(image) as t:
        m = [x for x in t.getmembers() if x.name.endswith('/kernel')]
        if len(m) != 1:
            sys.exit('ERROR: no single kernel in %s' % image)
        data = t.extractfile(m[0]).read()
    return '%d %s' % (len(data), hashlib.sha256(data).hexdigest())


def main():
    a = sys.argv[1:]
    yes, remove = '--yes' in a, '--remove' in a
    image = a[a.index('--image') + 1] if '--image' in a else (glob.glob(os.path.join(
        ROOT, 'recon/openwrt_build_main/images_final/*sysupgrade.bin')) or [''])[0]

    if remove:
        cmd = ('[ "$(uname -r)" = 4.4.60 ] || { echo "NOT on Suncomm - nothing removed"; exit 1; }; '
               + 'rm -f ' + ' '.join(f[2] for f in FILES) + ' /etc/suncomm-switch/openwrt_kernel.sha256; '
               'rmdir /etc/suncomm-switch 2>/dev/null; rm -rf /tmp/luci-indexcache /tmp/luci-modulecache; echo removed')
        print('remove command:\n ', cmd)
        if yes:
            print(run(cmd, allow_write=True))
        return

    if hashlib.md5(open(ENV, 'rb').read()).hexdigest() != ENV_MD5:
        sys.exit('ERROR: %s is not the proven install block' % ENV)
    fp = kernel_fingerprint(image)
    print('image      :', image)
    print('fingerprint:', fp[:30] + '...')
    tmp = tempfile.NamedTemporaryFile('w', delete=False, suffix='.sha256', newline='\n')
    tmp.write(fp + '\n'); tmp.close()
    files = FILES + [(tmp.name, 'ss_fp', '/etc/suncomm-switch/openwrt_kernel.sha256', '644')]
    cp = ' && '.join('cp /tmp/%s %s && chmod %s %s' % (t, d, m, d) for _, t, d, m in files)
    cmd = ('[ "$(uname -r)" = 4.4.60 ] || { echo "NOT on Suncomm - nothing installed"; exit 1; }; '
           '[ "$(md5sum < /tmp/ss_env | cut -d\' \' -f1)" = %s ] || { echo "settings block damaged in transfer"; exit 1; }; '
           'mkdir -p /etc/suncomm-switch && %s && rm -f %s && rm -rf /tmp/luci-indexcache /tmp/luci-modulecache '
           '&& echo installed && /usr/sbin/suncomm-start-openwrt check'
           % (ENV_MD5, cp, ' '.join('/tmp/' + f[1] for f in files)))
    print('files:')
    for l, t, d, m in files:
        print('  %-48s -> %s' % (os.path.relpath(l, ROOT) if l.startswith(ROOT) else '(fingerprint)', d))
    if not yes:
        print('\nDRY RUN - nothing sent. Add --yes only after the owner approves.')
        os.unlink(tmp.name)
        return
    for l, t, d, m in files:
        r = subprocess.run([PY, os.path.join(ROOT, 'notes/tools/router_put.py'), l, '/tmp/' + t], capture_output=True, text=True)
        if r.returncode:
            sys.exit('upload failed for %s: %s' % (t, r.stdout + r.stderr))
    os.unlink(tmp.name)
    print(run(cmd, allow_write=True))


if __name__ == '__main__':
    main()

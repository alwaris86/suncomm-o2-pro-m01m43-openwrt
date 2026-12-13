#!/usr/bin/env python3
"""PC test of suncomm_install_openwrt.py (no router needed, nothing leaves the PC).

    python installer/test_installer.py <release folder> <U-Boot backup file mtd11_0_APPSBL.bin>

Runs the real installer code; its router commands go into an armv7 Docker container holding a COPY of the Suncomm 3.4.2
root filesystem (recon/stock_3.4.2/sq) with a fake flash (installer/test_prepare.sh). ART/ledeinfo are random test bytes.
"""
import binascii, builtins, hashlib, io, os, shutil, struct, subprocess, sys, tarfile, tempfile

HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(HERE)
sys.path.insert(0, ROOT)
import suncomm_install_openwrt as I  # noqa: E402

REL, UBOOT = sys.argv[1], sys.argv[2]
CT = 'suncomm-installer-test'
TMP = tempfile.mkdtemp(prefix='insttest_')
results = []


def sh(cmd, inp=None):
    p = subprocess.run(['docker', 'exec', '-i', CT, 'chroot', '/work/root', '/usr/bin/env', '-i',
                        'PATH=/stub:/usr/sbin:/usr/bin:/sbin:/bin', 'SYS=/fsys', 'DEV=/fdev', 'PROC=/fproc',
                        '/bin/sh', '-c', cmd], input=inp, capture_output=True)
    return p.returncode, (p.stdout + p.stderr).decode('utf-8', 'replace')


def fget(path):
    return subprocess.run(['docker', 'exec', CT, 'cat', '/work/root' + path], capture_output=True).stdout


def fput(path, data):
    subprocess.run(['docker', 'exec', '-i', CT, 'sh', '-c', f'cat > /work/root{path}'], input=data, check=True)


def used_block():
    """The install block as it looks after use: U-Boot counted starts, the Firmware switch set fb_fell=yes."""
    items = [i for i in I.ENV_ITEMS if not i.startswith('fb_count=')] + ['fb_count=2', 'fb_fell=yes']
    data = (b''.join(i.encode() + b'\0' for i in items) + b'\0').ljust(65532, b'\0')
    return struct.pack('<I', binascii.crc32(data)) + data


OWRT_PW = ['admin']   # password OpenWrt accepts after the restart (a restored backup can bring another one)


class FakeRouter(I.Router):
    def connect(self, tries=3, quiet=False):
        if fget('/fake/mode').strip() == b'openwrt' and self.pw not in OWRT_PW:
            return 'auth'
        return True

    def run(self, cmd, timeout=120):
        rc, out = sh(cmd.replace('(sleep 5; reboot) >/dev/null 2>&1 &', 'reboot'))   # restart at once in the fake
        if 'suncomm-switch stock' in cmd:
            fput('/fdev/mtd10', used_block())
        return rc, out.replace('\r', '')

    def put(self, data, remote):
        fput(remote, data)
        return hashlib.md5(fget(remote)).hexdigest() == hashlib.md5(data).hexdigest()

    def close(self):
        pass


def reset(**over):
    subprocess.run(['docker', 'exec', CT, 'sh', '/in/test_prepare.sh'], check=True, capture_output=True)
    for k, v in over.items():
        fput(k, v)


def make_backup(d, mtd10=b'\0' * 65536, mtd13=None, mtd14=None, bad=False):
    os.makedirs(d, exist_ok=True)
    m13 = mtd13 if mtd13 is not None else fget('/fdev/mtd13'); m14 = mtd14 if mtd14 is not None else fget('/fdev/mtd14')
    for n, data in ((10, mtd10), (13, m13), (14, m14)):
        open(os.path.join(d, f'mtd{n}_x.bin'), 'wb').write(data)
    with open(os.path.join(d, 'backup_log.txt'), 'w') as f:
        for i in range(16):
            f.write(f'mtd{i} x size=1 got=1 md5_local=a md5_router=a {"MISMATCH" if (bad and i == 5) else "MATCH"}\n')
    return d


def run_tool(name, argv, answer, expect, check):
    I.Router = FakeRouter
    I.time.sleep = lambda s: None
    I.socket.create_connection = lambda *a, **k: type('S', (), {'close': lambda self: None})()
    I.suncomm_config.get = lambda ask_if_missing=False: {'ROUTER_WIFI': '192.0.2.1', 'USER': 'root', 'PASS': 'x', 'PORT': 22}
    answers = list(answer) if isinstance(answer, list) else [answer]
    builtins.input = lambda prompt='': answers.pop(0) if answers else ''
    I.getpass.getpass = lambda prompt='': OWRT_PW[-1]
    out = io.StringIO(); old = sys.stdout; sys.stdout = out
    try:
        sys.argv = ['x'] + argv
        I.main()
    except SystemExit:
        pass
    finally:
        sys.stdout = old
        if I.LOG:
            I.LOG.close(); os.remove(I.LOG.name); I.LOG = None
    text = out.getvalue()
    ok = (expect in text) and check()
    results.append((name, ok))
    print(f"{'PASS' if ok else 'FAIL'}  {name}", flush=True)
    if not ok:
        print('   ---\n   ' + text.replace('\n', '\n   ')[-2500:])


def md5_10(): return hashlib.md5(fget('/fdev/mtd10')).hexdigest()
def calls(): return fget('/fake/calls').decode()


def main():
    shutil.copy(os.path.join(HERE, 'test_prepare.sh'), os.path.join(TMP, 'test_prepare.sh'))
    shutil.copy(UBOOT, os.path.join(TMP, 'mtd11.bin'))
    shutil.copy(os.path.join(ROOT, 'recon', 'stock_3.4.2', '_symlinks.txt'), os.path.join(TMP, '_symlinks.txt'))
    open(os.path.join(TMP, 'mtd13.bin'), 'wb').write(os.urandom(458752))
    open(os.path.join(TMP, 'mtd14.bin'), 'wb').write(os.urandom(65536))
    with tarfile.open(os.path.join(REL, I.SYSUPGRADE)) as t:
        k = [m for m in t.getmembers() if m.name.endswith('/kernel')][0]
        open(os.path.join(TMP, 'kernel.bin'), 'wb').write(t.extractfile(k).read())
    subprocess.run(['docker', 'rm', '-f', CT], capture_output=True)
    subprocess.run(['docker', 'run', '-d', '--name', CT, '--platform', 'linux/arm/v7',
                    '-v', os.path.join(ROOT, 'recon', 'stock_3.4.2', 'sq') + ':/sq:ro', '-v', TMP + ':/in:ro',
                    'alpine', 'sleep', '3600'], check=True, capture_output=True)
    factory = open(os.path.join(REL, I.FACTORY), 'rb').read()
    ZERO = hashlib.md5(b'\0' * 65536).hexdigest()
    A = ['--install', '--image', REL]
    try:
        reset(); bk = make_backup(os.path.join(TMP, 'bk_ok'))
        run_tool('1 check only: ready, nothing written', ['--image', REL, '--backup', bk], '', 'CHECK ONLY: everything is ready',
                 lambda: md5_10() == ZERO and 'ubiformat' not in calls() and 'mtd write' not in calls())
        reset()
        run_tool('2 install: spare slot = image, settings block = tested one, restart, start confirmed',
                 A + ['--backup', bk], 'INSTALL', 'Start confirmed (fb_count 0)',
                 lambda: fget('/fdev/mtd16') == factory and md5_10() == I.ENV_MD5 and 'reboot' in calls()
                 and fget('/fdev/mtd13') == open(os.path.join(TMP, 'mtd13.bin'), 'rb').read())
        reset()
        run_tool('3 owner types something else: nothing written', A + ['--backup', bk], 'no', 'stopped by you',
                 lambda: md5_10() == ZERO and 'ubiformat' not in calls())
        reset()
        run_tool('4 backup of ANOTHER router: refused', A + ['--backup', make_backup(os.path.join(TMP, 'bk_o'), mtd13=os.urandom(458752))],
                 'INSTALL', 'No complete backup of THIS router', lambda: md5_10() == ZERO and 'ubiformat' not in calls())
        reset()
        run_tool('5 backup with a MISMATCH line: refused', A + ['--backup', make_backup(os.path.join(TMP, 'bk_b'), bad=True)],
                 'INSTALL', 'No complete backup of THIS router', lambda: 'ubiformat' not in calls())
        reset(**{'/fsys/class/ubi/ubi0/mtd_num': b'16\n'})
        run_tool('6 Suncomm running from slot A: refused', A + ['--backup', bk], 'INSTALL', 'runs from slot A',
                 lambda: 'ubiformat' not in calls())
        reset(**{'/etc/openwrt_release': b"DISTRIB_REVISION='3.4.1'\n"})
        run_tool('7 other Suncomm version: refused', A + ['--backup', bk], 'INSTALL', 'Suncomm version 3.4.1',
                 lambda: 'ubiformat' not in calls())
        reset(**{'/fdev/mtd11': os.urandom(655360)})
        run_tool('8 other boot loader: refused', A + ['--backup', bk], 'INSTALL', 'different boot loader',
                 lambda: 'ubiformat' not in calls())
        reset(**{'/fsys/class/mtd/mtd16/bad_blocks': b'1\n'})
        run_tool('9 spare slot with bad blocks: refused', A + ['--backup', bk], 'INSTALL', "mtd16_bad is '1'",
                 lambda: 'ubiformat' not in calls())
        reset(**{'/fake/kernel_vol': b'not the kernel'})
        run_tool('10 read-back differs: settings block NOT written, no restart', A + ['--backup', bk], 'INSTALL',
                 'did not check out', lambda: md5_10() == ZERO and 'mtd write' not in calls() and 'reboot' not in calls())
        reset(**{'/fake/ubiformat_rc': b'1'})
        run_tool('11 ubiformat error: settings block NOT written', A + ['--backup', bk], 'INSTALL', 'did not check out',
                 lambda: md5_10() == ZERO and 'mtd write' not in calls())
        reset(**{'/fdev/mtd10': b'\x11' * 65536})
        run_tool('12 settings changed since the backup: refused', A + ['--backup', bk], 'INSTALL', 'changed since your backup',
                 lambda: 'ubiformat' not in calls())
        dmg = os.path.join(TMP, 'rel_damaged'); shutil.copytree(REL, dmg)
        with open(os.path.join(dmg, I.FACTORY), 'r+b') as f:
            f.seek(5000); f.write(b'XX')
        reset()
        run_tool('13 damaged download: refused before connecting', ['--install', '--image', dmg, '--backup', bk], 'INSTALL',
                 'damaged or not from this release', lambda: calls() == '')
        # installed router that has run, then uninstall
        reset()
        run_tool('14a install', A + ['--backup', bk], 'INSTALL', 'Start confirmed', lambda: True)
        run_tool('14 already running OpenWrt: install refused (use sysupgrade)', A + ['--backup', bk], 'INSTALL',
                 'already runs OpenWrt', lambda: True)
        run_tool('15 uninstall from OpenWrt: switch, then original block back', ['--uninstall', '--backup', bk],
                 ['SUNCOMM', 'UNINSTALL'], 'Original start-up settings restored',
                 lambda: md5_10() == ZERO and 'suncomm-switch stock' in calls() and fget('/fdev/mtd16') == factory)
        run_tool('16 uninstall again: already uninstalled, nothing written', ['--uninstall', '--backup', bk], 'UNINSTALL',
                 'Already uninstalled', lambda: md5_10() == ZERO and calls().count('mtd write') == 2)
        reset()
        run_tool('17a install', A + ['--backup', bk], 'INSTALL', 'Start confirmed', lambda: True)
        fput('/fdev/mtd10', used_block()); fput('/fake/mode', b'stock\n')   # OpenWrt failed 3x -> Suncomm started
        run_tool('17 reinstall on Suncomm with a used block: accepted (check only)', ['--image', REL, '--backup', bk], '',
                 'already there (earlier install)', lambda: True)
        run_tool('18 uninstall on Suncomm with a used block: original back', ['--uninstall', '--backup', bk], 'UNINSTALL',
                 'Original start-up settings restored', lambda: md5_10() == ZERO and 'suncomm-switch' not in calls())
        # keep settings (--settings)
        tgz = os.path.join(TMP, 'settings.tar.gz')
        with tarfile.open(tgz, 'w:gz') as t:
            for n, d in (('etc/config/network', b"config interface 'lan'\n"), ('etc/suncomm/installed', b'x\n')):
                ti = tarfile.TarInfo(n); ti.size = len(d); t.addfile(ti, io.BytesIO(d))
        reset()
        run_tool('19 keep settings: archive lands as sysupgrade.tgz in the new rootfs_data (LZO), then start-up setting',
                 A + ['--backup', bk, '--settings', tgz], 'INSTALL', 'restored settings',
                 lambda: fget('/fake/rootfs_data/sysupgrade.tgz') == open(tgz, 'rb').read() and md5_10() == I.ENV_MD5
                 and 'mount -t ubifs -o compr=lzo /fdev/ubi1_2 /tmp/new_root' in calls() and 'umount /tmp/new_root' in calls())
        reset(**{'/fake/mount_rc': b'1'})
        run_tool('20 keep settings, mount fails: start-up setting NOT written', A + ['--backup', bk, '--settings', tgz], 'INSTALL',
                 'putting in your settings did not work (mount-failed)', lambda: md5_10() == ZERO and 'mtd write' not in calls())
        bad = os.path.join(TMP, 'notsettings.tar.gz'); open(bad, 'wb').write(b'hello')
        reset()
        run_tool('21 keep settings, not a settings backup: refused before connecting', A + ['--backup', bk, '--settings', bad],
                 'INSTALL', 'not an OpenWrt settings backup', lambda: calls() == '')
        reset(); OWRT_PW[:] = ['my-own-pw']
        run_tool('22 restored settings bring another password: asked once, start confirmed', A + ['--backup', bk, '--settings', tgz],
                 'INSTALL', 'Start confirmed', lambda: md5_10() == I.ENV_MD5)
        OWRT_PW[:] = ['admin']
    finally:
        subprocess.run(['docker', 'rm', '-f', CT], capture_output=True)
        shutil.rmtree(TMP, ignore_errors=True)
    n = sum(ok for _, ok in results)
    print(f'\n{n}/{len(results)} PASS')
    sys.exit(0 if n == len(results) else 1)


if __name__ == '__main__':
    main()

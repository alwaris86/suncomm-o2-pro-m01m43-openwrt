#!/usr/bin/env python3
"""Suncomm O2 Pro (M01M43) - guided OpenWrt installer and uninstaller.

    python suncomm_install_openwrt.py                 check only (changes nothing)
    python suncomm_install_openwrt.py --install       install OpenWrt into the spare slot (asks first)
    python suncomm_install_openwrt.py --uninstall     go back to Suncomm for good (asks first)
Options: --image FOLDER (the release files; default: the folder "firmware" next to this file)
         --settings FILE.tar.gz (keep settings: an OpenWrt settings backup, restored at OpenWrt's first start,
                    the same way OpenWrt's own update keeps settings)
         --backup FOLDER (your backup's mtd_backup folder; default: found by itself under recon/)

What --install does (the same guarded steps as every test install of this project):
  1. checks the router (Suncomm 3.4.2 running from slot B, known boot loader, spare slot healthy),
     the release files (SHA256SUMS) and that YOUR full backup exists and belongs to THIS router;
  2. copies OpenWrt to the router's memory and checks it;
  3. writes OpenWrt into the SPARE slot only, reads it back and compares;
  4. writes the start-up setting "start OpenWrt; after 3 failed starts, start Suncomm" and reads it back;
  5. restarts the router and waits until OpenWrt confirms a good start.
Suncomm stays untouched in its own slot. The boot chain, ART (Wi-Fi calibration) and ledeinfo are never written.

What --uninstall does: if OpenWrt runs, it first starts Suncomm (System -> Firmware switch, same command);
then, on Suncomm, it writes back YOUR backup's start-up settings block. OpenWrt stays unused in the spare slot
(a later Suncomm update overwrites it).
"""
import binascii, getpass, glob, hashlib, io, logging, os, re, socket, struct, subprocess, sys, tarfile, time

try:
    import paramiko
except ImportError:
    subprocess.check_call([sys.executable, '-m', 'pip', 'install', '--user', '-q', 'paramiko<4'])
    import paramiko

logging.getLogger('paramiko').setLevel(logging.CRITICAL)   # no tracebacks while the router restarts
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import suncomm_config  # noqa: E402

BOARD = 'IPQ5018/AP-MP03.5-C1'
REVISION = '3.4.2'
UBOOT_MD5 = 'e365ff9783bc63ccb5c75af5a68349f8'      # 0:APPSBL (U-Boot 2016.01) of Suncomm 3.4.2, tested with
ENV_MD5 = '7fdf75893e85cb8dba9a99e3e75e5f79'        # env_install_v2 (proven live since 2026-12-01)
FACTORY = 'openwrt-qualcommax-ipq50xx-suncomm_o2-squashfs-factory.ubi'
SYSUPGRADE = 'openwrt-qualcommax-ipq50xx-suncomm_o2-squashfs-sysupgrade.bin'
OPENWRT_DEFAULT_PASS = 'admin'
LOG = None

# U-Boot settings: start OpenWrt from the spare slot (0x80000); count failed starts; after 3 -> Suncomm (bootipq)
ENV_ITEMS = [
    'bootargs=console=ttyMSM0,115200n8 cnss2.bdf_integrated=0x24 cnss2.bdf_pci0=0x60 cnss2.bdf_pci1=0x60 cnss2.skip_radio_bmap=2',
    'bootcmd=if test "${fb_fell}" = yes; then bootipq; fi; setenv fb_next 1; if test "${fb_count}" = 1; then setenv fb_next 2; fi; '
    'if test "${fb_count}" = 2; then setenv fb_next 3; fi; if test "${fb_count}" = 3; then setenv fb_fell yes; saveenv; bootipq; fi; '
    'setenv fb_count ${fb_next}; saveenv; run fb_owrt; bootipq',
    'bootdelay=1', 'baudrate=115200', 'netmask=255.255.255.0', 'fb_count=0',
    'fb_args=console=ttyMSM0,115200n8 cnss2.bdf_integrated=0x24 cnss2.bdf_pci0=0x60 cnss2.bdf_pci1=0x60 cnss2.skip_radio_bmap=2 '
    'ubi.mtd=rootfs rootfstype=squashfs rootwait',
    'fb_wdt=mw.l 0x0b017008 0; mw.l 0x0b017004 1; mw.l 0x0b017010 0xf0000; mw.l 0x0b017014 0xf0000; mw.l 0x0b017008 1',
    'rb_modem_on=mw.l 0x0101b004 2; mw.l 0x0101b000 0x2c3',
    'fb_owrt=setenv bootargs ${fb_args}; run rb_modem_on; nand device 0 && setenv mtdids nand0=nand0 && '
    'setenv mtdparts mtdparts=nand0:0x3e00000@0x80000(fs) && ubi part fs && ubi read 0x44000000 kernel && run fb_wdt && '
    'bootm 0x44000000#config@mp03.5-c1',
]


def env_block():
    data = b''.join(i.encode() + b'\0' for i in ENV_ITEMS) + b'\0'
    data = data.ljust(0x10000 - 4, b'\0')
    blk = struct.pack('<I', binascii.crc32(data) & 0xffffffff) + data
    assert hashlib.md5(blk).hexdigest() == ENV_MD5, 'internal error: settings block differs from the tested one'
    return blk


def owrt_line_md5():
    """md5 of our 'fb_owrt=...' line + newline, as the router script prints it (mtd10_owrt). This line never
    changes while OpenWrt is installed; fb_count/fb_fell do (U-Boot and the Firmware switch rewrite the block)."""
    return hashlib.md5([i for i in ENV_ITEMS if i.startswith('fb_owrt=')][0].encode() + b'\n').hexdigest()


def say(msg=''):
    print(msg, flush=True)
    if LOG:
        LOG.write(time.strftime('%H:%M:%S ') + msg + '\n'); LOG.flush()


def stop(msg):
    say('\n[STOP] ' + msg)
    say('Nothing more was done. Your router is safe; ask in the project issues if you are unsure.')
    sys.exit(1)


def md5f(p):
    return hashlib.md5(open(p, 'rb').read()).hexdigest()


# ---------------------------------------------------------------- router connection
class Router:
    def __init__(self, host, user, pw, port=22):
        self.host, self.user, self.pw, self.port = host, user, pw, port
        self.c = None

    def connect(self, tries=3, quiet=False):
        for i in range(tries):
            try:
                c = paramiko.SSHClient(); c.set_missing_host_key_policy(paramiko.AutoAddPolicy())
                c.connect(self.host, port=self.port, username=self.user, password=self.pw, timeout=10,
                          banner_timeout=15, auth_timeout=15, allow_agent=False, look_for_keys=False)
                self.c = c; return True
            except paramiko.AuthenticationException:
                return 'auth'
            except Exception as e:
                if not quiet and i == tries - 1:
                    say(f'   cannot connect to {self.host}: {e}')
                time.sleep(3)
        return False

    def run(self, cmd, timeout=120):
        ch = self.c.get_transport().open_session(); ch.settimeout(timeout); ch.exec_command(cmd)
        buf = b''
        while True:
            d = ch.recv(65536)
            if not d: break
            buf += d
        buf += ch.recv_stderr(1 << 20)
        return ch.recv_exit_status(), buf.decode('utf-8', 'replace').replace('\r', '')

    def put(self, data, remote):
        assert remote.startswith('/tmp/')
        ch = self.c.get_transport().open_session(); ch.settimeout(600)
        ch.exec_command(f"cat > '{remote}'")
        for i in range(0, len(data), 1 << 20):
            ch.sendall(data[i:i + (1 << 20)])
        ch.shutdown_write(); rc = ch.recv_exit_status()
        _, out = self.run(f"md5sum < '{remote}'")
        return rc == 0 and out.split()[:1] == [hashlib.md5(data).hexdigest()]

    def close(self):
        if self.c: self.c.close(); self.c = None


def kv(text):
    return dict(l.split('=', 1) for l in text.splitlines() if '=' in l)


def login(cfg, want_openwrt_default=False):
    """Connect with the saved password, then the OpenWrt default, then ask."""
    host = cfg['ROUTER_WIFI']
    tried = []
    for pw in ([cfg.get('PASS')] + [OPENWRT_DEFAULT_PASS] if not want_openwrt_default else [OPENWRT_DEFAULT_PASS, cfg.get('PASS')]):
        if not pw or pw in tried: continue
        tried.append(pw)
        r = Router(host, cfg.get('USER', 'root'), pw, int(cfg.get('PORT', 22)))
        ok = r.connect()
        if ok is True: return r
        if ok is False: stop(f'The router does not answer at {host}. Is this PC on the router\'s Wi-Fi?')
    pw = getpass.getpass(f'   Router password for {host} (hidden): ')
    r = Router(host, cfg.get('USER', 'root'), pw, int(cfg.get('PORT', 22)))
    if r.connect() is not True: stop('Wrong password.')
    return r


def firmware(r):
    _, k = r.run('uname -r')
    k = k.strip()
    return 'suncomm' if k == '4.4.60' else ('openwrt' if k.startswith('6.') else 'unknown:' + k)


# ---------------------------------------------------------------- checks
def check_release(folder):
    say(f'[1] Release files in {folder}')
    f, s, sums = (os.path.join(folder, n) for n in (FACTORY, SYSUPGRADE, 'SHA256SUMS'))
    for p in (f, s, sums):
        if not os.path.isfile(p): stop(f'missing file: {p}\n       Download all files of the release into that folder.')
    want = {}
    for line in open(sums, encoding='utf-8', errors='replace'):
        m = re.match(r'([0-9a-f]{64})\s+\*?(\S+)', line.strip())
        if m: want[os.path.basename(m.group(2))] = m.group(1)
    for p in (f, s):
        n = os.path.basename(p); h = hashlib.sha256(open(p, 'rb').read()).hexdigest()
        if want.get(n) != h: stop(f'{n} is damaged or not from this release (sha256 does not match SHA256SUMS). Download it again.')
    img = open(f, 'rb').read()
    if img[:4] != b'UBI#' or len(img) > 60 * 1024 * 1024: stop('the factory file is not an installable UBI image')
    with tarfile.open(s) as t:
        ks = [m for m in t.getmembers() if m.name.endswith('/kernel')]
        if len(ks) != 1: stop('the sysupgrade file has no single kernel')
        kernel = t.extractfile(ks[0]).read()
    say(f'    OK: both files match SHA256SUMS; image {len(img) // 1024} KiB, kernel {len(kernel)} bytes')
    return img, len(kernel), hashlib.sha256(kernel).hexdigest()


def find_backup(given, router_md5):
    say('[3] Your full backup (Part 4 of the guide)')
    cands = [given] if given else sorted(glob.glob(os.path.join(HERE, 'recon', 'suncomm_recon_*', 'mtd_backup')), reverse=True)
    for d in cands:
        log = os.path.join(d, 'backup_log.txt')
        if not os.path.isfile(log): continue
        rows = {l.split()[0]: l for l in open(log, encoding='utf-8', errors='replace') if re.match(r'mtd\d+ ', l)}
        if not all(f'mtd{i}' in rows and rows[f'mtd{i}'].split()[-1] == 'MATCH' for i in range(0, 16)): continue
        files = {i: (glob.glob(os.path.join(d, f'mtd{i}_*.bin')) or [None])[0] for i in (10, 13, 14)}
        if not all(files.values()): continue
        if md5f(files[13]) != router_md5['13'] or md5f(files[14]) != router_md5['14']: continue
        say(f'    OK: {d}\n        (complete, checked, and ART + ledeinfo match THIS router)')
        return d, files[10]
    stop('No complete backup of THIS router found. Make one first (guide Part 4: suncomm_openwrt_recon_run.bat, choose 3),\n'
         '       keep two copies of it, then run this again. (Or give the folder with --backup.)')


def check_suncomm(r, f):
    say('[2] Router')
    _, out = r.run('sh /tmp/suncomm_install.sh check', 300)
    i = kv(out)
    say(f"    Suncomm {i.get('revision')} (kernel {i.get('kernel')}), board {i.get('board')}, running from mtd{i.get('running_mtd')}")
    problems = []
    if i.get('kernel') != '4.4.60': problems.append('not running Suncomm')
    if i.get('revision') != REVISION: problems.append(f"Suncomm version {i.get('revision')} (tested: {REVISION}; update or ask first)")
    if BOARD not in i.get('board', ''): problems.append('not an IPQ5018/AP-MP03.5-C1 board: this project is not for this device')
    if i.get('running_mtd') != '17':
        problems.append('Suncomm runs from slot A (mtd16). This installer supports only Suncomm in slot B for now: ask in the issues')
    want = {'mtd10_name': '0:APPSBLENV', 'mtd11_name': '0:APPSBL', 'mtd13_name': '0:ART', 'mtd14_name': 'ledeinfo',
            'mtd16_name': 'rootfs_1', 'mtd16_offset': '524288', 'mtd16_size': '65011712', 'mtd16_bad': '0', 'ubi1': 'no'}
    problems += [f'{k} is {i.get(k)!r}, expected {v!r}' for k, v in want.items() if i.get(k) != v]
    if i.get('mtd11_md5') != UBOOT_MD5: problems.append('a different boot loader (U-Boot) than the tested one')
    if not i.get('tools', '').endswith('ok') or 'missing' in i.get('tools', ''): problems.append('router tools ' + i.get('tools', '?'))
    if int(i.get('tmp_free_kb', '0') or 0) < 80 * 1024: problems.append('less than 80 MB free memory: restart the router first')
    if problems: stop('the router is not in a state this installer knows:\n       - ' + '\n       - '.join(problems))
    say('    OK: model, version, boot loader and spare slot are as tested')
    return i


# ---------------------------------------------------------------- actions
def confirm(word, text):
    say(text)
    a = input(f'\n    Type {word} and press Enter to go on (anything else stops): ').strip()
    if a != word: stop('stopped by you.')


def wait_openwrt(cfg):
    say('[7] Waiting for OpenWrt (about 3 minutes; the PC may lose Wi-Fi for a moment)...')
    t0 = time.time(); r = None; extra_pw = []
    while time.time() - t0 < 600:
        time.sleep(10)
        try:
            socket.create_connection((cfg['ROUTER_WIFI'], 22), timeout=3).close()
        except OSError:
            continue
        auth = 0
        for pw in (OPENWRT_DEFAULT_PASS, cfg.get('PASS')) + tuple(extra_pw):
            rr = Router(cfg['ROUTER_WIFI'], 'root', pw); ok = rr.connect(tries=1, quiet=True)
            if ok is True: r = rr; break
            auth += ok == 'auth'
        if not r and auth >= 2 and not extra_pw:
            # answers, but neither 'admin' nor the Suncomm password: OpenWrt with the password from the restored settings
            say('    The router answers with another password (the one from your restored settings).')
            extra_pw.append(getpass.getpass('    Type your OpenWrt password (hidden): '))
            continue
        if r:
            fw = firmware(r)
            if fw == 'openwrt': break
            if fw == 'suncomm':
                stop('Suncomm started instead of OpenWrt. That is the safety net working; your router is fine.\n'
                     '       Please open an issue with the file install_log_*.txt from this folder.')
            r.close(); r = None
    if not r: stop('OpenWrt did not answer within 10 minutes. Wait 10 more minutes; if the Wi-Fi does not come back,\n'
                   '       unplug the power 3 times (each within 5 minutes): Suncomm then starts by itself.')
    say(f'    OpenWrt is running ({int(time.time() - t0)} s). Waiting for the start confirmation...')
    for _ in range(60):
        _, c = r.run('fw_printenv -n fb_count 2>/dev/null')
        if c.strip() == '0':
            say('    Start confirmed (fb_count 0): OpenWrt is installed.'); r.close(); return True
        time.sleep(10)
    say('    OpenWrt runs, but the start was not confirmed yet. It may still be starting the 5G modem;\n'
        '    if it is not confirmed, Suncomm starts by itself after 3 failed starts.')
    r.close()


def check_settings(path):
    """A settings archive from OpenWrt (System -> Backup / Flash Firmware -> Generate archive, or sysupgrade -b)."""
    if not path: return None
    say(f'[1b] Settings to keep: {path}')
    if not os.path.isfile(path): stop('settings file not found')
    data = open(path, 'rb').read()
    if len(data) > 16 * 1024 * 1024: stop('settings file is too big for a settings backup')
    try:
        with tarfile.open(fileobj=io.BytesIO(data), mode='r:gz') as t:
            names = t.getnames()
    except Exception:
        stop('the settings file is not an OpenWrt settings backup (.tar.gz)')
    if not any(n.lstrip('./').startswith('etc/config/') for n in names):
        stop('the settings file has no etc/config/: not an OpenWrt settings backup')
    say(f'    OK: OpenWrt settings backup, {len(names)} entries')
    return data


def do_install(args, cfg):
    img, ksize, ksha = check_release(args.image)
    keep = check_settings(args.settings)
    r = login(cfg)
    fw = firmware(r)
    if fw == 'openwrt':
        stop('This router already runs OpenWrt. To update it use OpenWrt\'s page System -> Backup / Flash Firmware\n'
             '       with the sysupgrade file (keep settings ticked).')
    if fw != 'suncomm': stop(f'unknown firmware ({fw})')
    if not r.put(open(os.path.join(HERE, 'installer', 'install_remote.sh'), 'rb').read().replace(b'\r\n', b'\n'),
                 '/tmp/suncomm_install.sh'):
        stop('could not copy the helper script to the router')
    info = check_suncomm(r, args)
    bdir, env_backup = find_backup(args.backup, {'13': info['mtd13_md5'], '14': info['mtd14_md5']})
    state = info['mtd10_md5']
    if info.get('mtd10_owrt') == owrt_line_md5():
        say('    The start-up settings for OpenWrt are already there (earlier install): OpenWrt will be written again.')
    elif state != md5f(env_backup):
        stop('the start-up settings (0:APPSBLENV) changed since your backup. Make a new backup, then run this again.')
    elif b'fb_owrt=' in open(env_backup, 'rb').read():
        stop('your backup\'s start-up settings already contain OpenWrt settings: ask in the issues')
    if not args.install:
        say('\nCHECK ONLY: everything is ready. Run again with --install to install.'); r.close(); return
    confirm('INSTALL', '\n[4] Ready to install. What happens now:\n'
            '    - OpenWrt is written into the SPARE slot (about 3 minutes). Suncomm stays as it is.\n'
            '    - The start-up setting "start OpenWrt; after 3 failed starts, start Suncomm" is written.\n'
            + ('    - Your OpenWrt settings backup is put in, to be restored at the first start.\n' if keep else '')
            + '    - The router restarts. Do NOT unplug it until this window says it is finished.')
    say('[5] Copying OpenWrt to the router\'s memory...')
    if not r.put(img, '/tmp/openwrt_factory.ubi'): stop('copy failed or damaged; nothing was written')
    say('    copied and checked. Writing the spare slot (do not unplug)...')
    extra = ''
    if keep:
        if not r.put(keep, '/tmp/suncomm_settings.tgz'): stop('copy of the settings backup failed; nothing was written')
        extra = f' /tmp/suncomm_settings.tgz {hashlib.md5(keep).hexdigest()}'
    _, out = r.run(f'sh /tmp/suncomm_install.sh install /tmp/openwrt_factory.ubi {hashlib.md5(img).hexdigest()} {ksize} {ksha}{extra}', 900)
    i = kv(out)
    if 'FAIL' in i or i.get('kernel') != ksha:
        stop(f"writing the spare slot did not check out ({i.get('FAIL', 'kernel read-back differs')}).\n"
             '       The start-up settings were NOT changed, so the router keeps starting Suncomm.')
    say(f"    written and read back OK (volumes: {i.get('volumes', '').strip()})")
    if keep:
        if i.get('settings') != hashlib.md5(keep).hexdigest():
            stop(f"putting in your settings did not work ({i.get('settings', '?')}). OpenWrt is in the spare slot, but the\n"
                 '       start-up settings were NOT changed, so the router keeps starting Suncomm.\n'
                 '       Run again without --settings to install with fresh settings.')
        say('    settings backup put in and checked (restored at the first start)')
    say('[6] Writing the start-up setting...')
    blk = env_block()
    if not r.put(blk, '/tmp/suncomm_env.bin'): stop('copy of the settings block failed; nothing was written')
    _, out = r.run(f'sh /tmp/suncomm_install.sh setenv /tmp/suncomm_env.bin {ENV_MD5}', 120)
    i = kv(out)
    if i.get('readback') != ENV_MD5:
        stop(f"the start-up setting did not read back correctly ({i.get('FAIL', i.get('readback'))}).\n"
             '       Do NOT restart the router. Open an issue with install_log_*.txt; a helper can fix it remotely.')
    say('    written and read back OK. Restarting the router in 5 seconds.')
    r.run('rm -f /tmp/suncomm_install.sh; sync; (sleep 5; reboot) >/dev/null 2>&1 &')
    r.close(); time.sleep(20)
    wait_openwrt(cfg)
    if keep:
        say('\nDONE. OpenWrt started with your restored settings (same Wi-Fi, password and apps settings as in the backup).')
    else:
        say('\nDONE. Next: guide Part 6 (open https://192.168.100.1, log in root / admin, change the password at once).')


def do_uninstall(args, cfg):
    r = login(cfg)
    fw = firmware(r)
    if fw == 'openwrt':
        confirm('SUNCOMM', '\n[U1] OpenWrt is running. First the router starts Suncomm (the Firmware switch button).')
        rc, out = r.run('/usr/sbin/suncomm-switch stock', 60)
        say('    ' + out.strip().replace('\n', '\n    '))
        if rc != 0: stop('the switch to Suncomm did not start')
        r.close(); say('    waiting for Suncomm (about 2 minutes)...'); time.sleep(60)
        t0 = time.time(); r = None
        while time.time() - t0 < 600 and not r:
            time.sleep(10)
            for pw in (cfg.get('PASS'), OPENWRT_DEFAULT_PASS):
                rr = Router(cfg['ROUTER_WIFI'], 'root', pw); ok = rr.connect(tries=1, quiet=True)
                if ok is True:
                    if firmware(rr) == 'suncomm': r = rr; break
                    rr.close()
        if not r:
            say('    Suncomm did not answer with the saved password. When the Suncomm Wi-Fi is back, run this again.')
            sys.exit(1)
    elif fw != 'suncomm':
        stop(f'unknown firmware ({fw})')
    if not r.put(open(os.path.join(HERE, 'installer', 'install_remote.sh'), 'rb').read().replace(b'\r\n', b'\n'),
                 '/tmp/suncomm_install.sh'):
        stop('could not copy the helper script to the router')
    _, out = r.run('sh /tmp/suncomm_install.sh check', 300); i = kv(out)
    if i.get('kernel') != '4.4.60' or i.get('running_mtd') != '17' or i.get('mtd10_name') != '0:APPSBLENV':
        stop('the router is not in the expected Suncomm state')
    bdir, env_backup = find_backup(args.backup, {'13': i['mtd13_md5'], '14': i['mtd14_md5']})
    blk = open(env_backup, 'rb').read(); m = hashlib.md5(blk).hexdigest()
    if len(blk) != 65536 or b'fb_owrt=' in blk: stop('the backup\'s start-up settings block is not a Suncomm one')
    if i['mtd10_md5'] == m:
        say('\nAlready uninstalled: the start-up settings are the original ones. Suncomm starts every time.'); return
    if i.get('mtd10_owrt') != owrt_line_md5(): stop('the start-up settings are not the ones this installer wrote: ask in the issues')
    confirm('UNINSTALL', '\n[U2] The original start-up settings from your backup are written back.\n'
            '    After that the router always starts Suncomm, exactly as bought. OpenWrt stays unused in the spare slot.')
    if not r.put(blk, '/tmp/suncomm_env.bin'): stop('copy failed; nothing was written')
    _, out = r.run(f'sh /tmp/suncomm_install.sh setenv /tmp/suncomm_env.bin {m}', 120)
    if kv(out).get('readback') != m: stop('read-back does not match. Do NOT restart; open an issue with uninstall_log_*.txt')
    r.run('rm -f /tmp/suncomm_install.sh'); r.close()
    say('\nDONE. Original start-up settings restored (read back OK). Nothing else was changed; no restart needed.')


def main():
    global LOG
    import argparse
    p = argparse.ArgumentParser(description='Suncomm O2 Pro OpenWrt installer')
    p.add_argument('--install', action='store_true'); p.add_argument('--uninstall', action='store_true')
    p.add_argument('--image', default=os.path.join(HERE, 'firmware')); p.add_argument('--backup')
    p.add_argument('--settings', help='OpenWrt settings backup (.tar.gz) to restore at the first start')
    a = p.parse_args()
    env_block()   # self-test of the built-in settings block
    name = 'uninstall' if a.uninstall else 'install'
    LOG = open(os.path.join(HERE, time.strftime(f'{name}_log_%Y%m%d_%H%M%S.txt')), 'w', encoding='utf-8')
    cfg = suncomm_config.get(ask_if_missing=True)
    say(f'Suncomm O2 Pro OpenWrt {name}er - router {cfg["ROUTER_WIFI"]}')
    do_uninstall(a, cfg) if a.uninstall else do_install(a, cfg)


if __name__ == '__main__':
    main()

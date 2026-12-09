#!/usr/bin/env python3
"""P2/P3 rehearsal of the network-RAM-boot settings blocks in a real U-Boot (v2023.01 qemu_arm64, built like
stock: no FIT signature, BOOTM_LEN 64 MB) under qemu-system-aarch64.
  1. each env block is loaded with `env import -c <addr> 0x10000` = U-Boot's own CRC check (like reading flash)
  2. marker block: bootargs ends with suncomm_envtest=1, bootcmd unchanged (bootipq)
  3. ram-boot block, TFTP OFF: `run bootcmd` must give up (netretry=no) and reach `bootipq`
     (QEMU's U-Boot has no bootipq -> "Unknown command 'bootipq'" proves the fall-through)
  4. ram-boot block, TFTP ON (QEMU user-net TFTP serves our .itb): must reach "Starting kernel"
  5. a block with one flipped byte must be refused (bad CRC)
Only ipaddr/serverip are changed for QEMU's virtual network (10.0.2.15 -> 10.0.2.2); bootcmd stays byte-identical.
"""
import glob, os, shutil, time, pexpect

OUT = '/out'
ENV = '/env'
UB = '/out/u-boot.bin'
log = open(os.path.join(OUT, 'p3_console.log'), 'w')
res = []
os.makedirs('/tmp/tftp', exist_ok=True)
shutil.copy(sorted(glob.glob('/img/*initramfs-uImage.itb'))[0], '/tmp/tftp/suncomm-test.itb')
bad = open(os.path.join(ENV, 'env_ramboot.bin'), 'rb').read()
bad = bad[:100] + bytes([bad[100] ^ 0x01]) + bad[101:]
open('/tmp/env_bad.bin', 'wb').write(bad)


def check(name, ok, detail=''):
    res.append((name, ok, detail))
    print(('PASS ' if ok else 'FAIL ') + name + (': ' + detail if detail else ''), flush=True)


def uboot(envfile, tftp):
    net = 'user,id=n0' + (',tftp=/tmp/tftp' if tftp else '')
    p = pexpect.spawn('qemu-system-aarch64', ['-M', 'virt', '-cpu', 'cortex-a53', '-m', '1024', '-nographic',
                      '-bios', UB, '-netdev', net, '-device', 'virtio-net-pci,netdev=n0,romfile=',
                      '-device', f'loader,file={envfile},addr=0x50000000,force-raw=on'],
                      encoding='utf-8', codec_errors='replace', timeout=200)
    p.logfile_read = log
    p.expect('Hit any key to stop autoboot', timeout=120)
    p.sendline('')
    p.expect('=> ')
    return p


def cmd(p, c, until='=> ', timeout=200):
    p.sendline(c)
    p.expect(until, timeout=timeout)
    return p.before + (p.after if isinstance(p.after, str) else '')


def load(p):
    out = cmd(p, 'env import -c 0x50000000 0x10000')
    cmd(p, "setenv rb_net 'setenv ipaddr 10.0.2.15; setenv serverip 10.0.2.2'; setenv ipaddr 10.0.2.15; setenv serverip 10.0.2.2")
    return out


# 2. marker block
p = uboot(os.path.join(ENV, 'env_marker.bin'), False)
o = load(p)
check('marker block: CRC accepted by U-Boot', 'bad CRC' not in o and 'rror' not in o, o.strip().splitlines()[-1] if o.strip() else '')
ba = cmd(p, 'printenv bootargs')
check('marker block: bootargs ends with suncomm_envtest=1', 'skip_radio_bmap=2 suncomm_envtest=1' in ba)
bc = cmd(p, 'printenv bootcmd')
check('marker block: bootcmd unchanged (bootipq)', 'bootcmd=bootipq' in bc)
p.terminate(force=True)

# 3. ram-boot block, TFTP OFF
p = uboot(os.path.join(ENV, 'env_ramboot.bin'), False)
o = load(p)
check('ram-boot block: CRC accepted', 'bad CRC' not in o and 'rror' not in o)
bc = cmd(p, 'printenv bootcmd netretry')
check('ram-boot block: bootcmd + netretry=no present', 'tftpboot 0x44000000 suncomm-test.itb' in bc and 'netretry=no' in bc, bc.strip()[-160:])
t0 = time.time()
o = cmd(p, 'run bootcmd', until=r"Unknown command 'bootipq'|Starting kernel|=> ", timeout=400)
dt = int(time.time() - t0)
check('TFTP OFF: gives up and falls through to bootipq', "Unknown command 'bootipq'" in o and 'Starting kernel' not in o, f'after {dt}s')
p.terminate(force=True)

# 4. ram-boot block, TFTP ON
p = uboot(os.path.join(ENV, 'env_ramboot.bin'), True)
load(p)
o = cmd(p, 'run bootcmd', until=r"Starting kernel|Unknown command 'bootipq'|=> ", timeout=600)
check('TFTP ON: downloads our .itb', 'Bytes transferred' in o or 'done' in o, '')
check('TFTP ON: bootm config@mp03.5-c1 -> Starting kernel', 'Starting kernel' in o and "Using 'config@mp03.5-c1'" in o)
p.terminate(force=True)

# 5. damaged block
p = uboot('/tmp/env_bad.bin', False)
o = cmd(p, 'env import -c 0x50000000 0x10000')
check('damaged block refused (bad CRC)', 'bad CRC' in o or 'rror' in o, o.strip().splitlines()[-1] if o.strip() else '')
p.terminate(force=True)

passed = sum(r[1] for r in res)
with open(os.path.join(OUT, 'p3_result.txt'), 'w') as f:
    for n, ok, d in res:
        f.write(f"{'PASS' if ok else 'FAIL'}  {n}  {d[:160]!r}\n")
    f.write(f'{passed}/{len(res)} checks passed\n')
print(f'{passed}/{len(res)} checks passed')

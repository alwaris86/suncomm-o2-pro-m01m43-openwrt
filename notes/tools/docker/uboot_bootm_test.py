#!/usr/bin/env python3
"""S4: load OUR initramfs .itb with a real U-Boot (Debian u-boot-qemu, qemu_arm64) in qemu-system-aarch64 virt,
exactly like the planned UART-day sequence: image at 0x44000000, fdt_high 0x4A400000 (stock bootipq), then
`iminfo` + `bootm 0x44000000#config@mp03.5-c1`. Checks: FIT parsed, hashes OK, config selected, gzip kernel
unpacked to 0x41000000 within BOOTM_LEN, DTB loaded/relocated, "Starting kernel".
Afterwards (control) a wrong config name must be refused, and a corrupted copy must fail the hash check.
Runs in debian:bookworm-slim with qemu-system-arm u-boot-qemu python3-pexpect. Mounts: /img (ro), /out.
"""
import glob, os, shutil, sys, pexpect

OUT = '/out'
itb = sorted(glob.glob('/img/*initramfs-uImage.itb'))[0]
ub = '/usr/lib/u-boot/qemu_arm64/u-boot.bin'
log = open(os.path.join(OUT, 's4_console.log'), 'w')
res = []


def check(name, ok, detail=''):
    res.append((name, ok, detail))
    print(('PASS ' if ok else 'FAIL ') + name + (': ' + detail if detail else ''), flush=True)


def boot_uboot(image):
    p = pexpect.spawn('qemu-system-aarch64', ['-M', 'virt', '-cpu', 'cortex-a53', '-m', '1024', '-nographic',
                      '-nic', 'none', '-bios', ub,
                      '-device', f'loader,file={image},addr=0x44000000,force-raw=on'],
                      encoding='utf-8', codec_errors='replace', timeout=120)
    p.logfile_read = log
    p.expect('Hit any key to stop autoboot', timeout=120)
    p.sendline('')
    p.expect('=> ')
    return p


def cmd(p, c, timeout=120, until='=> '):
    p.sendline(c)
    p.expect(until, timeout=timeout)
    return p.before


# ---- 1. our image, exact UART-day sequence ----
p = boot_uboot(itb)
ver = cmd(p, 'version')
check('U-Boot (arm64) runs', 'U-Boot' in ver, ver.strip().splitlines()[1] if len(ver.strip().splitlines()) > 1 else ver.strip())
cmd(p, 'setenv fdt_high 0x4A400000')
info = cmd(p, 'iminfo 0x44000000')
open(os.path.join(OUT, 's4_iminfo.txt'), 'w').write(info)
check('iminfo: FIT recognised', 'FIT image found' in info, '')
check('iminfo: default config = config@mp03.5-c1', "Default Configuration: 'config@mp03.5-c1'" in info)
check('iminfo: image format accepted', 'Bad FIT' not in info and 'error' not in info.lower(), '')
out = cmd(p, 'bootm 0x44000000#config@mp03.5-c1', timeout=180, until=r'Starting kernel \.\.\.|=> |Error|ERROR')
out += p.after if isinstance(p.after, str) else ''
open(os.path.join(OUT, 's4_bootm.txt'), 'w').write(out)
check('bootm: selects config@mp03.5-c1', "Using 'config@mp03.5-c1' configuration" in out)
check('bootm: kernel hash OK', 'Verifying Hash Integrity ... sha1+ OK' in out or 'sha1+ OK' in out)
check('bootm: gzip kernel uncompressed (fits BOOTM_LEN)', 'Uncompressing Kernel Image' in out and 'too large' not in out.lower() and 'overwritten' not in out.lower())
check('bootm: flat device tree loaded', 'Flattened Device Tree' in out or 'Loading fdt from FIT' in out)
check('bootm: hands over -> "Starting kernel"', 'Starting kernel' in out, out.strip().splitlines()[-1] if out.strip() else '')
p.terminate(force=True)

# ---- 2. controls: wrong config name must fail; corrupted image must fail hash check ----
p = boot_uboot(itb)
bad = cmd(p, 'bootm 0x44000000#config@wrong', timeout=60)
check('control: wrong config refused', 'Starting kernel' not in bad and ('not found' in bad.lower() or 'error' in bad.lower() or 'bad' in bad.lower()), bad.strip().splitlines()[-1] if bad.strip() else '')
p.terminate(force=True)

broken = '/tmp/broken.itb'
shutil.copy(itb, broken)
with open(broken, 'r+b') as f:      # flip bytes in the middle of the kernel data
    f.seek(os.path.getsize(broken) // 3)
    f.write(b'\x00' * 64)
p = boot_uboot(broken)
cor = cmd(p, 'bootm 0x44000000#config@mp03.5-c1', timeout=180, until=r'Starting kernel \.\.\.|=> ')
check('control: corrupted image refused (hash)', 'Starting kernel' not in cor and ('Bad hash' in cor or 'bad' in cor.lower() or 'error' in cor.lower()), cor.strip().splitlines()[-1] if cor.strip() else '')
p.terminate(force=True)

passed = sum(r[1] for r in res)
with open(os.path.join(OUT, 's4_result.txt'), 'w') as f:
    for n, ok, d in res:
        f.write(f"{'PASS' if ok else 'FAIL'}  {n}  {d[:160]!r}\n")
    f.write(f'{passed}/{len(res)} checks passed\n')
print(f'{passed}/{len(res)} checks passed')

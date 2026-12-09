#!/usr/bin/env python3
"""Install design v2 ("env boot") logic test in QEMU U-Boot, PC only. env_install_v2_qemu.bin = env_install_v2.bin with
the OpenWrt boot (fb_owrt) and the watchdog replaced by echo markers; bootipq is unknown in QEMU (= "stock boot").
  1 count 0 -> 1, then OpenWrt boot path (fb_owrt) with the full bootargs
  2 count 2 -> 3, OpenWrt boot path
  3 count 3 -> fb_fell=yes saved, stock (bootipq) is the first boot action, no OpenWrt boot
  4 fb_fell=yes -> stock first, nothing counted
  5 env never touches NOR (no 'sf' command anywhere)"""
import pexpect
log = open('/out/install_v2_console.log', 'w'); res = []
def check(n, ok, d=''):
    res.append((n, ok)); print(('PASS ' if ok else 'FAIL ') + n + (': ' + d if d else ''), flush=True)
def boot():
    p = pexpect.spawn('qemu-system-aarch64', ['-M', 'virt', '-cpu', 'cortex-a53', '-m', '1024', '-nographic', '-nic', 'none',
        '-bios', '/ub/u-boot.bin', '-device', 'loader,file=/env/env_install_v2_qemu.bin,addr=0x50000000,force-raw=on'],
        encoding='utf-8', codec_errors='replace', timeout=120)
    p.logfile_read = log
    p.expect('Hit any key to stop autoboot'); p.sendline(''); p.expect('=> ')
    p.sendline('env import -c 0x50000000 0x10000'); p.expect('=> ')
    return p
def cmd(p, c, t=60):
    p.sendline(c); p.expect('=> ', timeout=t); return p.before
def var(p, n):
    o = cmd(p, f'printenv {n}').strip().splitlines(); return o[-1] if o else ''
STOCK = "Unknown command 'bootipq'"

p = boot(); out = cmd(p, 'run bootcmd')
check('1 count 0 -> 1', 'fb_count=1' in var(p, 'fb_count'))
i_o = out.find('OWRT-BOOT-HERE'); i_s = out.find(STOCK)
check('1 OpenWrt path runs first, with ubi.mtd=rootfs in bootargs', i_o >= 0 and (i_s < 0 or i_o < i_s) and 'ubi.mtd=rootfs rootfstype=squashfs rootwait' in out)
p.terminate(force=True)

p = boot(); cmd(p, 'setenv fb_count 2'); out = cmd(p, 'run bootcmd')
check('2 count 2 -> 3 and OpenWrt path', 'fb_count=3' in var(p, 'fb_count') and 'OWRT-BOOT-HERE' in out)
p.terminate(force=True)

p = boot(); cmd(p, 'setenv fb_count 3'); out = cmd(p, 'run bootcmd')
i_o = out.find('OWRT-BOOT-HERE'); i_s = out.find(STOCK)
check('3 count 3 -> fb_fell=yes and stock is the first boot action', 'fb_fell=yes' in var(p, 'fb_fell') and i_s >= 0 and (i_o < 0 or i_s < i_o), f'stock@{i_s} owrt@{i_o}')
p.terminate(force=True)

p = boot(); cmd(p, 'setenv fb_fell yes'); out = cmd(p, 'run bootcmd')
i_o = out.find('OWRT-BOOT-HERE'); i_s = out.find(STOCK)
check('4 fb_fell=yes -> stock first', i_s >= 0 and (i_o < 0 or i_s < i_o), f'stock@{i_s} owrt@{i_o}')
env = cmd(p, 'printenv')
check('5 no NOR command (sf) in the whole environment', ' sf ' not in env and 'sf probe' not in env)
p.terminate(force=True)
ok = sum(r[1] for r in res)
open('/out/install_v2_result.txt', 'w').write(''.join(f"{'PASS' if o else 'FAIL'}  {n}\n" for n, o in res) + f'{ok}/{len(res)} checks passed\n')
print(f'{ok}/{len(res)} checks passed')

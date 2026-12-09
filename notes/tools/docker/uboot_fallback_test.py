#!/usr/bin/env python3
"""Fallback (boot counter) logic test in QEMU U-Boot, PC only. env_fallback_qemu.bin = env_fallback.bin with NOR
simulated in RAM (0x48000000 + 0x40000 / 0x50000), reset and watchdog replaced by echo markers.
  1 fb_count 0 -> 1, watchdog armed, bootipq reached, nothing written
  2 fb_count 2 -> 3
  3 fb_count 3, both copies primaryboot 0 (OpenWrt selected) -> both copies = original (primaryboot 1), fb_fell=yes, fb_count=0
  4 fb_fell=yes -> plain bootipq: no counting, no watchdog marker"""
import pexpect
log = open('/out/fallback_console.log', 'w'); res = []
def check(n, ok, d=''):
    res.append((n, ok)); print(('PASS ' if ok else 'FAIL ') + n + (': ' + d if d else ''), flush=True)
P0 = '/bc/bootconfig_primaryboot0.bin'; P1 = '/bc/bootconfig_primaryboot1_original.bin'
def boot(c0=P0, c1=P0):
    p = pexpect.spawn('qemu-system-aarch64', ['-M', 'virt', '-cpu', 'cortex-a53', '-m', '1024', '-nographic', '-nic', 'none',
        '-bios', '/ub/u-boot.bin', '-device', 'loader,file=/env/env_fallback_qemu.bin,addr=0x50000000,force-raw=on',
        '-device', f'loader,file={c0},addr=0x48040000,force-raw=on', '-device', f'loader,file={c1},addr=0x48050000,force-raw=on',
        '-device', f'loader,file={P1},addr=0x49040000,force-raw=on'], encoding='utf-8', codec_errors='replace', timeout=120)
    p.logfile_read = log
    p.expect('Hit any key to stop autoboot'); p.sendline(''); p.expect('=> ')
    p.sendline('env import -c 0x50000000 0x10000'); p.expect('=> ')
    return p
def cmd(p, c, t=60):
    p.sendline(c); p.expect('=> ', timeout=t); return p.before
def var(p, n):
    o = cmd(p, f'printenv {n}').strip().splitlines(); return o[-1] if o else ''

p = boot(); out = cmd(p, 'run bootcmd')
check('1 count 0 -> 1', 'fb_count=1' in var(p, 'fb_count'))
check('1 watchdog armed + bootipq reached, no write', 'WDT-ARMED' in out and "Unknown command 'bootipq'" in out and 'RESET-HERE' not in out)
p.terminate(force=True)

p = boot(); cmd(p, 'setenv fb_count 2'); cmd(p, 'run bootcmd')
check('2 count 2 -> 3', 'fb_count=3' in var(p, 'fb_count'))
p.terminate(force=True)

p = boot(); cmd(p, 'setenv fb_count 3'); out = cmd(p, 'run bootcmd')
same0 = 'were the same' in cmd(p, 'cmp.b 0x48040000 0x49040000 0x1000')
same1 = 'were the same' in cmd(p, 'cmp.b 0x48050000 0x49040000 0x1000')
check('3 count 3: both copies back to stock (= original 4 KiB)', same0 and same1)
check('3 fb_fell=yes saved before the final reset (real reset stops the script there)', 'fb_fell=yes' in var(p, 'fb_fell') and out.count('RESET-HERE') == 3)
p.terminate(force=True)

p = boot(); cmd(p, 'setenv fb_fell yes'); cmd(p, 'setenv fb_count 1'); out = cmd(p, 'run bootcmd')
i_b = out.find("Unknown command 'bootipq'"); i_w = out.find('WDT-ARMED')
check('4 after fallback: bootipq is the FIRST action (a real boot never returns)', i_b >= 0 and (i_w < 0 or i_b < i_w), f'bootipq@{i_b} wdt@{i_w}')
p.terminate(force=True)

ok = sum(r[1] for r in res)
open('/out/fallback_result.txt', 'w').write(''.join(f"{'PASS' if o else 'FAIL'}  {n}\n" for n, o in res) + f'{ok}/{len(res)} checks passed\n')
print(f'{ok}/{len(res)} checks passed')

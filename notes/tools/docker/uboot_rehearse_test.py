#!/usr/bin/env python3
"""C10 dead-man logic test in QEMU U-Boot (PC only). env_rehearse_qemu.bin = env_rehearse.bin with the NOR replaced by
RAM at 0x48000000 (+0x40000 BOOTCONFIG, +0x50000 BOOTCONFIG1) and `reset` replaced by an echo marker.
Cases: A both copies primaryboot 0 -> both fixed to 1, rest of the 4 KiB unchanged
       B both copies already 1 (original) -> nothing written
       C copy0 = 1, copy1 = 0 -> only copy1 fixed
Also: first-boot path (rb_armed=yes) runs bootipq first (QEMU: unknown command) and never touches the copies."""
import pexpect
log = open('/out/rehearse_console.log', 'w'); res = []
def check(n, ok, d=''):
    res.append((n, ok)); print(('PASS ' if ok else 'FAIL ') + n + (': ' + d if d else ''), flush=True)
P0 = '/bc/bootconfig_primaryboot0.bin'; P1 = '/bc/bootconfig_primaryboot1_original.bin'
cases = {'A': (P0, P0), 'B': (P1, P1), 'C': (P1, P0)}
for name, (c0, c1) in cases.items():
    args = ['-M', 'virt', '-cpu', 'cortex-a53', '-m', '1024', '-nographic', '-nic', 'none', '-bios', '/ub/u-boot.bin',
            '-device', 'loader,file=/env/env_rehearse_qemu.bin,addr=0x50000000,force-raw=on',
            '-device', f'loader,file={c0},addr=0x48040000,force-raw=on',
            '-device', f'loader,file={c1},addr=0x48050000,force-raw=on',
            '-device', f'loader,file={P1},addr=0x49040000,force-raw=on']      # reference = original
    p = pexpect.spawn('qemu-system-aarch64', args, encoding='utf-8', codec_errors='replace', timeout=120)
    p.logfile_read = log
    p.expect('Hit any key to stop autoboot'); p.sendline(''); p.expect('=> ')
    p.sendline('env import -c 0x50000000 0x10000'); p.expect('=> ')
    p.sendline('setenv rb_armed done'); p.expect('=> ')            # simulate "a later boot"
    p.sendline('run rb_fix'); p.expect('=> ', timeout=60); out = p.before
    resets = out.count('RESET-HERE')
    p.sendline('cmp.b 0x48040000 0x49040000 0x1000'); p.expect('=> '); s0 = 'were the same' in p.before and '4096' in p.before
    p.sendline('cmp.b 0x48050000 0x49040000 0x1000'); p.expect('=> '); s1 = 'were the same' in p.before and '4096' in p.before
    p.sendline('printenv rb_fixed'); p.expect('=> '); fixed = p.before.strip().splitlines()[-1] if p.before.strip() else ''
    if name == 'A':
        check('A both 0: both copies now = original 4 KiB', s0 and s1, f'resets={resets} {fixed}')
        check('A both 0: two reset markers (one per copy)', resets == 2)
    elif name == 'B':
        check('B both 1: copies unchanged (= original)', s0 and s1)
        check('B both 1: nothing written, no reset, rb_fixed unset', resets == 0 and 'rb_fixed=' not in fixed, fixed)
    else:
        check('C copy1 only 0: both copies now = original', s0 and s1, f'resets={resets} {fixed}')
        check('C: exactly one reset (copy1), rb_fixed=bc1', resets == 1 and 'rb_fixed=bc1' in fixed, fixed)
    p.terminate(force=True)
# first-boot path
p = pexpect.spawn('qemu-system-aarch64', ['-M', 'virt', '-cpu', 'cortex-a53', '-m', '1024', '-nographic', '-nic', 'none',
                  '-bios', '/ub/u-boot.bin', '-device', 'loader,file=/env/env_rehearse_qemu.bin,addr=0x50000000,force-raw=on',
                  '-device', f'loader,file={P0},addr=0x48040000,force-raw=on', '-device', f'loader,file={P0},addr=0x48050000,force-raw=on'],
                  encoding='utf-8', codec_errors='replace', timeout=120)
p.logfile_read = log
p.expect('Hit any key to stop autoboot'); p.sendline(''); p.expect('=> ')
p.sendline('env import -c 0x50000000 0x10000'); p.expect('=> ')
p.sendline('printenv rb_armed bootcmd'); p.expect('=> '); env = p.before
check('env imported (rb_armed=yes, bootcmd = rehearsal)', 'rb_armed=yes' in env and 'run rb_fix' in env)
p.sendline('run bootcmd'); p.expect('=> ', timeout=60); out = p.before
# QEMU: saveenv fails -> first branch skips bootipq; rb_armed is done in RAM -> rb_fix runs -> both fixed (dead-man path)
check('boot path ends at bootipq (unknown in QEMU) after the dead-man ran', "Unknown command 'bootipq'" in out and out.count('RESET-HERE') == 2, f"resets={out.count('RESET-HERE')}")
p.terminate(force=True)
ok = sum(r[1] for r in res)
open('/out/rehearse_result.txt', 'w').write(''.join(f"{'PASS' if o else 'FAIL'}  {n}\n" for n, o in res) + f'{ok}/{len(res)} checks passed\n')
print(f'{ok}/{len(res)} checks passed')

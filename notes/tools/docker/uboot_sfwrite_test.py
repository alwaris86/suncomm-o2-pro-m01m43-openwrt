#!/usr/bin/env python3
"""Step 0 logic test in QEMU U-Boot (PC only): env_sfwrite_test_qemu.bin = env_sfwrite_test.bin with the NOR tail
simulated in RAM at 0x48000000 + 0x3F0000 (loaded with 4 KiB of 0xFF, like the real empty tail).
Checks: pattern written + compared (sfw_write=ok), area erased again to 0xFF (sfw_erase=ok), and a forced failure
(memory corrupted between write and compare) is reported as FAIL. QEMU cannot save the env -> rb_go is run directly."""
import pexpect
log = open('/out/sfwrite_console.log', 'w'); res = []
def check(n, ok, d=''):
    res.append((n, ok)); print(('PASS ' if ok else 'FAIL ') + n + (': ' + d if d else ''), flush=True)
def boot():
    p = pexpect.spawn('qemu-system-aarch64', ['-M', 'virt', '-cpu', 'cortex-a53', '-m', '1024', '-nographic', '-nic', 'none',
        '-bios', '/ub/u-boot.bin', '-device', 'loader,file=/env/env_sfwrite_test_qemu.bin,addr=0x50000000,force-raw=on',
        '-device', 'loader,file=/ff/ff4k.bin,addr=0x483f0000,force-raw=on'], encoding='utf-8', codec_errors='replace', timeout=120)
    p.logfile_read = log
    p.expect('Hit any key to stop autoboot'); p.sendline(''); p.expect('=> ')
    p.sendline('env import -c 0x50000000 0x10000'); p.expect('=> ')
    return p
def cmd(p, c, t=60):
    p.sendline(c); p.expect('=> ', timeout=t); return p.before

p = boot()
cmd(p, 'run rb_go')
w = cmd(p, 'printenv sfw_write'); e = cmd(p, 'printenv sfw_erase')
check('write pattern + compare -> sfw_write=ok', 'sfw_write=ok' in w, w.strip().splitlines()[-1])
check('erase back + compare -> sfw_erase=ok', 'sfw_erase=ok' in e, e.strip().splitlines()[-1])
cmd(p, 'mw.b 0x48100000 0xff 0x1000')
check('area is 0xFF again afterwards (like before)', 'were the same' in cmd(p, 'cmp.b 0x483f0000 0x48100000 0x1000'))
p.terminate(force=True)

# forced failure: env variant whose 'write' lands 4 KiB off target -> compare must say FAIL
p = pexpect.spawn('qemu-system-aarch64', ['-M', 'virt', '-cpu', 'cortex-a53', '-m', '1024', '-nographic', '-nic', 'none',
    '-bios', '/ub/u-boot.bin', '-device', 'loader,file=/env/env_sfwrite_test_qemu_bad.bin,addr=0x50000000,force-raw=on',
    '-device', 'loader,file=/ff/ff4k.bin,addr=0x483f0000,force-raw=on'], encoding='utf-8', codec_errors='replace', timeout=120)
p.logfile_read = log
p.expect('Hit any key to stop autoboot'); p.sendline(''); p.expect('=> ')
cmd(p, 'env import -c 0x50000000 0x10000'); cmd(p, 'run rb_go')
w = cmd(p, 'printenv sfw_write')
check('a wrong write is detected -> sfw_write=FAIL', 'sfw_write=FAIL' in w, w.strip().splitlines()[-1])
p.terminate(force=True)
ok = sum(r[1] for r in res)
open('/out/sfwrite_result.txt', 'w').write(''.join(f"{'PASS' if o else 'FAIL'}  {n}\n" for n, o in res) + f'{ok}/{len(res)} checks passed\n')
print(f'{ok}/{len(res)} checks passed')

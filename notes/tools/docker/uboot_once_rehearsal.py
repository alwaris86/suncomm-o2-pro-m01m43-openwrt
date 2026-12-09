#!/usr/bin/env python3
"""N3: rehearse the one-shot logic (env_once_test.bin / env_nand_ramtest.bin) in QEMU U-Boot.
QEMU's U-Boot keeps its env nowhere -> saveenv FAILS there -> proves the safety branch: when saving the
'done' flag fails, nothing is loaded and bootipq (= stock) runs. Also checks rb_armed is cleared in RAM."""
import pexpect
log = open('/out/n3_console.log', 'w'); res = []
def check(n, ok, d=''):
    res.append((n, ok, d)); print(('PASS ' if ok else 'FAIL ') + n + (': ' + d if d else ''), flush=True)
for name in ('env_once_test', 'env_nand_ramtest'):
    p = pexpect.spawn('qemu-system-aarch64', ['-M', 'virt', '-cpu', 'cortex-a53', '-m', '1024', '-nographic', '-nic', 'none',
                      '-bios', '/out/u-boot.bin', '-device', f'loader,file=/env/{name}.bin,addr=0x50000000,force-raw=on'],
                      encoding='utf-8', codec_errors='replace', timeout=120)
    p.logfile_read = log
    p.expect('Hit any key to stop autoboot'); p.sendline(''); p.expect('=> ')
    p.sendline('env import -c 0x50000000 0x10000'); p.expect('=> ')
    p.sendline('printenv bootcmd rb_armed rb_go'); p.expect('=> '); env = p.before
    check(f'{name}: imported (bootcmd + rb_armed=yes)', 'rb_armed=yes' in env and 'if test' in env, '')
    p.sendline('run bootcmd'); i = p.expect([r"Unknown command 'bootipq'", 'rb_go-would-run-here', 'nand', pexpect.TIMEOUT], timeout=60)
    out = p.before
    check(f'{name}: saveenv fails here -> rb_go NOT run, falls to bootipq', i == 0 and 'rb_go-would-run-here' not in out and 'ubi read' not in out, out.strip().splitlines()[-1] if out.strip() else '')
    p.expect('=> '); p.sendline('printenv rb_armed'); p.expect('=> ')
    check(f'{name}: rb_armed cleared to done', 'rb_armed=done' in p.before, '')
    p.terminate(force=True)
ok = sum(r[1] for r in res)
open('/out/n3_result.txt', 'w').write(''.join(f"{'PASS' if o else 'FAIL'}  {n}\n" for n, o, d in res) + f'{ok}/{len(res)} checks passed\n')
print(f'{ok}/{len(res)} checks passed')

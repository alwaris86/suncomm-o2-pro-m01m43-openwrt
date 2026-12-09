#!/usr/bin/env python3
"""P3b: ram-boot block with NO TFTP server answering at all (serverip = an address nobody owns), like the
router with the PC switched off. Expect: ARP/TFTP timeout, 'Not retrying', fall-through to bootipq, and the time."""
import os, time, pexpect
UB = '/out/u-boot.bin'
log = open('/out/p3b_console.log', 'w')
p = pexpect.spawn('qemu-system-aarch64', ['-M', 'virt', '-cpu', 'cortex-a53', '-m', '1024', '-nographic', '-bios', UB,
                  '-netdev', 'user,id=n0', '-device', 'virtio-net-pci,netdev=n0,romfile=',
                  '-device', 'loader,file=/env/env_ramboot.bin,addr=0x50000000,force-raw=on'],
                  encoding='utf-8', codec_errors='replace', timeout=600)
p.logfile_read = log
p.expect('Hit any key to stop autoboot'); p.sendline(''); p.expect('=> ')
for c in ['env import -c 0x50000000 0x10000', "setenv rb_net 'setenv ipaddr 10.0.2.15; setenv serverip 10.0.2.99'"]:
    p.sendline(c); p.expect('=> ')
t0 = time.time()
p.sendline('run bootcmd')
i = p.expect([r"Unknown command 'bootipq'", 'Starting kernel', pexpect.TIMEOUT], timeout=600)
dt = int(time.time() - t0)
ok = (i == 0)
r = f"{'PASS' if ok else 'FAIL'}  no server at all: falls through to bootipq after {dt}s\n"
open('/out/p3b_result.txt', 'w').write(r); print(r)
p.terminate(force=True)

#!/bin/sh
# Re-run P2 + P3 + P3b with the saved stock-like U-Boot (/out/u-boot.bin). PC only.
set -u
apt-get -qq update >/dev/null
apt-get -qq install -y --no-install-recommends qemu-system-arm python3-pexpect libubootenv-tool >/dev/null 2>&1
echo "== P2: fw_printenv (libubootenv) reads each block" > /out/p2_result.txt
for f in env_marker env_ramboot env_original; do
	printf '/env/%s.bin 0x0 0x10000\n' $f > /tmp/fw_$f.config
	echo "-- $f" >> /out/p2_result.txt
	fw_printenv -c /tmp/fw_$f.config >> /out/p2_result.txt 2>&1; echo "exit $?" >> /out/p2_result.txt
	printf 'serverip: '; fw_printenv -c /tmp/fw_$f.config serverip 2>&1 | tail -1
done >> /out/p2_result.txt
python3 /s/uboot_env_rehearsal.py
python3 /s/uboot_env_timeout.py

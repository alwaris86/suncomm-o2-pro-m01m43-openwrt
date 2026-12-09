#!/bin/sh
# P2 (independent CRC check with fw_printenv) + P3 (rehearsal in QEMU U-Boot). PC only.
set -u
apt-get -qq update >/dev/null
apt-get -qq install -y --no-install-recommends git ca-certificates make gcc gcc-aarch64-linux-gnu bison flex \
	libssl-dev python3 python3-setuptools swig python3-dev bc libgnutls28-dev uuid-dev qemu-system-arm \
	python3-pexpect libubootenv-tool >/dev/null 2>&1
echo "== P2: fw_printenv (libubootenv, independent of our generator) reads each block" > /out/p2_result.txt
for f in env_marker env_ramboot env_original; do
	printf '/env/%s.bin 0x0 0x10000\n' $f > /tmp/fw_$f.config
	echo "-- $f" >> /out/p2_result.txt
	fw_printenv -c /tmp/fw_$f.config >> /out/p2_result.txt 2>&1; echo "exit $?" >> /out/p2_result.txt
done
cd /tmp && git clone -q --depth 1 --branch v2023.01 https://source.denx.de/u-boot/u-boot.git u && cd u
make -s qemu_arm64_defconfig
./scripts/config --disable FIT_SIGNATURE --disable FIT_CIPHER --set-val SYS_BOOTM_LEN 0x4000000
make -s olddefconfig && make -s -j2 CROSS_COMPILE=aarch64-linux-gnu- >/out/p3_uboot_build.log 2>&1
python3 /s/uboot_env_rehearsal.py

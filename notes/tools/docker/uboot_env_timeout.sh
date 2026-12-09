#!/bin/sh
set -u
apt-get -qq update >/dev/null
apt-get -qq install -y --no-install-recommends git ca-certificates make gcc gcc-aarch64-linux-gnu bison flex \
	libssl-dev python3 python3-setuptools swig python3-dev bc libgnutls28-dev uuid-dev qemu-system-arm python3-pexpect >/dev/null 2>&1
if [ ! -f /out/u-boot.bin ]; then
	cd /tmp && git clone -q --depth 1 --branch v2023.01 https://source.denx.de/u-boot/u-boot.git u && cd u
	make -s qemu_arm64_defconfig
	./scripts/config --disable FIT_SIGNATURE --disable FIT_CIPHER --set-val SYS_BOOTM_LEN 0x4000000
	make -s olddefconfig && make -s -j2 CROSS_COMPILE=aarch64-linux-gnu- >/dev/null 2>&1 && cp u-boot.bin /out/
fi
python3 /s/uboot_env_timeout.py

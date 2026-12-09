#!/bin/sh
# S4 helper: build U-Boot (qemu_arm64) configured like the stock QSDK U-Boot 2016 where it matters for FIT:
#  - no FIT signature enforcement (stock has none; modern signature mode rejects '@' node names, CVE-2021-27097 fix)
#  - CONFIG_SYS_BOOTM_LEN = 64 MB (QSDK ipq5018.h value)
set -eu
apt-get -qq update >/dev/null
apt-get -qq install -y --no-install-recommends git ca-certificates make gcc gcc-aarch64-linux-gnu bison flex \
	libssl-dev python3 python3-setuptools swig python3-dev bc libgnutls28-dev uuid-dev qemu-system-arm python3-pexpect >/dev/null 2>&1
cd /tmp && git clone -q --depth 1 --branch v2023.01 https://source.denx.de/u-boot/u-boot.git u
cd u
make -s qemu_arm64_defconfig
./scripts/config --disable FIT_SIGNATURE --disable FIT_CIPHER --set-val SYS_BOOTM_LEN 0x4000000
make -s olddefconfig
grep -E "^CONFIG_FIT_SIGNATURE|^# CONFIG_FIT_SIGNATURE|^CONFIG_SYS_BOOTM_LEN|^CONFIG_FIT=|^CONFIG_GZIP" .config > /out/s4_uboot_config.txt
make -s -j2 CROSS_COMPILE=aarch64-linux-gnu- >/out/s4_uboot_build.log 2>&1
mkdir -p /usr/lib/u-boot/qemu_arm64 && cp u-boot.bin /usr/lib/u-boot/qemu_arm64/u-boot.bin
ls -l u-boot.bin >> /out/s4_uboot_config.txt
python3 /s/uboot_bootm_test.py

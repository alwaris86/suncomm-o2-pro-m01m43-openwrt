#!/bin/sh
# Install rehearsal: slot-A UBI = the real install image's volumes + a 1 MiB "testlog" volume for the proof.
# Volume ids as in OpenWrt's factory.ubi (kernel 0, rootfs 1 -> root=/dev/ubiblock0_1, rootfs_data 2 autoresize)
# plus testlog 3. Geometry = stock UBI on this board (PEB 128 KiB, min I/O 2048, sub-page 2048, VID offset 2048).
# Runs in debian:bookworm-slim. Mounts: /img (images_irehearsal, ro), /out (recon/irehearsal/nand).
set -eu
apt-get -qq update >/dev/null && apt-get -qq install -y --no-install-recommends mtd-utils python3-pip >/dev/null 2>&1
pip install -q --break-system-packages ubi_reader 2>&1 | tail -1
F=$(ls /img/*squashfs-factory.ubi)
rm -rf /tmp/x && ubireader_extract_images -o /tmp/x "$F" >/dev/null 2>&1
K=$(find /tmp/x -name "*vol-kernel*" | head -1); R=$(find /tmp/x -name "*vol-rootfs.ubifs" -o -name "*vol-rootfs" | head -1)
[ -n "$R" ] || R=$(find /tmp/x -name "*vol-rootfs*" ! -name "*rootfs_data*" | head -1)
echo "factory volumes: kernel=$(stat -c %s "$K") rootfs=$(stat -c %s "$R")"
head -c 1048576 /dev/zero > /tmp/testlog.bin
cat > /tmp/ubi.ini <<INI
[kernel]
mode=ubi
image=$K
vol_id=0
vol_type=dynamic
vol_name=kernel

[rootfs]
mode=ubi
image=$R
vol_id=1
vol_type=dynamic
vol_name=rootfs

[rootfs_data]
mode=ubi
vol_id=2
vol_type=dynamic
vol_name=rootfs_data
vol_size=1MiB
vol_flags=autoresize

[testlog]
mode=ubi
image=/tmp/testlog.bin
vol_id=3
vol_type=dynamic
vol_name=testlog
vol_size=1MiB
INI
mkdir -p /out
ubinize -o /out/irehearsal.ubi -p 128KiB -m 2048 -s 2048 -O 2048 /tmp/ubi.ini
ubireader_display_info /out/irehearsal.ubi 2>&1 | grep -E "Volume Name|vol_id|autoresize|reserved_pebs" | head -16
rm -rf /tmp/y && ubireader_extract_images -o /tmp/y /out/irehearsal.ubi >/dev/null 2>&1
k2=$(find /tmp/y -name "*vol-kernel*" | head -1); r2=$(find /tmp/y -name "*vol-rootfs*" ! -name "*rootfs_data*" | head -1)
echo "kernel  sha256 factory $(sha256sum < "$K" | cut -c1-16)  rehearsal $(head -c $(stat -c %s "$K") "$k2" | sha256sum | cut -c1-16)"
echo "rootfs  sha256 factory $(sha256sum < "$R" | cut -c1-16)  rehearsal $(head -c $(stat -c %s "$R") "$r2" | sha256sum | cut -c1-16)"
echo "KSIZE=$(stat -c %s "$K") KSHA=$(sha256sum < "$K" | cut -d' ' -f1)" > /out/kernel_ref.txt
(cd /out && sha256sum irehearsal.ubi > SHA256SUMS); cat /out/SHA256SUMS

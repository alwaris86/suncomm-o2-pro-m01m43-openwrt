#!/bin/sh
# N1: UBI image for the SPARE slot (mtd16): one dynamic volume "kernel" = RAM-test .itb.
# Geometry = stock UBI on this board: PEB 128 KiB, min I/O 2048, sub-page 2048, VID header offset 2048 (LEB 126976).
set -eu
apt-get -qq update >/dev/null && apt-get -qq install -y --no-install-recommends mtd-utils python3-pip >/dev/null 2>&1
pip install -q --break-system-packages ubi_reader 2>&1 | tail -1
ITB=$(ls /img/*initramfs-uImage.itb)
cat > /tmp/ubi.ini <<INI
[kernel]
mode=ubi
image=$ITB
vol_id=0
vol_type=dynamic
vol_name=kernel
INI
ubinize -o /out/ramtest.ubi -p 128KiB -m 2048 -s 2048 -O 2048 /tmp/ubi.ini
ls -l /out/ramtest.ubi
ubireader_display_info /out/ramtest.ubi 2>&1 | grep -E "PEB Size|Min I/O|VID Header|Volume Name|vol_type|Data Offset|LEB Size|image_seq" | sort -u | head -12
rm -rf /tmp/x && ubireader_extract_images -o /tmp/x /out/ramtest.ubi >/dev/null 2>&1
f=$(find /tmp/x -name "*kernel*" | head -1); echo "extracted: $f"
head -c $(stat -c %s $ITB) "$f" | sha256sum | cut -c1-64
sha256sum $ITB | cut -c1-64
sha256sum /out/ramtest.ubi > /out/SHA256SUMS

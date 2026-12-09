#!/bin/sh
# N4-auto: UBI image for the SPARE slot (mtd16): volume 0 "kernel" (dynamic) = ramtest2 .itb,
# volume 1 "testlog" (dynamic, 4 MiB, zeros) = where n4auto.sh stores its results (header "N4LOG v1 ..." + tar.gz).
# Geometry = stock UBI on this board: PEB 128 KiB, min I/O 2048, sub-page 2048, VID header offset 2048 (LEB 126976).
# Runs in debian:bookworm-slim. Mounts: /img (images_ramtest2, ro), /out (recon/ramtest2/nand).
set -eu
apt-get -qq update >/dev/null && apt-get -qq install -y --no-install-recommends mtd-utils python3-pip >/dev/null 2>&1
pip install -q --break-system-packages ubi_reader 2>&1 | tail -1
ITB=$(ls /img/*initramfs-uImage.itb)
head -c 4194304 /dev/zero > /tmp/testlog.bin
cat > /tmp/ubi.ini <<INI
[kernel]
mode=ubi
image=$ITB
vol_id=0
vol_type=dynamic
vol_name=kernel

[testlog]
mode=ubi
image=/tmp/testlog.bin
vol_id=1
vol_type=dynamic
vol_name=testlog
vol_size=4MiB
INI
ubinize -o /out/ramtest2.ubi -p 128KiB -m 2048 -s 2048 -O 2048 /tmp/ubi.ini
ls -l /out/ramtest2.ubi
ubireader_display_info /out/ramtest2.ubi 2>&1 | grep -E "PEB Size|Min I/O|VID Header|Volume Name|vol_type|Data Offset|LEB Size|image_seq|reserved_pebs|vol_id" | sort | uniq -c | head -20
rm -rf /tmp/x && ubireader_extract_images -o /tmp/x /out/ramtest2.ubi >/dev/null 2>&1
find /tmp/x -type f -exec ls -l {} \;
k=$(find /tmp/x -name "*kernel*" | head -1); t=$(find /tmp/x -name "*testlog*" | head -1)
echo "kernel volume (first $(stat -c %s $ITB) B) sha256: $(head -c $(stat -c %s $ITB) "$k" | sha256sum | cut -c1-64)"
echo ".itb                                 sha256: $(sha256sum $ITB | cut -c1-64)"
echo "testlog volume: $(stat -c %s "$t" 2>/dev/null) B extracted, non-zero bytes: $(tr -d '\000' < "$t" 2>/dev/null | wc -c)"
(cd /out && sha256sum ramtest2.ubi > SHA256SUMS)
cat /out/SHA256SUMS

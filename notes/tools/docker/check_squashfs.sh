#!/bin/sh
# Cross-check squashfs images with the real unsquashfs (read-only; lists only, extracts nothing).
for f in /r/suncomm_recon_20261128_221106/unpacked/rootfs/ubi_fixed/ubi_rootfs.bin \
         /r/suncomm_recon_20261128_221106/unpacked/rootfs_1/ubi/ubi_rootfs.bin \
         /r/official_3.4.2/ubi/ubi_rootfs.bin; do
    echo "## $f"
    unsquashfs -s "$f" 2>&1 | grep -E 'Compression|Block size|Number of (inodes|fragments)|Filesystem size'
    reg=$(unsquashfs -lls "$f" 2>/dev/null | grep -c '^-')
    lnk=$(unsquashfs -lls "$f" 2>/dev/null | grep -c '^l')
    echo "regular files: $reg  symlinks: $lnk"
done

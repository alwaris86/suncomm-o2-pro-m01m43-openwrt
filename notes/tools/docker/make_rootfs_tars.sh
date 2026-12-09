#!/bin/sh
# Extract both squashfs images inside Linux (case-sensitive) and save them as tar archives,
# so names that differ only in letter case (e.g. xt_dscp.ko / xt_DSCP.ko) are both kept.
set -u
for slot in rootfs rootfs_1; do
    case $slot in rootfs) src=/r/unpacked/rootfs/ubi_fixed/ubi_rootfs.bin; tag=3.4.2 ;; rootfs_1) src=/r/unpacked/rootfs_1/ubi/ubi_rootfs.bin; tag=1.5.2 ;; esac
    rm -rf /tmp/x && unsquashfs -q -d /tmp/x "$src" >/dev/null 2>&1
    tar -C /tmp/x -cf "/out/stock_${tag}_${slot}.tar" .
    f=$(find /tmp/x -type f | wc -l); l=$(find /tmp/x -type l | wc -l)
    t=$(tar -tf "/out/stock_${tag}_${slot}.tar" | grep -c -E 'xt_(dscp|DSCP)\.ko$')
    echo "$slot ($tag): $f files, $l symlinks -> stock_${tag}_${slot}.tar ($t of 2 xt_dscp/xt_DSCP present)"
done

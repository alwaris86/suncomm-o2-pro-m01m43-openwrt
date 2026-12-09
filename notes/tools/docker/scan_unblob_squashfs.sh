#!/bin/sh
# Install sasquatch (onekey-sec v4.5.1-6) and let Unblob extract the squashfs of both slots.
# Inputs read-only; output in /out/unblob_sqfs/<slot>/
set -u
curl -sfL -o /tmp/sasquatch.deb https://github.com/onekey-sec/sasquatch/releases/download/sasquatch-v4.5.1-6/sasquatch_1.0_amd64.deb \
  && dpkg -i /tmp/sasquatch.deb >/dev/null 2>&1
command -v sasquatch && sasquatch -version 2>&1 | head -1
for slot in rootfs rootfs_1; do
    case $slot in rootfs) src=/r/unpacked/rootfs/ubi_fixed/ubi_rootfs.bin ;; rootfs_1) src=/r/unpacked/rootfs_1/ubi/ubi_rootfs.bin ;; esac
    out=/out/unblob_sqfs/$slot; mkdir -p "$out"
    unblob -e "$out" --report "$out.report.json" -d 3 "$src" > "$out.log" 2>&1
    reg=$(find "$out" -type f | wc -l); lnk=$(find "$out" -type l | wc -l)
    err=$(grep -c "ExtractorDependencyNotFound" "$out.log")
    echo "$slot: files $reg, symlinks $lnk, missing-extractor errors $err"
done

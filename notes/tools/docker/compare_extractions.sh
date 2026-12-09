#!/bin/sh
# Compare file lists: unsquashfs listing vs Unblob extract vs our Windows extract, inside Linux.
S=/r/unpacked/rootfs/ubi_fixed/ubi_rootfs.bin
unsquashfs -lls "$S" 2>/dev/null | awk '$1 ~ /^-/ {sub(/^squashfs-root\//,"",$NF); print $NF}' | sort > /tmp/sq.txt
U=$(find /t/unblob_sqfs/rootfs -type d -name '*squashfs_v4_le_extract' | head -1)
(cd "$U" && find . -type f | sed 's#^\./##' | sort) > /tmp/ub.txt
(cd /r/unpacked/rootfs/fs && find . -type f ! -name _symlinks.txt | sed 's#^\./##' | sort) > /tmp/win.txt
echo "unsquashfs regular files: $(wc -l < /tmp/sq.txt)"
echo "unblob squashfs files:    $(wc -l < /tmp/ub.txt)"
echo "Windows extract files:    $(wc -l < /tmp/win.txt)"
echo "== in unsquashfs but not in Windows extract =="; comm -23 /tmp/sq.txt /tmp/win.txt
echo "== in unblob but not in unsquashfs =="; comm -13 /tmp/sq.txt /tmp/ub.txt | head -20
echo "== in unsquashfs but not in unblob =="; comm -23 /tmp/sq.txt /tmp/ub.txt | head -20
echo "== outside the squashfs extract =="; find /t/unblob_sqfs/rootfs -type f ! -path '*squashfs_v4_le_extract*'
echo "== case-insensitive duplicates in squashfs list =="; tr 'A-Z' 'a-z' < /tmp/sq.txt | sort | uniq -d

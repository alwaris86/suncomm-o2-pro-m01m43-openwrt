#!/bin/sh
# PC test of the installer (installer/test_installer.py starts this inside an armv7 container).
# Builds /work/root = a COPY of the Suncomm 3.4.2 root filesystem (its own BusyBox and musl), plus a fake flash:
#   /fsys/class/{mtd,ubi}/...  sysfs facts like on the router      /fdev/mtd*  files standing in for the flash
# and stubs for the commands that touch hardware (ubiformat, ubiattach, ubidetach, mtd, reboot, uname, fw_printenv).
set -e
R=/work/root
rm -rf $R; mkdir -p /work; cp -a /sq $R
# the Windows copy of the root filesystem has no symlinks (only their names in _symlinks.txt): recreate the ones needed
ln -sf libc.so $R/lib/ld-musl-arm.so.1
while read -r p; do case "$p" in ./bin/*|./sbin/*|./usr/bin/*|./usr/sbin/*) [ -e "$R/$p" ] || ln -s /bin/busybox "$R/$p";; esac; done < /in/_symlinks.txt
mkdir -p $R/stub $R/fake $R/fdev $R/fproc/device-tree $R/tmp
printf 'Qualcomm Technologies, Inc. IPQ5018/AP-MP03.5-C1\0' > $R/fproc/device-tree/model
echo stock > $R/fake/mode
mk() { d=$R/fsys/class/mtd/mtd$1; mkdir -p $d; echo "$2" > $d/name; echo "$3" > $d/size; echo "${4:-0}" > $d/offset; echo 0 > $d/bad_blocks; }
mk 10 0:APPSBLENV 65536; mk 11 0:APPSBL 655360; mk 13 0:ART 458752; mk 14 ledeinfo 65536
mk 16 rootfs_1 65011712 524288; mk 17 rootfs 65011712 65536000
mkdir -p $R/fsys/class/ubi/ubi0; echo 17 > $R/fsys/class/ubi/ubi0/mtd_num
head -c 65536 /dev/zero > $R/fdev/mtd10
cp /in/mtd11.bin $R/fdev/mtd11
cp /in/mtd13.bin $R/fdev/mtd13; cp /in/mtd14.bin $R/fdev/mtd14
head -c 1048576 /dev/zero > $R/fdev/mtd16
for n in 10 11 13 14 16; do ln -sf mtd$n $R/fdev/mtd${n}ro; done
cp /in/kernel.bin $R/fake/kernel_vol

cat > $R/stub/uname <<'EOF'
#!/bin/sh
[ "$1" = -r ] || exec /bin/busybox uname "$@"
[ "$(cat /fake/mode)" = openwrt ] && echo 6.18.0 || cat /fake/kernel 2>/dev/null || echo 4.4.60
EOF
cat > $R/stub/ubiformat <<'EOF'
#!/bin/sh
echo "ubiformat $*" >> /fake/calls
cp "$4" "$1"; exit $(cat /fake/ubiformat_rc 2>/dev/null || echo 0)
EOF
cat > $R/stub/ubiattach <<'EOF'
#!/bin/sh
echo "ubiattach $*" >> /fake/calls
mkdir -p /fsys/class/ubi/ubi1; i=0
for n in kernel rootfs rootfs_data; do mkdir -p /fsys/class/ubi/ubi1_$i; echo $n > /fsys/class/ubi/ubi1_$i/name; i=$((i+1)); done
cp /fake/kernel_vol /fdev/ubi1_0
EOF
cat > $R/stub/ubidetach <<'EOF'
#!/bin/sh
echo "ubidetach $*" >> /fake/calls; rm -rf /fsys/class/ubi/ubi1 /fsys/class/ubi/ubi1_* /fdev/ubi1_0
EOF
cat > $R/stub/mtd <<'EOF'
#!/bin/sh
echo "mtd $*" >> /fake/calls
[ "$1" = write ] && cp "$2" "$3"
EOF
cat > $R/stub/reboot <<'EOF'
#!/bin/sh
echo reboot >> /fake/calls
if tr '\000' '\n' < /fdev/mtd10 | grep -q '^fb_owrt=' && ! tr '\000' '\n' < /fdev/mtd10 | grep -q '^fb_fell=yes'; then
	echo openwrt > /fake/mode; else echo stock > /fake/mode; fi
EOF
printf '#!/bin/sh\necho 0\n' > $R/stub/fw_printenv
printf "#!/bin/sh\necho \"Filesystem 1K-blocks Used Available Use%% Mounted\"\necho \"tmpfs 250000 1000 249000 1%% /tmp\"\n" > $R/stub/df
cat > $R/usr/sbin/suncomm-switch <<'EOF'
#!/bin/sh
echo "suncomm-switch $*" >> /fake/calls
[ "$1" = stock ] && { echo "OK: next start = Suncomm"; echo stock > /fake/mode; }
EOF
cat > $R/stub/mount <<'EOF2'
#!/bin/sh
echo "mount $*" >> /fake/calls; exit $(cat /fake/mount_rc 2>/dev/null || echo 0)
EOF2
cat > $R/stub/umount <<'EOF2'
#!/bin/sh
echo "umount $*" >> /fake/calls; mkdir -p /fake/rootfs_data; mv "$1"/* /fake/rootfs_data/
EOF2
chmod 755 $R/stub/* $R/usr/sbin/suncomm-switch
echo prepared

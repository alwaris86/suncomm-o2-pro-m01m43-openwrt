#!/bin/sh
# Check the install-rehearsal factory image (PC only, suncomm-tools-pro container, /img = images_irehearsal ro):
# rehearsal files inside the squashfs, enabled at boot, original BOOTCONFIG md5, DTB partition flags, FIT config, bootargs.
P=$(command -v python3)
cd /tmp
ubireader_extract_images -o x /img/*factory.ubi >/dev/null 2>&1
R=$(find x -name "*vol-rootfs.ubifs"); K=$(find x -name "*vol-kernel.ubifs")
unsquashfs -q -d sq "$R" >/dev/null 2>&1
echo "== files"
for f in etc/init.d/irehearse etc/init.d/wifi24-late usr/sbin/irehearse.sh usr/sbin/suncomm-selftest; do
	[ -x sq/$f ] && echo "  ok executable: $f" || echo "  MISSING/not executable: $f"
done
echo "  bootconfig_orig md5: $(md5sum < sq/etc/irehearse/bootconfig_orig.bin | cut -c1-32) (want 1b2796653a50e12330a4abfaa0e511bd)"
echo "  enabled at boot: $(ls sq/etc/rc.d | grep -E 'irehearse|wifi24' | tr '\n' ' ')"
echo "  fw_printenv/fw_setenv: $(ls sq/usr/sbin/fw_printenv sq/usr/sbin/fw_setenv 2>/dev/null | wc -l)/2  ubiupdatevol: $(ls sq/usr/sbin/ubiupdatevol 2>/dev/null | wc -l)  mtd: $(ls sq/sbin/mtd 2>/dev/null | wc -l)"
echo "== DTB inside the kernel FIT"
fdtget -t bx "$K" /images/fdt-1 data | $P -c "import sys;open('/tmp/d.dtb','wb').write(bytes(int(x,16) for x in sys.stdin.read().split()))"
dtc -I dtb -O dts /tmp/d.dtb 2>/dev/null > /tmp/d.dts
for l in 0:BOOTCONFIG 0:BOOTCONFIG1 0:APPSBLENV 0:SBL1 0:APPSBL 0:ART ledeinfo rootfs_1 rootfs; do
	ro=$(grep -A3 "label = \"$l\";" /tmp/d.dts | grep -c 'read-only')
	printf "  %-14s %s\n" "$l" "$( [ "$ro" -ge 1 ] && echo read-only || echo WRITABLE)"
done
echo "  read-only partitions total: $(grep -c 'read-only' /tmp/d.dts)"
echo "  FIT configurations: $(fdtget -l "$K" /configurations | tr '\n' ' ')"
echo "  bootargs: $(grep -m1 'bootargs' /tmp/d.dts | tr -s '\t ' ' ')"

#!/bin/sh
# Check the FINAL factory image (PC only, suncomm-tools-pro container, /img = images_final ro): our files inside the
# squashfs, rc.d, first-boot set, packages, DTB partition flags + headerless/WAN PHY, FIT configs, bootargs. No secrets printed.
P=$(command -v python3)
cd /tmp
ubireader_extract_images -o x /img/*factory.ubi >/dev/null 2>&1
echo "== UBI volumes: $(find x -name '*.ubifs' | sed 's|.*vol-||' | tr '\n' ' ')"
R=$(find x -name "*vol-rootfs.ubifs"); K=$(find x -name "*vol-kernel.ubifs")
unsquashfs -q -d sq "$R" >/dev/null 2>&1
echo "== files"
for f in etc/init.d/suncomm-bootok etc/init.d/wifi24-late etc/init.d/signal-leds usr/sbin/suncomm-selftest usr/sbin/signal-leds.sh usr/sbin/fw_setenv usr/sbin/fw_printenv; do
	[ -x sq/$f ] && echo "  ok executable: $f" || echo "  MISSING/not executable: $f"
done
for f in etc/sysctl.d/90-suncomm-wwan.conf etc/hotplug.d/iface/99-suncomm-wwan-rps etc/uci-defaults/96-suncomm-switchports etc/uci-defaults/99-suncomm-firstboot etc/modules-boot.d/30-dsa-notag etc/nftables.d/10-suncomm-ttl.nft etc/rc.button/BTN_0 lib/firmware/ath11k/IPQ5018/hw1.0/board-2.bin lib/firmware/ath11k/QCN6122/hw1.0/board-2.bin; do
	[ -e sq/$f ] && echo "  ok: $f" || echo "  MISSING: $f"
done
echo "  tag_none.ko: $(find sq/lib/modules -name 'tag_none.ko' | wc -l)  rtl8365mb: $(find sq/lib/modules -name 'rtl8365mb*.ko' | wc -l)  realtek phy: $(find sq/lib/modules -name 'realtek*.ko' | wc -l)"
echo "  wifi ifaces enabled in firstboot: $(grep -c "IF.disabled=.0." sq/etc/uci-defaults/99-suncomm-firstboot)  bootok waits 300 s: $(grep -c "lt 300" sq/etc/init.d/suncomm-bootok)"
echo "  first-boot placeholders left: $(grep -c '__[A-Z0-9]*__' sq/etc/uci-defaults/99-suncomm-firstboot)  ASUS MAC filled: $(grep -c "dhcp.asus.mac='fc:34:97:" sq/etc/uci-defaults/99-suncomm-firstboot)  bootok in firstboot: $(grep -c suncomm-bootok sq/etc/uci-defaults/99-suncomm-firstboot)"
echo "  02_network suncomm lan: $(grep -A1 'suncomm,o2)' sq/etc/board.d/02_network | grep -o 'ucidef_set_interface_lan "[^"]*"')"
echo "== DTB inside the kernel FIT"
fdtget -t bx "$K" /images/fdt-1 data | $P -c "import sys;open('/tmp/d.dtb','wb').write(bytes(int(x,16) for x in sys.stdin.read().split()))"
dtc -I dtb -O dts /tmp/d.dtb 2>/dev/null > /tmp/d.dts
for l in 0:BOOTCONFIG 0:BOOTCONFIG1 0:APPSBLENV 0:SBL1 0:APPSBL 0:ART ledeinfo rootfs_1 rootfs; do
	ro=$(grep -A3 "label = \"$l\";" /tmp/d.dts | grep -c 'read-only')
	printf "  %-14s %s\n" "$l" "$( [ "$ro" -ge 1 ] && echo read-only || echo WRITABLE)"
done
echo "  read-only partitions total: $(grep -c 'read-only' /tmp/d.dts)  headerless: $(grep -c 'realtek,headerless-cpu-port' /tmp/d.dts)  wan phy-handle: $(grep -c 'phy-handle' /tmp/d.dts)"
echo "  FIT configurations: $(fdtget -l "$K" /configurations | tr '\n' ' ')"
echo "  bootargs: $(grep -m1 'bootargs' /tmp/d.dts | tr -s '\t ' ' ')"

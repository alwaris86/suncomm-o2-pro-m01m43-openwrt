#!/bin/sh
# C10 slot-switch rehearsal - BOOTCONFIG step, runs on the STOCK 3.4.2 (slot B active). NOR write (owner-approved).
#   sh c10_switch.sh check    -> guards + vendor cross-check only, nothing written
#   sh c10_switch.sh switch   -> BOOTCONFIG then BOOTCONFIG1 := primaryboot 0 (one copy at a time, read-back each)
#   sh c10_switch.sh revert   -> both copies := original (primaryboot 1), read-back each (abort path)
# Files in /tmp: bc0.bin (= bootconfig_primaryboot0.bin, md5 158d0f21...), bc1.bin (original, md5 1b279665...).
# Only byte 0x80 differs between the two (rootfs.primaryboot 1 -> 0). The reboot is a separate, later command.
set -u
MODE=${1:-}
M0=158d0f21fff33439003c41069d68b7cd     # primaryboot 0
M1=1b2796653a50e12330a4abfaa0e511bd     # original, primaryboot 1
die() { echo "STOP: $*"; exit 1; }
ok() { echo "  ok: $*"; }
md() { md5sum < "$1" | cut -d' ' -f1; }

echo "== guards"
[ "$(uname -r)" = 4.4.60 ] || die "not the stock kernel"; ok "stock kernel 4.4.60"
[ "$(cat /sys/class/ubi/ubi0/mtd_num)" = 17 ] || die "ubi0 is not on mtd17"; ok "running from slot B (ubi0 on mtd17)"
for n in 2:0:BOOTCONFIG:262144 3:0:BOOTCONFIG1:327680; do
	i=${n%%:*}; rest=${n#*:}; name=${rest%:*}; off=${rest##*:}
	[ "$(cat /sys/class/mtd/mtd$i/name)" = "$name" ] && [ "$(cat /sys/class/mtd/mtd$i/offset)" = "$off" ] && \
	[ "$(cat /sys/class/mtd/mtd$i/size)" = 65536 ] || die "mtd$i is not $name @$off (64 KiB)"
	ok "mtd$i = $name @$off"
done
[ "$(md /tmp/bc0.bin)" = $M0 ] || die "/tmp/bc0.bin md5"; [ "$(md /tmp/bc1.bin)" = $M1 ] || die "/tmp/bc1.bin md5"; ok "prepared files md5"
avail=$(awk '/MemAvailable/{print $2}' /proc/meminfo); ok "MemAvailable $avail kB"

write_copy() {   # write_copy <mtd index> <file> <expected md5>
	mtd write "$2" /dev/mtd$1 >/dev/null 2>&1; rc=$?
	rb=$(md /dev/mtd$1ro)
	echo "  mtd$1 write rc=$rc read-back $rb"
	[ "$rb" = "$3" ]
}

case "$MODE" in
check|switch)
	[ "$(cat /proc/boot_info/rootfs/primaryboot)" = 1 ] || die "primaryboot (SMEM) is not 1"
	[ "$(md /dev/mtd2ro)" = $M1 ] && [ "$(md /dev/mtd3ro)" = $M1 ] || die "BOOTCONFIG copies are not the original"; ok "both copies = original (primaryboot 1)"
	# vendor cross-check: let the stock driver build the primaryboot-0 table, compare with our file (table = first 0x150 bytes)
	echo 0 > /proc/boot_info/rootfs/primaryboot
	cat /proc/boot_info/getbinary_bootconfig > /tmp/vend0.bin
	echo 1 > /proc/boot_info/rootfs/primaryboot
	[ "$(cat /proc/boot_info/rootfs/primaryboot)" = 1 ] || die "could not set SMEM back to 1"
	n=$(wc -c < /tmp/vend0.bin)
	# The stock driver bumps the "age" field (offset 4, u32) when it builds a table for writing (2026-12-01: flash 2,
	# driver 3). We keep age 2 (only byte 0x80 changes; both copies identical, as today). Compare all else.
	va=$(dd if=/tmp/vend0.bin bs=1 skip=4 count=1 2>/dev/null | hexdump -e '1/1 "%u"')
	fa=$(dd if=/tmp/bc0.bin bs=1 skip=4 count=1 2>/dev/null | hexdump -e '1/1 "%u"')
	vm=$( { head -c 4 /tmp/vend0.bin; dd if=/tmp/vend0.bin bs=1 skip=8 count=328 2>/dev/null; } | md5sum | cut -d' ' -f1)
	fm=$( { head -c 4 /tmp/bc0.bin;   dd if=/tmp/bc0.bin   bs=1 skip=8 count=328 2>/dev/null; } | md5sum | cut -d' ' -f1)
	if [ "$vm" = "$fm" ]; then
		ok "stock driver's primaryboot-0 table ($n B) = our file except age (driver $va, ours $fa = flash today)"
	else die "stock driver's table differs from our file beyond the age byte - nothing written"; fi
	rm -f /tmp/vend0.bin
	[ "$MODE" = check ] && { echo "CHECK PASS (nothing written)"; exit 0; }
	echo "== write BOOTCONFIG (mtd2) := primaryboot 0"
	if ! write_copy 2 /tmp/bc0.bin $M0; then
		echo "  mtd2 verify FAILED -> restoring original to mtd2"; write_copy 2 /tmp/bc1.bin $M1 || echo "  !! mtd2 restore failed too"
		die "switch aborted; mtd3 untouched"
	fi
	ok "mtd2 = primaryboot 0"
	echo "== write BOOTCONFIG1 (mtd3) := primaryboot 0"
	if ! write_copy 3 /tmp/bc0.bin $M0; then
		echo "  mtd3 verify FAILED -> restoring original to mtd3 and mtd2"
		write_copy 3 /tmp/bc1.bin $M1; write_copy 2 /tmp/bc1.bin $M1
		die "switch aborted"
	fi
	ok "mtd3 = primaryboot 0"
	echo "SWITCH PASS: both copies select slot A (1.5.2) from the next boot"
	;;
revert)
	for i in 2 3; do
		if [ "$(md /dev/mtd${i}ro)" = $M1 ]; then ok "mtd$i already original"
		else write_copy $i /tmp/bc1.bin $M1 || die "mtd$i revert verify failed"; ok "mtd$i = original"; fi
	done
	echo "REVERT PASS: both copies = original (primaryboot 1)"
	;;
*) die "usage: $0 check|switch|revert";;
esac

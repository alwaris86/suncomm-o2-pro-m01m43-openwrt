#!/bin/sh
# Suncomm O2 Pro OpenWrt installer - the part that runs ON THE ROUTER (Suncomm 3.4.2 side), in /tmp only.
# The PC tool suncomm_install_openwrt.py uploads it and calls one action at a time:
#   check                                   read-only facts (key=value lines)
#   install <ubi> <md5> <ksize> <ksha256> [<settings.tgz> <md5>]
#                                           guarded ubiformat of the SPARE slot (mtd16 "rootfs_1" at 0x80000),
#                                           then kernel read-back -> "kernel=<sha256>"; with a settings archive:
#                                           it goes into the new rootfs_data as sysupgrade.tgz -> "settings=<md5>"
#   setenv  <block> <md5>                   guarded write of the U-Boot settings block (mtd10 "0:APPSBLENV"),
#                                           read-back -> "readback=<md5>"
# Same guarded steps as every rehearsal of this project. Never touches the running Suncomm slot (mtd17),
# the boot chain (mtd0-9, 11-12), ART (mtd13) or ledeinfo (mtd14).
# SYS/DEV/PROC can point elsewhere for the PC test (installer/test_remote.sh).
SYS=${SYS:-/sys}; DEV=${DEV:-/dev}; PROC=${PROC:-/proc}
fail() { echo "FAIL=$*"; exit 1; }
rd() { cat "$SYS/class/$1" 2>/dev/null; }
md5() { md5sum < "$1" | cut -d' ' -f1; }

guard_common() {
	[ "$(uname -r)" = 4.4.60 ] || fail "not running Suncomm (kernel $(uname -r))"
	[ "$(rd ubi/ubi0/mtd_num)" = 17 ] || fail "Suncomm is not running from slot B (mtd17)"
}
guard_slot() {
	[ "$(rd mtd/mtd16/name)" = rootfs_1 ] || fail "mtd16 is not rootfs_1"
	[ "$(rd mtd/mtd16/offset)" = 524288 ] || fail "spare slot offset is not 0x80000"
	[ "$(rd mtd/mtd16/size)" = 65011712 ] || fail "spare slot size is not 65011712"
	[ "$(rd mtd/mtd16/bad_blocks)" = 0 ] || fail "spare slot has bad blocks"
	[ -e "$SYS/class/ubi/ubi1" ] && fail "spare slot is attached (ubi1): restart the router and try again"
	return 0
}
guard_env() {
	[ "$(rd mtd/mtd10/name)" = 0:APPSBLENV ] || fail "mtd10 is not 0:APPSBLENV"
	[ "$(rd mtd/mtd10/size)" = 65536 ] || fail "0:APPSBLENV size is not 65536"
}

case "$1" in
check)
	echo "kernel=$(uname -r)"
	echo "revision=$(. /etc/openwrt_release 2>/dev/null; echo "$DISTRIB_REVISION")"
	echo "board=$(cat "$PROC/device-tree/model" 2>/dev/null)"
	echo "running_mtd=$(rd ubi/ubi0/mtd_num)"
	for n in 10 11 13 14 16; do echo "mtd${n}_name=$(rd mtd/mtd$n/name)"; done
	echo "mtd16_offset=$(rd mtd/mtd16/offset)"
	echo "mtd16_size=$(rd mtd/mtd16/size)"
	echo "mtd16_bad=$(rd mtd/mtd16/bad_blocks)"
	echo "ubi1=$([ -e "$SYS/class/ubi/ubi1" ] && echo yes || echo no)"
	for n in 10 11 13 14; do echo "mtd${n}_md5=$(md5 "$DEV/mtd${n}ro")"; done
	echo "mtd10_owrt=$(tr '\000' '\n' < "$DEV/mtd10ro" | grep '^fb_owrt=' | md5sum | cut -d' ' -f1)"
	echo "tmp_free_kb=$(df -k /tmp | awk 'NR==2{print $4}')"
	echo "tools=$(for t in ubiformat ubiattach ubidetach mtd md5sum sha256sum; do command -v $t >/dev/null || printf '%s ' "missing:$t"; done)ok"
	;;
install)
	f=$2; m=$3; ks=$4; kh=$5
	guard_common; guard_slot
	[ -f "$f" ] && [ "$(md5 "$f")" = "$m" ] || fail "uploaded image is damaged (md5)"
	ubiformat "$DEV/mtd16" -y -f "$f" > /tmp/ubiformat.log 2>&1 || fail "ubiformat rc $? (see /tmp/ubiformat.log)"
	echo "ubiformat=ok"
	ubiattach -m 16 -d 1 > /dev/null 2>&1 || fail "cannot read back the spare slot"
	echo "volumes=$(cat "$SYS"/class/ubi/ubi1_*/name 2>/dev/null | tr '\n' ' ')"
	echo "kernel=$(head -c "$ks" "$DEV/ubi1_0" | sha256sum | cut -d' ' -f1)"
	if [ -n "$6" ]; then
		# keep settings: the same as OpenWrt's own sysupgrade (nand_restore_config): put the settings archive as
		# sysupgrade.tgz into the new, empty rootfs_data; OpenWrt unpacks it at its first start (preinit "config restore").
		# compr=lzo: the new filesystem gets LZO (OpenWrt has it), not a Suncomm-only compressor.
		s=$6; sm=$7; v=
		for d in "$SYS"/class/ubi/ubi1_*; do [ "$(cat "$d/name")" = rootfs_data ] && v=${d##*/}; done
		[ -n "$v" ] || { ubidetach -d 1 > /dev/null 2>&1; fail "no rootfs_data volume in the new image"; }
		[ -f "$s" ] && [ "$(md5 "$s")" = "$sm" ] || { ubidetach -d 1 > /dev/null 2>&1; fail "uploaded settings archive is damaged"; }
		mkdir -p /tmp/new_root
		if mount -t ubifs -o compr=lzo "$DEV/$v" /tmp/new_root > /tmp/settings.log 2>&1; then
			cp "$s" /tmp/new_root/sysupgrade.tgz && sync && r=$(md5 /tmp/new_root/sysupgrade.tgz)
			umount /tmp/new_root >> /tmp/settings.log 2>&1 || r=umount-failed
		else r=mount-failed; fi
		rmdir /tmp/new_root 2> /dev/null; rm -f "$s"
		echo "settings=$r"
	fi
	ubidetach -d 1 > /dev/null 2>&1
	rm -f "$f"
	;;
setenv)
	f=$2; m=$3
	guard_common; guard_env
	[ -f "$f" ] && [ "$(md5 "$f")" = "$m" ] && [ "$(wc -c < "$f")" = 65536 ] || fail "settings block is damaged"
	mtd write "$f" "$DEV/mtd10" > /dev/null 2>&1 || fail "mtd write rc $?"
	sync
	echo "readback=$(md5 "$DEV/mtd10ro")"
	rm -f "$f"
	;;
*) echo "usage: $0 check | install <ubi> <md5> <ksize> <ksha256> | setenv <block> <md5>"; exit 2 ;;
esac

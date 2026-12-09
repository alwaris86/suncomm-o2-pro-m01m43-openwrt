#!/bin/sh
# Install rehearsal v2 (2026-12-01) - runs on OpenWrt INSTALLED in slot A, booted by the U-Boot env (env_install_v2:
# BOOTCONFIG stays on stock and is never written; the env powers the modem and loads slot A; fallback = bootipq).
# Boot 1 (no state): wait for the system to settle, run suncomm-selftest, prove the overlay works, then CONFIRM the
#   boot to the A/B fallback (fw_setenv fb_count 0), enter "fail mode" and reboot.
# Boots 2-4 (fail mode): do NOT confirm, reboot early -> U-Boot counts 1, 2, 3 -> at 3 U-Boot falls back to
#   stock by itself (env_install_v2: fb_fell=yes + bootipq). Expected: OpenWrt is never seen again after fail boot 3.
# Safety: if OpenWrt is still booted after fail boot 4 (= U-Boot fallback did not happen), set fb_fell=yes from
#   Linux (fw_setenv) and reboot -> stock. No BOOTCONFIG write anywhere.
# Every boot appends to /etc/irehearse/log.txt (overlay = also proves it survives reboots) and copies a tar.gz with
# a "N4LOG v1" header into the UBI volume "testlog" of slot A -> read on stock with notes/tools/n4_read_testlog.sh.
D=/etc/irehearse; LOG=$D/log.txt; ST=$D/state
mkdir -p $D
say() { echo "$(cut -d' ' -f1 /proc/uptime) $*" >> $LOG; logger -t irehearse "$*"; sync; }

envconf() {   # fw_env.config for 0:APPSBLENV (found by name). T15 fix (run 11): OpenWrt erases this NOR in 64 KiB blocks
	m=$(grep '"0:APPSBLENV"' /proc/mtd | cut -d: -f1)
	[ -n "$m" ] || return 1
	echo "/dev/$m 0x0 0x10000 0x10000" > /etc/fw_env.config
}
pack() {      # store everything into the testlog UBI volume of slot A (ubi0 = the installed slot)
	V=""; for v in /sys/class/ubi/ubi0/ubi0_*; do [ "$(cat $v/name 2>/dev/null)" = testlog ] && V=${v##*/}; done
	[ -n "$V" ] || { say "no testlog volume"; return 1; }
	mkdir -p /tmp/ir/n4; cp -a $D/. /tmp/ir/n4/ 2>/dev/null; rm -f /tmp/ir/n4/bootconfig_orig.bin
	dmesg > /tmp/ir/n4/dmesg_boot$1.txt 2>&1; logread > /tmp/ir/n4/logread_boot$1.txt 2>&1
	tar -czf /tmp/ir.tgz -C /tmp/ir n4
	LEN=$(wc -c < /tmp/ir.tgz); SHA=$(sha256sum /tmp/ir.tgz | cut -d' ' -f1)
	printf '%-127s\n' "N4LOG v1 len=$LEN sha256=$SHA" > /tmp/ir.bin; cat /tmp/ir.tgz >> /tmp/ir.bin
	ubiupdatevol /dev/$V /tmp/ir.bin && sync
	say "testlog written ($LEN B, boot $1)"
}
linux_return() {   # last-resort return to stock (v2): mark the fallback in the env, U-Boot then runs bootipq
	fw_setenv fb_fell yes; say "Linux safety: fw_setenv fb_fell yes -> read back $(fw_printenv -n fb_fell 2>&1)"
}

N=$(cat $ST 2>/dev/null)
envconf || say "fw_env.config: 0:APPSBLENV not found"
say "=== boot (state '${N:-none}'), kernel $(uname -r), cmdline: $(cat /proc/cmdline)"
say "env: fb_count=$(fw_printenv -n fb_count 2>&1) fb_fell=$(fw_printenv -n fb_fell 2>&1) | root: $(grep ' / ' /proc/mounts | head -1) | overlay: $(grep ' /overlay ' /proc/mounts | awk '{print $1, $3}')"
case "$N" in
"")
	sleep 90
	i=0; while [ $i -lt 90 ]; do mmcli -L 2>/dev/null | grep -q /Modem/ && break; sleep 5; i=$((i + 5)); done
	say "T16 check: PCIe devices $(cat /sys/bus/pci/devices/*/vendor /sys/bus/pci/devices/*/device 2>/dev/null | tr '\n' ' ') | ModemManager: $(mmcli -L 2>/dev/null | grep -c /Modem/) modem(s) after +$i s | modes: $(mmcli -m any 2>/dev/null | grep -o 'current: allowed: [^;]*' | head -1)"
	/usr/sbin/suncomm-selftest > $D/selftest_boot1.txt 2>&1
	say "selftest: $(tail -1 $D/selftest_boot1.txt)"
	echo "overlay-proof $(date)" > $D/overlay_proof.txt
	fw_setenv fb_count 0; say "CONFIRMED: fw_setenv fb_count 0 -> read back fb_count=$(fw_printenv -n fb_count 2>&1)"
	echo fail1 > $ST; pack 1; say "entering fail mode -> reboot"; sleep 3; reboot ;;
fail1|fail2|fail3)
	k=${N#fail}
	say "FAIL boot $k: not confirming (U-Boot counter should be $k now); overlay proof still there: $(cat $D/overlay_proof.txt 2>/dev/null)"
	echo "fail$((k + 1))" > $ST; pack $((k + 1)); sleep 2; reboot ;;
*)
	say "U-Boot fallback did NOT happen after 3 unconfirmed boots -> Linux return to stock"
	linux_return; echo done > $ST; pack 9; sleep 2; reboot ;;
esac

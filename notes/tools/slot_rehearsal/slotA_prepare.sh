#!/bin/sh
# C10 rehearsal helper - runs on the STOCK 3.4.2 (slot B active). Spare slot A (stock mtd16 "rootfs_1") only.
#   sh slotA_prepare.sh insert   -> mount slot A's rootfs_data (1.5.2 overlay) and add the one-shot return script
#   sh slotA_prepare.sh proof    -> mount it READ-ONLY and print the proof written by 1.5.2
# Files expected in /tmp: S11rehearse, bootconfig_orig.bin (md5 1b2796653a50e12330a4abfaa0e511bd).
# Facts (2026-12-01): 1.5.2 overlay .fs_state = 1; its libfstools wipes the overlay only when
# /tmp/overlay/sysupgrade.tgz exists (disassembly of mount_overlay) -> added files survive the 1.5.2 boot.
set -u
MODE=${1:-}
MT=/tmp/slotA_data
ORIG_MD5=1b2796653a50e12330a4abfaa0e511bd
die() { echo "STOP: $*"; cleanup; exit 1; }
cleanup() { grep -q " $MT " /proc/mounts && umount $MT; [ -e /sys/class/ubi/ubi1 ] && ubidetach -d 1 >/dev/null 2>&1; rmdir $MT 2>/dev/null; true; }
ok() { echo "  ok: $*"; }

echo "== guards"
[ "$(uname -r)" = 4.4.60 ] || die "not the stock kernel"; ok "stock kernel 4.4.60"
[ "$(cat /proc/boot_info/rootfs/primaryboot)" = 1 ] || die "primaryboot is not 1 (must run on 3.4.2 from slot B)"; ok "primaryboot=1"
M=mtd16
[ "$(cat /sys/class/mtd/$M/name)" = rootfs_1 ] && [ "$(cat /sys/class/mtd/$M/offset)" = 524288 ] || die "mtd16 is not rootfs_1 @0x80000"; ok "mtd16 = rootfs_1 @0x80000"
[ "$(cat /sys/class/ubi/ubi0/mtd_num)" = 17 ] || die "ubi0 is not on mtd17"; ok "ubi0 on mtd17 (active slot untouched)"
[ ! -e /sys/class/ubi/ubi1 ] || die "ubi1 already exists"; ok "no ubi1"
case "$MODE" in insert|proof) ;; *) die "usage: $0 insert|proof";; esac

ubiattach -m 16 -d 1 >/dev/null 2>&1 || die "ubiattach failed"
V=""; for v in /sys/class/ubi/ubi1/ubi1_*; do [ "$(cat $v/name 2>/dev/null)" = rootfs_data ] && V=$(basename $v); done
[ -n "$V" ] || die "no rootfs_data volume in slot A (is 1.5.2 there? run N5 first)"
mkdir -p $MT
if [ "$MODE" = proof ]; then
	mount -t ubifs -o ro ubi1:rootfs_data $MT || die "read-only mount failed"
	echo "== proof (written by 1.5.2)"; cat $MT/upper/etc/rehearsal/proof.txt 2>/dev/null || echo "(no proof file)"
	echo "== one-shot link still present? $( [ -L $MT/upper/etc/rc.d/S11rehearse ] && echo YES || echo no)"
	cleanup; exit 0
fi

[ "$(md5sum < /tmp/bootconfig_orig.bin | cut -d' ' -f1)" = $ORIG_MD5 ] || die "/tmp/bootconfig_orig.bin md5 wrong"; ok "original BOOTCONFIG file md5"
head -1 /tmp/S11rehearse | grep -q 'rc.common' || die "/tmp/S11rehearse missing"; ok "S11rehearse present"
mount -t ubifs ubi1:rootfs_data $MT || die "mount failed"
[ -d $MT/upper/etc ] || die "slot A overlay has no upper/etc"
[ ! -e $MT/sysupgrade.tgz ] || die "sysupgrade.tgz present (1.5.2 would wipe the overlay)"; ok "no sysupgrade.tgz (overlay survives the 1.5.2 boot)"
echo "  .fs_state -> $(readlink $MT/.fs_state)"
mkdir -p $MT/upper/etc/init.d $MT/upper/etc/rehearsal $MT/upper/etc/rc.d
cp /tmp/S11rehearse $MT/upper/etc/init.d/rehearse && chmod 755 $MT/upper/etc/init.d/rehearse
cp /tmp/bootconfig_orig.bin $MT/upper/etc/rehearsal/bootconfig_orig.bin
rm -f $MT/upper/etc/rehearsal/proof.txt
ln -sf ../init.d/rehearse $MT/upper/etc/rc.d/S11rehearse
sync
[ "$(md5sum < $MT/upper/etc/rehearsal/bootconfig_orig.bin | cut -d' ' -f1)" = $ORIG_MD5 ] || die "copied file md5 wrong"
cmp -s /tmp/S11rehearse $MT/upper/etc/init.d/rehearse || die "copied script differs"
[ "$(readlink $MT/upper/etc/rc.d/S11rehearse)" = ../init.d/rehearse ] || die "start link wrong"
ok "script + original file + start link written and verified"
umount $MT && mount -t ubifs -o ro ubi1:rootfs_data $MT && cmp -s /tmp/S11rehearse $MT/upper/etc/init.d/rehearse && ok "re-mounted read-only: files still there"
cleanup
[ ! -e /sys/class/ubi/ubi1 ] && ok "ubi1 detached"
echo "INSERT PASS"

#!/bin/sh
# n5_restore_spare_slot.sh  -  N5: put the old stock 1.5.2 back into the spare NAND slot
#
# WHAT IT DOES (plain English)
#   The spare slot (stock name mtd16 "rootfs_1", physical offset 0x80000) has held the
#   OpenWrt RAM-test image since N3 (2026-11-30). This script writes the factory backup
#   of that slot (mtd16_rootfs_1.bin, old stock 1.5.2-20230216) back, then checks it.
#   The active slot (mtd17, stock 3.4.2) and the NOR boot chain are NOT touched.
#
# WHEN / WHO
#   Run ONLY on STOCK firmware (OpenWrt Chaos Calmer 15.05.1, kernel 4.4.60), booted from
#   slot B (primaryboot = 1), and ONLY after the owner says yes to N5 in that session.
#   Under OpenWrt the name "rootfs_1" can mean the OTHER slot - the guards refuse that.
#
# HOW TO RUN (later, not now)
#   1. PC:     MSYS_NO_PATHCONV=1 python notes/tools/router_put.py \
#                recon/suncomm_recon_20261128_221106/mtd_backup/mtd16_rootfs_1.bin /tmp/mtd16_rootfs_1.bin
#              python notes/tools/router_put.py notes/tools/n5_restore_spare_slot.sh /tmp/n5.sh
#   2. Guards only (no write):   python suncomm_run.py "sh /tmp/n5.sh --dry-run"
#   3. Real run (the owner's yes):    python suncomm_run.py --allow-write --timeout 600 --stream "sh /tmp/n5.sh"
#   4. Afterwards: rm /tmp/mtd16_rootfs_1.bin (frees 62 MB of RAM).
#
# RAM LIMIT
#   /tmp is RAM. The router has about 200 MB available; the 62 MB file takes it to about
#   140 MB. That is acceptable ONCE (guard: at least 120 MB must stay available after the
#   upload). Do not run the heavy Alpine tools / QCSuper / memwatch at the same time, and
#   delete the file afterwards.
#
# WHY THE CHECK IS PER-VOLUME, NOT WHOLE-PARTITION MD5
#   ubiformat -f does not copy the file byte-for-byte. It keeps the erase counters (EC)
#   that are already on the flash (wear-levelling history, now 0..154) and writes its own
#   EC header into each block, and it skips trailing 0xFF data. Unless the -Q option is
#   available, it also picks a new random UBI image sequence number (N3 showed this).
#   So an md5 of /dev/mtd16 will NOT equal the backup md5 (1acba9a7...) - that is expected.
#   The real check is: attach the slot as ubi1 and compare the sha256 of every volume
#   (kernel, wifi_fw, bt_fw, ubi_rootfs, rootfs_data) with the values computed on the PC
#   from the same backup (recon/n5_prep/volume_sha256.txt). Same volume data = same firmware.
#   (A raw "mtd write" of the dump was rejected: on SPI-NAND with on-die ECC, writing
#   all-0xFF pages can leave pages that UBI later sees as "not erased"; docs/AUDIT.md risk 1.)
#
# Exit code 0 + "PASS" = slot restored and verified. Anything else = "FAIL" + reason.
# Syntax check on the PC: sh -n notes/tools/n5_restore_spare_slot.sh

IMG=/tmp/mtd16_rootfs_1.bin
MTDN=16
EXP_NAME=rootfs_1
EXP_OFFSET=524288
EXP_SIZE=65011712
EXP_MD5=1acba9a7c3c0b7b265b7fc40f1ae15b7
EXP_SHA=77180b62f853b21e703a7ec4bd137787ea1fb29113a1f9008a8ccfd4c7ddec15
IMAGE_SEQ=1579639787
MIN_FREE_KB=122880   # 120 MB must stay available with the file in /tmp

# vol_id:name:bytes_to_read:sha256  (from recon/n5_prep/volume_sha256.txt)
VOLS="0:kernel:4048724:a1f9a3fd294a806f3af794afc8ea798cb3f1303b1ab435a0ec8d69a0224b69a4
1:wifi_fw:3682304:85e3fd7277e6b8eabbdede3bd07b2e1fcc29c90f9f121372e37cf5fff5b0c78f
2:bt_fw:20480:3dd604b262affc8f16b8cec0d97820e5f0552593d1aedde75136097ab5014f75
3:ubi_rootfs:17649664:47efa88277f6d013fafebc4108476c4b71d17ddaeb40d9ac255394c90131344d
4:rootfs_data:26664960:9f6279dab3b9ee2e26a6eafdc5d6ba4c04ceffc2af593fa69a6cc908c14ea95d"

DRY=0
[ "$1" = "--dry-run" ] && DRY=1

fail() { echo "FAIL: $*"; exit 1; }
ok()   { echo "  ok: $*"; }

# sha256 tool: stock PATH, else the RAM toolbox busybox
if command -v sha256sum >/dev/null 2>&1; then SHA256="sha256sum"
elif [ -x /tmp/tools/busybox ]; then SHA256="/tmp/tools/busybox sha256sum"
else SHA256=""; fi

echo "== N5 guards ($( [ $DRY = 1 ] && echo DRY-RUN || echo REAL RUN ))"

# G1 stock firmware, booted from slot B
grep -q '15.05.1' /etc/openwrt_version 2>/dev/null || fail "not stock Chaos Calmer 15.05.1"
case "$(uname -r)" in 4.4.60*) ok "stock kernel $(uname -r)";; *) fail "kernel $(uname -r) is not stock 4.4.60";; esac
PB=$(cat /proc/boot_info/rootfs/primaryboot 2>/dev/null)
[ "$PB" = "1" ] || fail "primaryboot='$PB' (expected 1 = running from slot B / mtd17)"
ok "primaryboot=1"

# G2 mtd16 identity: name, offset, size, no bad blocks
NAME=$(sed -n "s/^mtd$MTDN: [0-9a-f]* [0-9a-f]* \"\(.*\)\"$/\1/p" /proc/mtd)
[ "$NAME" = "$EXP_NAME" ] || fail "mtd$MTDN name='$NAME' (expected $EXP_NAME)"
OFF=$(cat /sys/class/mtd/mtd$MTDN/offset 2>/dev/null)
[ "$OFF" = "$EXP_OFFSET" ] || fail "mtd$MTDN offset='$OFF' (expected $EXP_OFFSET = 0x80000)"
SZ=$(cat /sys/class/mtd/mtd$MTDN/size 2>/dev/null)
[ "$SZ" = "$EXP_SIZE" ] || fail "mtd$MTDN size='$SZ' (expected $EXP_SIZE)"
BAD=$(cat /sys/class/mtd/mtd$MTDN/bad_blocks 2>/dev/null)
[ "$BAD" = "0" ] || fail "mtd$MTDN bad_blocks='$BAD' (expected 0; full 496-PEB image would not fit)"
ok "mtd$MTDN = $NAME, offset $OFF, size $SZ, bad 0"

# G3 UBI state: ubi0 is the running system on mtd17, nothing else attached
[ "$(cat /sys/class/ubi/ubi0/mtd_num 2>/dev/null)" = "17" ] || fail "ubi0 is not on mtd17"
[ -e /sys/class/ubi/ubi1 ] && fail "ubi1 already attached - detach it first"
for d in /sys/class/ubi/ubi*; do
  [ -f "$d/mtd_num" ] && [ "$(cat $d/mtd_num)" = "$MTDN" ] && fail "mtd$MTDN is attached as $(basename $d)"
done
grep -q "mtd$MTDN\|mtdblock$MTDN" /proc/mounts && fail "mtd$MTDN is mounted"
ok "ubi0 on mtd17, no ubi1, mtd$MTDN not in use"

# G4 tools
for t in ubiformat ubiattach ubidetach md5sum head; do
  command -v $t >/dev/null 2>&1 || fail "tool missing: $t"
done
[ -n "$SHA256" ] || fail "no sha256sum (load the RAM toolbox: /tmp/tools/busybox)"
ok "tools present (sha256 = $SHA256)"

# G5 uploaded file
[ -f "$IMG" ] || fail "$IMG not found (upload it with router_put.py)"
FSZ=$(wc -c < "$IMG")
[ "$FSZ" -eq "$EXP_SIZE" ] || fail "$IMG size $FSZ (expected $EXP_SIZE)"
M=$(md5sum "$IMG" | cut -d' ' -f1)
[ "$M" = "$EXP_MD5" ] || fail "$IMG md5 $M (expected $EXP_MD5)"
S=$($SHA256 "$IMG" | cut -d' ' -f1)
[ "$S" = "$EXP_SHA" ] || fail "$IMG sha256 $S (expected $EXP_SHA)"
ok "$IMG size/md5/sha256 match the backup"

# G6 RAM
AV=$(sed -n 's/^MemAvailable: *\([0-9]*\) kB/\1/p' /proc/meminfo)
[ -n "$AV" ] && [ "$AV" -ge "$MIN_FREE_KB" ] || fail "MemAvailable ${AV} kB < $MIN_FREE_KB kB"
ok "MemAvailable $AV kB"

# keep the original image sequence number if this ubiformat knows -Q (harmless if not)
QOPT=""
# 2026-12-01: stock ubiformat 1.5.1 LISTS -Q/--image-seq in -h but rejects both ("unrecognized option") ->
# test the parser against a device that does not exist (nothing can be written) instead of trusting -h.
ubiformat /dev/mtd_n5_none -y -Q 1 2>&1 | grep -q 'unrecognized option' || QOPT="-Q $IMAGE_SEQ"
ok "ubiformat options: -y -f $IMG $QOPT"

if [ $DRY = 1 ]; then
  echo "DRY-RUN PASS: all guards OK, nothing written."
  exit 0
fi

echo "== Writing spare slot mtd$MTDN with ubiformat (about 1-2 minutes, do not power off)"
ubiformat /dev/mtd$MTDN -y -f "$IMG" $QOPT
RC=$?
[ $RC -eq 0 ] || fail "ubiformat rc=$RC (slot A may be incomplete; stock in slot B is untouched; retry N5)"

echo "== Verify: attach as ubi1, compare per-volume sha256"
ubiattach -m $MTDN -d 1 || fail "ubiattach failed"
sleep 1
RESULT=PASS
echo "$VOLS" | while IFS=: read id name bytes sha; do
  dev=/dev/ubi1_$id
  vname=$(cat /sys/class/ubi/ubi1_$id/name 2>/dev/null)
  got=$(head -c "$bytes" "$dev" | $SHA256 | cut -d' ' -f1)
  if [ "$vname" = "$name" ] && [ "$got" = "$sha" ]; then
    echo "  ok: ubi1_$id $name sha256 match"
  else
    echo "  BAD: ubi1_$id name='$vname' (want $name) sha=$got (want $sha)"
    echo BAD > /tmp/n5_bad
  fi
done
[ -f /tmp/n5_bad ] && { RESULT=FAIL; rm -f /tmp/n5_bad; }
NV=$(ls -d /sys/class/ubi/ubi1_* 2>/dev/null | wc -l)
[ "$NV" = "5" ] || { echo "  BAD: ubi1 has $NV volumes (want 5)"; RESULT=FAIL; }
cat /sys/class/ubi/ubi1/image_seq 2>/dev/null | sed 's/^/  image_seq now: /'

# detach (stock ubidetach printed "error 22" at N3 but did detach - check sysfs, not rc)
ubidetach -d 1 2>/dev/null || ubidetach -m $MTDN 2>/dev/null
sleep 1
[ -e /sys/class/ubi/ubi1 ] && { echo "  BAD: ubi1 still attached"; RESULT=FAIL; } || echo "  ok: ubi1 detached"

if [ "$RESULT" = PASS ]; then
  echo "PASS: spare slot mtd$MTDN restored = backup (5/5 volumes). You may now rm $IMG."
  exit 0
fi
echo "FAIL: verification failed - do NOT switch primaryboot to 0; keep running from slot B."
exit 1

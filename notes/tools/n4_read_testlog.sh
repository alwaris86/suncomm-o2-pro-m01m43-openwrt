#!/bin/sh
# n4_read_testlog.sh - after N4-auto: read the RAM test's results from the spare slot, ON STOCK FIRMWARE.
#
# WHAT IT DOES (plain English)
#   The OpenWrt RAM test ("ramtest2") saved its results into the UBI volume "testlog" in the spare NAND slot
#   (stock mtd16 "rootfs_1", physical offset 0x80000). This script attaches that slot as ubi1, reads the
#   volume's 128-byte header ("N4LOG v1 len=<n> sha256=<hex>"), copies the payload (a .tar.gz) to
#   /tmp/n4_testlog.tar.gz, checks its sha256 and detaches again. It does not write any volume.
#   (ubiattach itself may update UBI bookkeeping in mtd16 only, as at N3.)
#
# WHEN / WHO: on STOCK (15.05.1, kernel 4.4.60, primaryboot 1) after N4-auto, with the owner's yes (it attaches mtd16).
# HOW (later, not now):
#   python notes/tools/router_put.py notes/tools/n4_read_testlog.sh /tmp/n4r.sh
#   python suncomm_run.py --allow-write "sh /tmp/n4r.sh"
#   python suncomm_run.py --out recon/ramtest2/n4_testlog.tar.gz "cat /tmp/n4_testlog.tar.gz"
#   then on the PC: sha256sum must equal the header value; tar -xzf -> n4/ (p7_*.txt, wifi_extra.txt, ...)
#   afterwards: python suncomm_run.py "rm /tmp/n4_testlog.tar.gz /tmp/n4r.sh"
# Syntax check on the PC: sh -n notes/tools/n4_read_testlog.sh

MTDN=16
EXP_NAME=rootfs_1
EXP_OFFSET=524288
EXP_SIZE=65011712
HDR=128
OUT=/tmp/n4_testlog.tar.gz

fail() { echo "FAIL: $*"; exit 1; }
ok()   { echo "  ok: $*"; }
if command -v sha256sum >/dev/null 2>&1; then SHA256="sha256sum"
elif [ -x /tmp/tools/busybox ]; then SHA256="/tmp/tools/busybox sha256sum"
else fail "no sha256sum (load the RAM toolbox: /tmp/tools/busybox)"; fi

echo "== guards"
grep -q '15.05.1' /etc/openwrt_version 2>/dev/null || fail "not stock Chaos Calmer 15.05.1"
case "$(uname -r)" in 4.4.60*) ok "stock kernel";; *) fail "kernel $(uname -r) is not stock 4.4.60";; esac
NAME=$(sed -n "s/^mtd$MTDN: [0-9a-f]* [0-9a-f]* \"\(.*\)\"$/\1/p" /proc/mtd)
[ "$NAME" = "$EXP_NAME" ] || fail "mtd$MTDN name='$NAME' (expected $EXP_NAME)"
[ "$(cat /sys/class/mtd/mtd$MTDN/offset 2>/dev/null)" = "$EXP_OFFSET" ] || fail "mtd$MTDN offset is not $EXP_OFFSET"
[ "$(cat /sys/class/mtd/mtd$MTDN/size 2>/dev/null)" = "$EXP_SIZE" ] || fail "mtd$MTDN size is not $EXP_SIZE"
ok "mtd$MTDN = $NAME @ $EXP_OFFSET"
[ "$(cat /sys/class/ubi/ubi0/mtd_num 2>/dev/null)" = "17" ] || fail "ubi0 is not on mtd17"
[ -e /sys/class/ubi/ubi1 ] && fail "ubi1 already attached - detach it first"
ok "ubi0 on mtd17, no ubi1"
for t in ubiattach ubidetach head tail; do command -v $t >/dev/null 2>&1 || fail "tool missing: $t"; done
AV=$(sed -n 's/^MemAvailable: *\([0-9]*\) kB/\1/p' /proc/meminfo)
[ -n "$AV" ] && [ "$AV" -ge 40960 ] || fail "MemAvailable ${AV} kB < 40 MB"

echo "== attach mtd$MTDN as ubi1 (read)"
ubiattach -m $MTDN -d 1 || fail "ubiattach failed"
sleep 1
RESULT=FAIL
V=""
for v in /sys/class/ubi/ubi1/ubi1_*; do
	[ -f "$v/name" ] && [ "$(cat $v/name)" = testlog ] && V=${v##*/ubi1_}
done
if [ -z "$V" ]; then
	echo "  BAD: no volume named testlog"
else
	ok "testlog = ubi1_$V ($(cat /sys/class/ubi/ubi1/ubi1_$V/data_bytes) B)"
	H=$(head -c $HDR /dev/ubi1_$V | tr -d '\000' | head -n 1)
	echo "  header: $H"
	case "$H" in
	"N4LOG v1 len="*)
		LEN=$(echo "$H" | sed -n 's/^N4LOG v1 len=\([0-9]*\) sha256=\([0-9a-f]*\).*/\1/p')
		EXP=$(echo "$H" | sed -n 's/^N4LOG v1 len=\([0-9]*\) sha256=\([0-9a-f]*\).*/\2/p')
		if [ -n "$LEN" ] && [ ${#EXP} -eq 64 ]; then
			head -c $((HDR + LEN)) /dev/ubi1_$V | tail -c "$LEN" > $OUT
			GOT=$($SHA256 $OUT | cut -d' ' -f1)
			if [ "$GOT" = "$EXP" ]; then echo "  ok: payload $LEN B sha256 $GOT = header"; RESULT=PASS
			else echo "  BAD: payload sha256 $GOT != header $EXP"; fi
		else
			echo "  BAD: header not parseable"
		fi ;;
	*) echo "  NO RESULTS: header missing (volume still empty -> the test did not reach the write step)" ;;
	esac
fi
ubidetach -d 1 2>/dev/null || ubidetach -m $MTDN 2>/dev/null
sleep 1
[ -e /sys/class/ubi/ubi1 ] && { echo "  BAD: ubi1 still attached"; RESULT=FAIL; } || ok "ubi1 detached"
[ "$RESULT" = PASS ] && { echo "PASS: results in $OUT"; exit 0; }
echo "FAIL"; exit 1

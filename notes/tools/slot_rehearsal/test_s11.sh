#!/bin/sh
# PC logic test of S11rehearse (busybox ash in Alpine). Fake /proc/mtd, /sys/class/mtd, /dev/mtdN (plain files),
# /proc/boot_info; mock `mtd write` = cp (or failing); REBOOT=echo. Cases:
#   1 normal: both copies primaryboot 0 -> both = original, one-shot link removed, reboot
#   2 mtd write fails -> 2 attempts, RESULT FAILED, still reboots (dead-man path)
#   3 embedded original file corrupt -> STOP, nothing written, no reboot (10-min guard + dead-man cover it)
#   4 copy0 already original, copy1 = 0 -> only copy1 written
# Usage (Docker): docker run --rm -v <slot_rehearsal>:/t:ro -v <bootconfig>:/bc:ro alpine sh /t/test_s11.sh
set -u
P0=/bc/bootconfig_primaryboot0.bin; P1=/bc/bootconfig_primaryboot1_original.bin
M1=$(md5sum < $P1 | cut -d' ' -f1)
pass=0; fail=0
ck() { if [ "$2" = 0 ]; then pass=$((pass + 1)); echo "PASS $1"; else fail=$((fail + 1)); echo "FAIL $1"; fi; }
setup() {   # setup <copy0 file> <copy1 file> <mtd mode ok|fail> <orig file>
	R=/tmp/f; rm -rf $R; mkdir -p $R/proc/boot_info/rootfs $R/sys/class/mtd/mtd2 $R/sys/class/mtd/mtd3 $R/dev $R/etc/rehearsal $R/etc/rc.d $R/sys/class/ubi/ubi0 /tmp/bin
	printf 'dev:    size   erasesize  name\nmtd2: 00010000 00001000 "0:BOOTCONFIG"\nmtd3: 00010000 00001000 "0:BOOTCONFIG1"\nmtd16: 03e00000 00020000 "rootfs"\n' > $R/proc/mtd
	echo 65536 > $R/sys/class/mtd/mtd2/size; echo 65536 > $R/sys/class/mtd/mtd3/size; echo 16 > $R/sys/class/ubi/ubi0/mtd_num
	cp $1 $R/dev/mtd2; cp $2 $R/dev/mtd3; ln -s mtd2 $R/dev/mtd2ro; ln -s mtd3 $R/dev/mtd3ro
	echo 0 > $R/proc/boot_info/rootfs/primaryboot
	cp $4 $R/etc/rehearsal/bootconfig_orig.bin
	echo '15.05.1' > $R/etc/openwrt_version
	ln -s ../init.d/rehearse $R/etc/rc.d/S11rehearse
	if [ "$3" = ok ]; then printf '#!/bin/sh\n[ "$1" = write ] && cp "$2" "$3"\n' > /tmp/bin/mtd
	else printf '#!/bin/sh\necho "mtd: simulated failure" >&2; exit 1\n' > /tmp/bin/mtd; fi
	chmod 755 /tmp/bin/mtd
}
run() { ( export R NOGUARD=1 REBOOT='echo REBOOTED'; PATH=/tmp/bin:$PATH; . /t/S11rehearse; start ) > /tmp/out.txt 2>&1; }
m() { md5sum < $1 | cut -d' ' -f1; }

setup $P0 $P0 ok $P1; run
ck "1 both copies = original"           $([ "$(m $R/dev/mtd2)" = $M1 ] && [ "$(m $R/dev/mtd3)" = $M1 ]; echo $?)
ck "1 one-shot link removed"            $([ ! -e $R/etc/rc.d/S11rehearse ] && [ ! -L $R/etc/rc.d/S11rehearse ]; echo $?)
ck "1 rebooted"                         $(grep -q REBOOTED /tmp/out.txt; echo $?)
ck "1 proof: RESULT ok + primaryboot 0" $(grep -q 'RESULT: both copies = original' $R/etc/rehearsal/proof.txt && grep -q 'primaryboot (SMEM) = 0' $R/etc/rehearsal/proof.txt; echo $?)
ck "1 SMEM set back to 1"               $([ "$(cat $R/proc/boot_info/rootfs/primaryboot)" = 1 ]; echo $?)

setup $P0 $P0 fail $P1; run
ck "2 copies untouched (still 0)"       $([ "$(m $R/dev/mtd2)" = "$(m $P0)" ] && [ "$(m $R/dev/mtd3)" = "$(m $P0)" ]; echo $?)
ck "2 two attempts + RESULT FAILED"     $([ "$(grep -c 'failed$' $R/etc/rehearsal/proof.txt)" = 2 ] && grep -q 'RESULT: write-back FAILED' $R/etc/rehearsal/proof.txt; echo $?)
ck "2 still reboots (dead-man path)"    $(grep -q REBOOTED /tmp/out.txt; echo $?)

head -c 65536 /dev/urandom > /tmp/bad.bin
setup $P0 $P0 ok /tmp/bad.bin; run
ck "3 STOP on corrupt original file"    $(grep -q 'STOP: original file md5 wrong' $R/etc/rehearsal/proof.txt; echo $?)
ck "3 nothing written"                  $([ "$(m $R/dev/mtd2)" = "$(m $P0)" ] && [ "$(m $R/dev/mtd3)" = "$(m $P0)" ]; echo $?)
ck "3 no immediate reboot"              $(! grep -q REBOOTED /tmp/out.txt; echo $?)

setup $P1 $P0 ok $P1; run
ck "4 copy0 reported already original"  $(grep -q '0:BOOTCONFIG already original' $R/etc/rehearsal/proof.txt; echo $?)
ck "4 copy1 written, both original"     $(grep -q '0:BOOTCONFIG1 (mtd3) written' $R/etc/rehearsal/proof.txt && [ "$(m $R/dev/mtd3)" = $M1 ]; echo $?)

echo "$pass passed, $fail failed"

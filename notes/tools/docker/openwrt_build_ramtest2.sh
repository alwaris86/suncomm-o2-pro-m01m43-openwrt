#!/bin/bash
# N4-auto: self-running RAM-test image "ramtest2". Uses the prepared tree in volume openwrt-main
# (current .config = final-image test config; ubi-utils, tar/gzip/sha256sum (busybox) already selected - no .config change).
# Swaps in the ramtest2 DTS (all partitions read-only EXCEPT the spare slot @0x80000, 4G heartbeat) and the
# PRIVATE test files (/ramtest2/files: 99-ramtest test Wi-Fi, /etc/init.d/n4auto, /usr/sbin/n4auto.sh,
# /usr/share/n4/p7_ramtest_checks.sh), rebuilds, saves to /out/images_ramtest2, then restores the normal DTS
# and removes exactly the copied test files from the tree.
set -euo pipefail
LOG=/out/build_ramtest2.log
log() { echo "$(date '+%F %T') $*" | tee -a "$LOG"; }
cd /work/openwrt
Q=target/linux/qualcommax
if [ -d $Q/dts ]; then D=$Q/dts; else D=$Q/files/arch/arm64/boot/dts/qcom; fi
LIST=$(cd /ramtest2/files && find . -type f | sed 's|^\./||')
cleanup() {
	cp /port/dts/ipq5018-suncomm-o2.dts $D/ipq5018-suncomm-o2.dts
	touch $D/ipq5018-suncomm-o2.dts
	for f in $LIST; do rm -f "files/$f"; done
	rmdir -p files/usr/share/n4 files/usr/sbin 2>/dev/null || true
	rm -f target/linux/generic/pending-6.18/990-TEST-ONLY-*.patch
	log "tree restored (normal DTS, TEST-ONLY kernel patch removed, test files removed: $(echo $LIST | wc -w))"
}
trap cleanup EXIT
python3 /scripts/fix_caldata_case.py target/linux/qualcommax/ipq50xx/base-files/etc/hotplug.d/firmware/11-ath11k-caldata | tee -a "$LOG"
# kernel patches that must be in the tree (OpenWrt hashes the patch dir into the kernel prepare stamp,
# so a new patch triggers a kernel re-prepare + rebuild automatically)
for pt in /port/openwrt-port/patches-switch-ver/955-*.patch /port/openwrt-port/patches-wan/956-*.patch; do
	cmp -s "$pt" "target/linux/generic/pending-6.18/$(basename $pt)" || { cp "$pt" target/linux/generic/pending-6.18/; log "kernel patch added: $(basename $pt)"; }
done
# TEST IMAGE ONLY: regmap debugfs write (switch register experiments, WAN runs 19+); removed again in cleanup()
for pt in /port/openwrt-port/patches-test/990-TEST-ONLY-*.patch; do cp "$pt" target/linux/generic/pending-6.18/; log "TEST-ONLY kernel patch added: $(basename $pt)"; done
cp /port/dts/ipq5018-suncomm-o2.ramtest2.dts $D/ipq5018-suncomm-o2.dts
touch $D/ipq5018-suncomm-o2.dts
for f in $LIST; do
	[ -e "files/$f" ] && { log "REFUSE: files/$f already exists in the tree"; exit 1; }
	mkdir -p "files/$(dirname "$f")"; cp "/ramtest2/files/$f" "files/$f"
done
chmod 755 files/usr/sbin/n4auto.sh files/etc/init.d/* files/etc/uci-defaults/99-ramtest files/usr/share/n4/p7_ramtest_checks.sh
log "ramtest2 DTS in place: $(grep -c 'read-only;' $D/ipq5018-suncomm-o2.dts) read-only, $(grep -c 'deliberately WRITABLE' $D/ipq5018-suncomm-o2.dts) writable (spare), $(grep -c heartbeat $D/ipq5018-suncomm-o2.dts) heartbeat; test files: $(echo $LIST | tr '\n' ' ')"
grep -E '^CONFIG_PACKAGE_ubi-utils=y|^CONFIG_BUSYBOX_DEFAULT_(TAR|GZIP|SHA256SUM|TIMEOUT)=y' .config | tee -a "$LOG"
# run 9: virtual LAN client needs veth (ip-tiny already has netns/veth support)
grep -q "^CONFIG_PACKAGE_kmod-veth=y" .config || { echo "CONFIG_PACKAGE_kmod-veth=y" >> .config; make defconfig >>"$LOG" 2>&1; log "kmod-veth added to .config"; }
grep -E "^CONFIG_PACKAGE_kmod-veth=y" .config | tee -a "$LOG"
# run 10: WireGuard speed test (O15)
for pk in kmod-wireguard wireguard-tools; do grep -q "^CONFIG_PACKAGE_$pk=y" .config || { echo "CONFIG_PACKAGE_$pk=y" >> .config; ADD=1; }; done
[ -n "${ADD:-}" ] && { make defconfig >>"$LOG" 2>&1; log "wireguard added to .config"; }
grep -E "^CONFIG_PACKAGE_(kmod-wireguard|wireguard-tools)=y" .config | tee -a "$LOG"
# run 24b: headerless CPU port (patch 956) needs the no-op DSA tag driver (tag_none.ko)
grep -q "^CONFIG_PACKAGE_kmod-dsa-notag=y" .config || { echo "CONFIG_PACKAGE_kmod-dsa-notag=y" >> .config; make defconfig >>"$LOG" 2>&1; log "kmod-dsa-notag added to .config"; }
# run 26: speed tool comparison (test image only): curl (libcurl mbedTLS) + wget-ssl (OpenSSL)
for pk in curl wget-ssl; do grep -q "^CONFIG_PACKAGE_$pk=y" .config || { echo "CONFIG_PACKAGE_$pk=y" >> .config; ADD26=1; }; done
[ -n "${ADD26:-}" ] && { make defconfig >>"$LOG" 2>&1; log "curl + wget-ssl added to .config"; }
# run 16: packet capture for the WAN diagnosis (test image only)
grep -q "^CONFIG_PACKAGE_tcpdump-mini=y" .config || { echo "CONFIG_PACKAGE_tcpdump-mini=y" >> .config; make defconfig >>"$LOG" 2>&1; log "tcpdump-mini added to .config"; }
if make -j2 >>"$LOG" 2>&1; then log "RAMTEST2 BUILD OK"; else log "RAMTEST2 BUILD FAILED"; exit 1; fi
mkdir -p /out/images_ramtest2
cp -a bin/targets/qualcommax/ipq50xx/*suncomm*initramfs* /out/images_ramtest2/
cp -a bin/targets/qualcommax/ipq50xx/*suncomm*.manifest /out/images_ramtest2/
(cd /out/images_ramtest2 && sha256sum *initramfs* *.manifest > SHA256SUMS)
log "images: $(ls /out/images_ramtest2 | tr '\n' ' ')"

#!/bin/bash
# P4: SAFE RAM-test image for the network RAM boot (no UART). Uses the prepared tree in volume openwrt-main
# (current .config = final-image test config). Swaps in the ramtest DTS (all partitions read-only, 4G heartbeat)
# and the PRIVATE test files (/ramtest/files: test Wi-Fi), rebuilds, saves to /out/images_ramtest,
# then restores the normal DTS and removes the test files from the tree.
set -euo pipefail
LOG=/out/build_ramtest.log
log() { echo "$(date '+%F %T') $*" | tee -a "$LOG"; }
cd /work/openwrt
Q=target/linux/qualcommax
if [ -d $Q/dts ]; then D=$Q/dts; else D=$Q/files/arch/arm64/boot/dts/qcom; fi
cleanup() {
	cp /port/dts/ipq5018-suncomm-o2.dts $D/ipq5018-suncomm-o2.dts
	rm -f files/etc/uci-defaults/99-ramtest
	log "tree restored (normal DTS, test files removed)"
}
trap cleanup EXIT
cp /port/dts/ipq5018-suncomm-o2.ramtest.dts $D/ipq5018-suncomm-o2.dts
touch $D/ipq5018-suncomm-o2.dts
mkdir -p files/etc/uci-defaults && cp /ramtest/files/etc/uci-defaults/99-ramtest files/etc/uci-defaults/
log "ramtest DTS in place: $(grep -c 'read-only;' $D/ipq5018-suncomm-o2.dts) read-only, $(grep -c heartbeat $D/ipq5018-suncomm-o2.dts) heartbeat; test files copied"
if make -j2 >>"$LOG" 2>&1; then log "RAMTEST BUILD OK"; else log "RAMTEST BUILD FAILED"; exit 1; fi
mkdir -p /out/images_ramtest
cp -a bin/targets/qualcommax/ipq50xx/*suncomm*initramfs* /out/images_ramtest/
(cd /out/images_ramtest && sha256sum * > SHA256SUMS)
log "images: $(ls /out/images_ramtest | tr '\n' ' ')"

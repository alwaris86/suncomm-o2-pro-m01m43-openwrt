#!/bin/bash
# Second initramfs with the 1G SGMII fallback DTS (run only AFTER openwrt_build.sh finished OK, same volume).
# Swaps the board DTS, rebuilds (only the kernel/image steps redo), saves images as *-fallback1g*, restores draft 3.
set -euo pipefail
LOG=/out/build_fallback.log
log() { echo "$(date '+%F %T') $*" | tee -a "$LOG"; }
cd /work/openwrt
Q=target/linux/qualcommax
if [ -d $Q/dts ]; then D=$Q/dts; else D=$Q/files/arch/arm64/boot/dts/qcom; fi
cp /port/dts/ipq5018-suncomm-o2.fallback-1g-sgmii.dts $D/ipq5018-suncomm-o2.dts
log "fallback DTS in place: $(grep -c 'sgmii' $D/ipq5018-suncomm-o2.dts) sgmii lines"
touch $D/ipq5018-suncomm-o2.dts   # newer than the old .dtb -> image step rebuilds DTB + FIT (no kernel clean needed)
if make -j2 >>"$LOG" 2>&1; then log "FALLBACK BUILD OK"; else log "FALLBACK BUILD FAILED"; fi
mkdir -p /out/images_fallback1g
for f in bin/targets/qualcommax/ipq50xx/*suncomm*; do cp -a "$f" "/out/images_fallback1g/$(basename "$f" | sed 's/suncomm_o2/suncomm_o2-fallback1g/')"; done
cp /port/dts/ipq5018-suncomm-o2.dts $D/ipq5018-suncomm-o2.dts
log "draft 3 DTS restored; images in /out/images_fallback1g"

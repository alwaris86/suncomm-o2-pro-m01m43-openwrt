#!/bin/bash
# Install rehearsal (step 1): build the INSTALLABLE image (squashfs factory UBI) with the rehearsal DTS
# (/port/dts/ipq5018-suncomm-o2.irehearsal.dts: v2 = only APPSBLENV writable) and the rehearsal files
# (/irehearsal/files). Saves factory.ubi + sysupgrade + manifest to /out/images_irehearsal, then restores the normal
# DTS and removes exactly the copied files (same pattern as openwrt_build_ramtest2.sh).
set -euo pipefail
LOG=/out/build_irehearsal.log
log() { echo "$(date '+%F %T') $*" | tee -a "$LOG"; }
cd /work/openwrt
Q=target/linux/qualcommax
if [ -d $Q/dts ]; then D=$Q/dts; else D=$Q/files/arch/arm64/boot/dts/qcom; fi
LIST=$(cd /irehearsal/files && find . -type f | sed 's|^\./||')
cleanup() {
	cp /port/dts/ipq5018-suncomm-o2.dts $D/ipq5018-suncomm-o2.dts
	touch $D/ipq5018-suncomm-o2.dts
	for f in $LIST; do rm -f "files/$f"; done
	rmdir -p files/etc/irehearse files/usr/sbin 2>/dev/null || true
	log "tree restored (normal DTS, rehearsal files removed: $(echo $LIST | wc -w))"
}
trap cleanup EXIT
python3 /scripts/fix_caldata_case.py target/linux/qualcommax/ipq50xx/base-files/etc/hotplug.d/firmware/11-ath11k-caldata | tee -a "$LOG"
for pt in /port/openwrt-port/patches-switch-ver/955-*.patch; do
	cmp -s "$pt" "target/linux/generic/pending-6.18/$(basename $pt)" || { cp "$pt" target/linux/generic/pending-6.18/; log "kernel patch added: $(basename $pt)"; }
done
cp /port/dts/ipq5018-suncomm-o2.irehearsal.dts $D/ipq5018-suncomm-o2.dts
touch $D/ipq5018-suncomm-o2.dts
for f in $LIST; do
	[ -e "files/$f" ] && { log "REFUSE: files/$f already exists in the tree"; exit 1; }
	mkdir -p "files/$(dirname "$f")"; cp -p "/irehearsal/files/$f" "files/$f"
done
chmod 755 files/usr/sbin/irehearse.sh files/usr/sbin/suncomm-selftest files/etc/init.d/irehearse files/etc/init.d/wifi24-late
log "irehearsal DTS in place: $(grep -c 'install rehearsal: WRITABLE' $D/ipq5018-suncomm-o2.dts) writable NOR parts, $(grep -c 'read-only;' $D/ipq5018-suncomm-o2.dts) read-only; files: $(echo $LIST | tr '\n' ' ')"
grep -E '^CONFIG_PACKAGE_(uboot-envtools|ubi-utils)=y' .config | tee -a "$LOG"
if make -j2 >>"$LOG" 2>&1; then log "IREHEARSAL BUILD OK"; else log "IREHEARSAL BUILD FAILED"; exit 1; fi
mkdir -p /out/images_irehearsal
cp -a bin/targets/qualcommax/ipq50xx/*suncomm*squashfs-factory.ubi bin/targets/qualcommax/ipq50xx/*suncomm*squashfs-sysupgrade.bin \
      bin/targets/qualcommax/ipq50xx/*suncomm*.manifest /out/images_irehearsal/
(cd /out/images_irehearsal && sha256sum * > SHA256SUMS)
log "images: $(ls /out/images_irehearsal | tr '\n' ' ')"

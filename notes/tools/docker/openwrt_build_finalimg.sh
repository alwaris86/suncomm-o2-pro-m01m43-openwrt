#!/bin/bash
# FINAL (installable) image for the Suncomm O2 Pro: squashfs factory UBI + sysupgrade, with every proven fix:
#   patches 950-958 (family-D switch, VLAN, modem PCI ID, WAN SerDes 1, port-7 limits, revisions, headerless CPU port,
#   957 RM5xx MHI rings + early refill, 958 mhi_wwan_mbim gro_cells),
#   main DTS (ECC 8, modem power GPIO 27, switch reset GPIO 39, RTL8221B WAN PHY, realtek,headerless-cpu-port),
#   02_network lan = eth0 (headerless), .config = openwrt_build.sh base + final-image/features.config (kmod-dsa-notag, ...),
#   files = notes/openwrt-port/files (already in the tree) + the PRIVATE first-boot set /firstboot/files
#   (= final-image/files with Wi-Fi names/key and the ASUS MAC filled in by notes/tools/make_firstboot.py).
# Private files are removed from the tree again on exit. Output: /out/images_final/ (+ SHA256SUMS).
set -euo pipefail
LOG=/out/build_final.log
log() { echo "$(date '+%F %T') $*" | tee -a "$LOG"; }
cd /work/openwrt
Q=target/linux/qualcommax
if [ -d $Q/dts ]; then D=$Q/dts; else D=$Q/files/arch/arm64/boot/dts/qcom; fi
LIST=$(cd /firstboot/files && find . -type f | sed 's|^\./||')
cleanup() {
	for f in $LIST; do rm -f "files/$f"; done
	rmdir -p files/etc/modules-boot.d files/usr/sbin files/usr/share/rpcd/acl.d files/usr/share/luci/menu.d files/www/luci-static/resources/view/status/include files/www/luci-static/resources/view/suncomm 2>/dev/null || true
	log "tree cleaned (private first-boot files removed: $(echo $LIST | wc -w))"
}
trap cleanup EXIT
log "=== final image build"
python3 /scripts/fix_caldata_case.py $Q/ipq50xx/base-files/etc/hotplug.d/firmware/11-ath11k-caldata | tee -a "$LOG"
# kernel patches that are not part of openwrt_build.sh's first-run setup
for pt in /port/openwrt-port/patches-switch-ver/955-*.patch /port/openwrt-port/patches-wan/956-*.patch /port/openwrt-port/patches-modem/957-*.patch /port/openwrt-port/patches-modem/958-*.patch; do
	cmp -s "$pt" "target/linux/generic/pending-6.18/$(basename $pt)" || { cp "$pt" target/linux/generic/pending-6.18/; log "kernel patch added: $(basename $pt)"; }
done
ls target/linux/generic/pending-6.18/ | grep -E '^95[0-8]' | tee -a "$LOG"
[ "$(ls target/linux/generic/pending-6.18/ | grep -cE '^95[0-8]')" = 9 ] || { log "REFUSE: patches 950-958 not all present"; exit 1; }
ls target/linux/generic/pending-6.18/ | grep -q '^990-TEST-ONLY' && { log "REFUSE: TEST-ONLY patch present in the tree"; exit 1; }
# T21 freeze fix 962 (MBIM channel 101 without burst mode): main design only; plan-B builds (PLANB) bring their own 961
if [ -z "${PLANB:-}" ]; then cmp -s /port/openwrt-port/patches-modem/962-*.patch target/linux/generic/pending-6.18/962-mhi-quectel-rm5xx-dl-no-burst.patch || { cp /port/openwrt-port/patches-modem/962-*.patch target/linux/generic/pending-6.18/; log "kernel patch added: 962 (T21 fix)"; }
else rm -f target/linux/generic/pending-6.18/962-*.patch; fi
[ -n "${PLANB:-}" ] || ! ls target/linux/generic/pending-6.18/ | grep -q '^959-' || { log "REFUSE: plan-B patch 959 present in the main tree"; exit 1; }
# board network: keep 02_network in sync with the snippet (headerless: lan = eth0)
N=$Q/ipq50xx/base-files/etc/board.d/02_network
L=$(grep -o 'ucidef_set_interface_lan "[^"]*"' /port/openwrt-port/02_network.snippet)
sed -i "/suncomm,o2)/,/;;/ s|ucidef_set_interface_lan \"[^\"]*\"|$L|" $N
grep -A2 'suncomm,o2)' $N | tee -a "$LOG"
# tracked base files (nftables TTL rule etc.): refresh from the repo every build - openwrt_build.sh copied them only once
cp -r /port/openwrt-port/files/. files/
log "base files refreshed: $(cd /port/openwrt-port/files && find . -type f | wc -l) (TTL rule wildcards: $(grep -c 'oifname' files/etc/nftables.d/10-suncomm-ttl.nft))"
# main DTS (no test variant)
cp /port/dts/ipq5018-suncomm-o2.dts $D/ipq5018-suncomm-o2.dts; touch $D/ipq5018-suncomm-o2.dts
log "DTS: headerless=$(grep -c 'realtek,headerless-cpu-port;' $D/ipq5018-suncomm-o2.dts) wanphy=$(grep -c 'phy-handle = <&wanphy>' $D/ipq5018-suncomm-o2.dts) read-only=$(grep -c 'read-only;' $D/ipq5018-suncomm-o2.dts)"
# private first-boot files
for f in $LIST; do
	[ -e "files/$f" ] && { log "REFUSE: files/$f already exists in the tree"; exit 1; }
	mkdir -p "files/$(dirname "$f")"; cp -p "/firstboot/files/$f" "files/$f"
done
chmod 755 files/etc/init.d/* files/usr/sbin/* 2>/dev/null || true
log "first-boot files: $(echo $LIST | tr '\n' ' ')"
# config = base + features
sed -n "/^cat > .config <<'CFG'/,/^CFG$/p" /scripts/openwrt_build.sh | sed '1d;$d' > .config
cat /port/openwrt-port/final-image/features.config >> .config
make defconfig >>"$LOG" 2>&1
missing=0
for p in $(grep -E '^CONFIG_PACKAGE_[A-Za-z0-9_.+-]+=y' /port/openwrt-port/final-image/features.config | sed 's/=y//'); do
	grep -q "^$p=y" .config || { log "MISSING after defconfig: $p"; missing=$((missing+1)); }
done
log "packages missing after defconfig: $missing"
make -j2 download >>"$LOG" 2>&1 || make -j1 download >>"$LOG" 2>&1
# IGNORE_ERRORS=m: a driver package (=m, ALL_KMODS) that fails to build must not stop the image; failures are listed below
if make -j2 IGNORE_ERRORS=m >>"$LOG" 2>&1; then log "FINAL BUILD OK"; else log "FINAL BUILD FAILED (see log)"; exit 1; fi
log "driver packages that failed to build: $(grep -oE 'ERROR: package/[^ ]+ failed' "$LOG" | sort -u | tr '
' ' ')"
mkdir -p /out/images_final
rm -f /out/images_final/*
cp -a bin/targets/qualcommax/ipq50xx/*suncomm*squashfs-factory.ubi bin/targets/qualcommax/ipq50xx/*suncomm*squashfs-sysupgrade.bin \
      bin/targets/qualcommax/ipq50xx/*suncomm*.manifest /out/images_final/
(cd /out/images_final && sha256sum * > SHA256SUMS)
# driver store: all signed target packages (kmods) + index, named after the kernel fingerprint
VM=$(cat build_dir/target-*/linux-qualcommax_ipq50xx/linux-*/.vermagic)
rm -rf /out/driver_store/feed; mkdir -p /out/driver_store/feed
cp -a bin/targets/qualcommax/ipq50xx/packages/. /out/driver_store/feed/
echo "$VM" > /out/driver_store/feed/KERNEL_VERMAGIC
log "driver store: $(ls /out/driver_store/feed/*.apk | wc -l) packages, $(du -sh /out/driver_store/feed | cut -f1), kernel vermagic $VM"
log "images: $(ls /out/images_final | tr '\n' ' ')"

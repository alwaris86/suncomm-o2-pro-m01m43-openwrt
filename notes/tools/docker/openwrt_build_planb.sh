#!/bin/bash
# PLAN-B TEST image (QMI + QMAP like stock; notes/openwrt-port/PLANB_QMI_QMAP.md). Same as the final image plus:
#   kernel patch 959 (MHI channels 14/15 "QMI", 100/101 "IP_HW0"), kmod-mhi-net + kmod-rmnet, no ALL_KMODS,
#   files from notes/openwrt-port/planb-files (ModemManager --test-multiplex-requested, no driver-store line).
# Built in its own Docker volume openwrt-planb (a copy of openwrt-main), so the main tree is never touched.
# Runs a copy of openwrt_build_finalimg.sh with its own log and output folder, so the main image is never overwritten:
#   log /out/build_planb.log, images /out/images_planb/. Patch 959 and the ModemManager patch stay in this volume.
#   the main tree never sees them.
set -euo pipefail
cd /work/openwrt
P=target/linux/generic/pending-6.18
PB=/port/openwrt-port/planb-files
IMGD=images_planb
# T21 test MBIM=1: the MAIN design (MBIM, no 959, no plan-B files) + 961m (MBIM download channel without burst
# mode), built here because this volume has no ALL_KMODS (fast). Images: /out/images_mbimfix/.
if [ -n "${MBIM:-}" ]; then PB=/tmp/no-planb-files; mkdir -p $PB; IMGD=images_mbimfix; fi
PLIST=$(cd $PB && find . -type f | sed 's|^\./||')
MMP=feeds/packages/net/modemmanager/patches
done_planb() {
	# the plan-B volume is separate from the main tree: keep 959 + the MM patch there (removing them forces a full
	# kernel/package rebuild next time); only the plan-B files leave the files/ overlay
	for f in $PLIST; do rm -f "files/$f"; done
	rmdir -p files/etc/init.d files/etc/uci-defaults 2>/dev/null || true
	echo "$(date '+%F %T') plan-B cleanup: plan-B files removed from files/ (959 + MM patch stay in this volume)" | tee -a /out/build_planb.log
}
trap done_planb EXIT
rm -f $P/959-*.patch
[ -n "${MBIM:-}" ] || cp /port/openwrt-port/patches-modem-planb/959-*.patch $P/
# T21 A/B: NO957=1 adds patch 960 (mainline ring sizes 128/128, events 1024 instead of 957's 256/512 + 2048)
rm -f $P/960-*.patch $P/961-*.patch
[ -n "${NO957:-}" ] && { cp /port/openwrt-port/patches-modem-planb/960-*.patch $P/; echo "$(date '+%F %T') NO957: patch 960 (mainline ring sizes) added" | tee -a /out/build_planb.log; }
[ -n "${MBIM:-}" ] && { cp /port/openwrt-port/patches-modem-planb/mbim/961-*.patch $P/; echo "$(date '+%F %T') MBIM: main design + patch 961m (MBIM download channel without burst mode), no 959" | tee -a /out/build_planb.log; }
[ -n "${NOBURST:-}" ] && { cp /port/openwrt-port/patches-modem-planb/961-*.patch $P/; echo "$(date '+%F %T') NOBURST: patch 961 (download channel without burst mode) added" | tee -a /out/build_planb.log; }
# DR11b: ModemManager QMAP link name without a dot (netifd treated "qmapmux0.0" as a VLAN)
cp /port/openwrt-port/patches-modem-planb/modemmanager/900-*.patch $MMP/
for f in $PLIST; do
	[ -e "files/$f" ] && { echo "REFUSE: files/$f already in the tree"; exit 1; }
	mkdir -p "files/$(dirname "$f")"; cp -p "$PB/$f" "files/$f"
done
[ -n "${MBIM:-}" ] || chmod 755 files/etc/init.d/modemmanager files/etc/uci-defaults/99-suncomm-zplanb
sed -e 's|^LOG=/out/build_final.log|LOG=/out/build_planb.log|' \
    -e "s|/out/images_final|/out/$IMGD|g" \
    -e 's|/out/driver_store/feed|/out/driver_store_planb/feed|g' \
    -e 's|=== final image build|=== PLAN-B test image build (patch 959, QMI + QMAP)|' \
    -e 's|^\(cat /port/openwrt-port/final-image/features.config >> .config\)$|\1\ncat /port/openwrt-port/final-image/planb.config >> .config|' \
    /scripts/openwrt_build_finalimg.sh > /tmp/build_planb_inner.sh
grep -q 'planb.config' /tmp/build_planb_inner.sh && grep -q "$IMGD" /tmp/build_planb_inner.sh || { echo "REFUSE: script rewrite failed"; exit 1; }
grep -q 'rmdir -p files/etc/modules-boot.d' /tmp/build_planb_inner.sh   # sanity: same script
PLANB=1 bash /tmp/build_planb_inner.sh
L=/out/build_planb.log
KS=$(ls -d build_dir/target-*/linux-qualcommax_ipq50xx/linux-6.18*/drivers/bus/mhi/host/pci_generic.c | head -1)
echo "$(date '+%F %T') ring sizes in the built kernel: $(grep -oE 'IP_HW0", [0-9]+' "$KS" | tr '\n' ' ') events: $(sed -n '/mhi_quectel_rm5xx_events/,/};/p' "$KS" | grep -oE 'HW_DATA\([0-9]+, [0-9]+' | tr '\n' ' ')" | tee -a $L
echo "$(date '+%F %T') burst-off entries in the RM5xx table: $(sed -n '/mhi_quectel_rm5xx_channels\[\]/,/^};/p' "$KS" | grep -c 'MHI_DB_BRST_DISABLE, .lpm_notify') (MBIM ch101: $(grep -c 'T21 fix 961m' "$KS"))" | tee -a $L
grep -E 'Applying .*959-' $L >/dev/null && echo "$(date '+%F %T') patch 959 applied" | tee -a $L || echo "$(date '+%F %T') NOTE: 959 apply line not found in the log - check" | tee -a $L
for k in mhi_net rmnet; do grep -q "kmod-${k/_/-}" /out/$IMGD/*.manifest && echo "$(date '+%F %T') manifest has kmod-${k/_/-}" | tee -a $L; done
MMB=$(ls -d build_dir/target-*/modemmanager-*/ipkg-install/usr/sbin/ModemManager 2>/dev/null | head -1)
grep -q 'qmapmux%u_' "$MMB" && echo "$(date '+%F %T') ModemManager has the no-dot link name (qmapmux%u_)" | tee -a $L || echo "$(date '+%F %T') WARNING: ModemManager link-name patch NOT found in $MMB" | tee -a $L

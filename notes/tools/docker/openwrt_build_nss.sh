#!/bin/bash
# PLAN C (NSS) test image for the Suncomm O2 Pro: our board + fixes on top of kuncy7/openwrt-nss-edma (branch
# c3po-tag-8021q, kernel 6.18.64 = same as our main tree) with the kuncy7/nss-packages feed (ipq50xx-rebase).
# notes/openwrt-port/PLANC_NSS.md. Own Docker volume openwrt-nss (never touches openwrt-main / openwrt-planb).
#   /work = volume openwrt-nss, /port = notes (ro), /scripts = notes/tools/docker (ro), /bdf = recon/bdf/out (ro),
#   /firstboot = recon/firstboot (ro, private), /out = recon/openwrt_build_main. Log /out/build_nss.log, images /out/images_nss/.
# Differences from the main image:
#   - the fork's own rtl8365mb pending series (762 8021q tagger, 777 family infrastructure) is removed: our proven
#     family-D patches 950-956 (headerless CPU port) replace it - same route as the fork's TP-Link EX511 v2 (fabric none)
#   - the fork's 937 (generic SDX75 burst doorbells) is removed: it edits the same table as our 957/962 (RM520N = SDX6x)
#   - DTS + #include "ipq5018-nss.dtsi"; .config + nss.config; files + nss/files
#   /port = build/port, made by hardware/assemble.py from hardware/<part>/ (2026-12-10). Never edit build/port.
#   PUBLIC=1 (2026-12-10): release image for everyone - no private inputs: first-boot template from /port (Wi-Fi name and
#     password + Wi-Fi board data are copied from the router's own Suncomm half at first start, suncomm-stock-import), no
#     recon/firstboot (Wi-Fi password, Tailscale key, ASUS MAC), no board-2 files from /bdf. Refuses if any slips in.
#   - first boot: flow offloading OFF and packet steering OFF (ECM needs them off; the fork's 98-nss-offload sets the same)
set -euo pipefail
LOG=/out/build_nss.log
log() { echo "$(date '+%F %T') $*" | tee -a "$LOG"; }
cd /work
if [ ! -d openwrt/.git ]; then
	log "clone kuncy7/openwrt-nss-edma c3po-tag-8021q"
	git clone -q --depth 1 -b c3po-tag-8021q https://github.com/kuncy7/openwrt-nss-edma.git openwrt
fi
cd openwrt
log "=== PLAN C NSS build, tree $(git log -1 --format='%h %cd')"
P=target/linux/generic/pending-6.18
# nss1 try 5 (2026-12-07): start from the fork's own pending patches every time (git checkout), then strip only the parts
# that edit drivers/net/dsa/realtek/* (our 950-956 own that driver). Whole-patch removal broke 0959 (AN8855 tagger), which
# builds on 762's dsa.h tag IDs - so 762/779 keep their shared dsa.h/tag_* parts. Plus 937 (SDX75 burst, same table as 957/962).
git checkout -q -- $P
python3 /scripts/strip_realtek_hunks.py $P > /tmp/removed.txt
rm -f $P/777-01-dt-bindings-net-dsa-realtek-add-RTL8367S-VB.patch $P/937-*
left=$(grep -lE '^\+\+\+ .*drivers/net/dsa/realtek/' $P/*.patch | grep -vE '/95[0-6]-' || true); [ -z "$left" ] || { log "REFUSE: fork realtek driver edits left: $left"; exit 1; }
log "fork patches: $(grep -c removed /tmp/removed.txt) removed, $(grep -c stripped /tmp/removed.txt) stripped (realtek driver parts), 777-01 + 937 removed"
# kmod-rtl8367s-nss needs the fork's 777 family infrastructure; we use the headerless route instead, so drop the package
rm -rf package/kernel/rtl8367s-nss
# try 6: nss-tools-dwmac DEPENDS on +kmod-rtl8367s-nss -> drop that dependency (our board: fabric none, the module is never loaded)
git checkout -q -- package/nss/nss-tools/Makefile; sed -i '/+TARGET_qualcommax_ipq50xx:kmod-rtl8367s-nss/d' package/nss/nss-tools/Makefile
grep -q kmod-rtl8367s-nss package/nss/nss-tools/Makefile && { log "REFUSE: nss-tools still needs kmod-rtl8367s-nss"; exit 1; }
# board setup + base .config from openwrt_build.sh (everything before its download/build step)
{ echo 'set -euo pipefail'; echo "LOG=$LOG"; echo 'log() { echo "$(date "+%F %T") $*" | tee -a "$LOG"; }'; echo 'cd /work/openwrt'
  sed -n '/^log "openwrt commit/,/^log "download sources"/p' /scripts/openwrt_build.sh | sed '$d'; } > /tmp/setup.sh
grep -q 'add Suncomm O2 Pro board files' /tmp/setup.sh || { log "REFUSE: setup extract failed"; exit 1; }
bash /tmp/setup.sh
# public: no board files made from Suncomm's Qualcomm data in the download; the router makes them (suncomm-stock-import)
[ -n "${PUBLIC:-}" ] && rm -f files/lib/firmware/ath11k/IPQ5018/hw1.0/board-2.bin files/lib/firmware/ath11k/QCN6122/hw1.0/board-2.bin
# the rest of the main image's kernel patches (957/958 modem, 962 T21 fix)
for pt in /port/openwrt-port/patches-modem/957-*.patch /port/openwrt-port/patches-modem/958-*.patch /port/openwrt-port/patches-modem/962-*.patch; do cp "$pt" $P/; done
log "our patches: $(ls $P | grep -E '^9(5[0-8]|62)-' | cut -c1-3 | tr '\n' ' ')"
[ "$(ls $P | grep -cE '^9(5[0-8]|62)-')" = 10 ] || { log "REFUSE: patches 950-958 + 962 not all present"; exit 1; }
# DTS with the NSS node
Q=target/linux/qualcommax; if [ -d $Q/dts ]; then D=$Q/dts; else D=$Q/files/arch/arm64/boot/dts/qcom; fi
sed -e 's|^#include "ipq5018-ess.dtsi"$|#include "ipq5018-ess.dtsi"\n#include "ipq5018-nss.dtsi"|' -e 's|<&q6_wcss_pd[13]>|<\&q6v5_wcss>|' /port/dts/ipq5018-suncomm-o2.dts > $D/ipq5018-suncomm-o2.dts
# try 7: the fork's Wi-Fi binding (no q6_wcss_pd1/pd3 labels; boot-args + memory-region like its GL-B3000)
cat /port/openwrt-port/nss/suncomm-o2-nss-wifi.dtsi >> $D/ipq5018-suncomm-o2.dts
# OCTEST=1 (2026-12-07): overclock test variant - boost OPPs 1392/1488 MHz (off unless boost=1) + auto ladder test
[ -n "${OCTEST:-}" ] && cat /port/openwrt-port/nss/suncomm-o2-oc.dtsi >> $D/ipq5018-suncomm-o2.dts
log "DTS: oc-steps=$(grep -c turbo-mode $D/ipq5018-suncomm-o2.dts) nss-wifi=$(grep -c 'boot-args' $D/ipq5018-suncomm-o2.dts) pd-labels-left=$(grep -c 'q6_wcss_pd' $D/ipq5018-suncomm-o2.dts) nss include=$(grep -c 'ipq5018-nss.dtsi' $D/ipq5018-suncomm-o2.dts) headerless=$(grep -c 'realtek,headerless-cpu-port;' $D/ipq5018-suncomm-o2.dts)"
# files: tracked base files, private first-boot set, NSS preset
cp -r /port/openwrt-port/files/. files/
# private files must never stay in the build tree, also when a build stops early (2026-12-08 run exited 1 after the
# images, so the end-of-build cleanup never ran and the filled first-boot file + Tailscale state stayed): clean before
# staging, and again on every exit
rm -rf files/etc/tailscale; rm -f files/etc/hotplug.d/ieee80211/20-suncomm-wifi-late files/etc/uci-defaults/99-suncomm-firstboot
FB=/firstboot/files
if [ -n "${PUBLIC:-}" ]; then   # unfilled template + the lights script (make_firstboot.py adds it for the private set)
	FB=/tmp/public-firstboot; rm -rf $FB; cp -r /port/openwrt-port/final-image/files $FB
	mkdir -p $FB/usr/sbin; cp /port/openwrt-port/final-image/signal-leds.sh $FB/usr/sbin/signal-leds.sh
fi
LIST=$(cd $FB && find . -type f | sed 's|^\./||')
for f in $LIST; do mkdir -p "files/$(dirname "$f")"; cp -p "$FB/$f" "files/$f"; done
cleanup_private() { for f in $LIST; do rm -f "files/$f"; done; rm -rf files/etc/tailscale; rm -f files/etc/hotplug.d/ieee80211/20-suncomm-wifi-late; }
trap cleanup_private EXIT
sed -i "s/flow_offloading='1'/flow_offloading='0'/; s/packet_steering='1'/packet_steering='0'/" files/etc/uci-defaults/99-suncomm-firstboot
cp -r /port/openwrt-port/nss/files/. files/
# nss3: on the NSS image ath11k is loaded late by nss-dwmac-up (after the NSS core, ~40 s), so on the first boot
# uci-defaults ran with NO wifi-device sections; 10-wifi-detect then wrote OpenWrt defaults (APs disabled) - nss2 had no
# Wi-Fi. Re-apply the private Wi-Fi block once, from the phy hotplug, when both radios exist. Private (built from
# /firstboot), removed from the tree after the build like the other private files.
W=files/etc/hotplug.d/ieee80211/20-suncomm-wifi-late; mkdir -p "$(dirname $W)"
{ echo '#!/bin/sh'
  echo '[ "$ACTION" = add ] || exit 0; [ -f /etc/suncomm-wifi-applied ] && exit 0'
  echo '[ "$(uci -q show wireless | grep -c "=wifi-device$")" -ge 2 ] || exit 0'
  echo 'touch /etc/suncomm-wifi-applied'
  sed -n '/^# --- WiFi/,/^uci commit wireless$/p' $FB/etc/uci-defaults/99-suncomm-firstboot
  echo 'logger -t suncomm-wifi "Wi-Fi settings applied after the late radio load (uptime $(cut -d" " -f1 /proc/uptime) s)"'
  # nss3 showed wifi24-late starting 2.4 GHz twice (its boot waiter + a second start from here): only hold the 2.4 GHz
  # radio here (same marker as wifi24-late); its boot-time waiter, already running, starts it at 130 s
  echo 'if [ "$(cut -d. -f1 /proc/uptime)" -lt 125 ]; then for r in $(uci -q show wireless | sed -n "s/^wireless\.\([^.=]*\)=wifi-device$/\1/p"); do [ "$(uci -q get wireless.$r.band)" = 2g ] && { uci set wireless.$r.disabled=1; uci set wireless.$r.suncomm_late=1; }; done; uci commit wireless; fi'
  echo '( sleep 5; ubus call network reload ) </dev/null >/dev/null 2>&1 &'
} > $W
grep -q 'uci commit wireless' $W && grep -q 'default_' $W || { log "REFUSE: Wi-Fi late block not extracted"; exit 1; }
chmod 755 $W
# LOADTEST=1 (2026-12-08): test-round flags (35-min deadline back to stock, no self-test). Normal builds = final image:
# no flags, so the router stays on OpenWrt (check (b) long run, real install)
if [ -z "${LOADTEST:-}${OCTEST:-}${WEBTEST:-}" ]; then rm -f files/etc/suncomm-loadtest.auto files/etc/suncomm-loadtest.deadline-only; fi
# WEBTEST=1 (2026-12-08): router-side web-page test variant (check (a) over Tailscale); normal builds drop the test files
if [ -n "${WEBTEST:-}" ]; then touch files/etc/suncomm-webtest.auto; mkdir -p files/etc/rc.d; ln -sf ../init.d/suncomm-webtest files/etc/rc.d/S99suncomm-webtest; else rm -f files/etc/suncomm-webtest.auto files/etc/rc.d/S99suncomm-webtest files/etc/init.d/suncomm-webtest files/usr/sbin/suncomm-webtest; fi
if [ -n "${OCTEST:-}" ]; then touch files/etc/suncomm-octest.auto; mkdir -p files/etc/rc.d; ln -sf ../init.d/suncomm-octest files/etc/rc.d/S99suncomm-octest; else rm -f files/etc/suncomm-octest.auto files/etc/rc.d/S99suncomm-octest files/etc/init.d/suncomm-octest files/usr/sbin/suncomm-octest; fi
mkdir -p files/etc/rc.d; ln -sf ../init.d/suncomm-modem-awake files/etc/rc.d/S11suncomm-modem-awake; ln -sf ../init.d/suncomm-tune files/etc/rc.d/S99suncomm-tune   # web page Network -> Speed tuning (2026-12-07)   # nss2: modem runtime PM off at boot
# app store id (2026-12-14): tree revision + hash of the feed commits = folder of the matching app store (build_appstore.sh)
echo "$(./scripts/getver.sh)-$(for f in feeds/*/; do git -C "$f" rev-parse HEAD 2>/dev/null; done | sha256sum | cut -c1-8)" > files/etc/suncomm-appstore.id
echo "Suncomm O2 NSS $(date +%Y-%m-%d)${PUBLIC:+ (public)}${LOADTEST:+ (test)}${OCTEST:+ (overclock test)}${WEBTEST:+ (web test)}" > files/etc/suncomm-build   # version label (owner 2026-12-08)
chmod 755 files/etc/init.d/* files/usr/sbin/* files/usr/libexec/rpcd/* 2>/dev/null || true
log "first boot: flow_offloading=$(grep -o "flow_offloading='[01]'" files/etc/uci-defaults/99-suncomm-firstboot) nss preset=$(grep -c "topology 'lan-trunk'" files/etc/config/nss)"
if [ -n "${PUBLIC:-}" ]; then   # nothing private may be in the image tree
	bad=$( { ls -d files/etc/tailscale 2>/dev/null; grep -rl 'variant=Suncomm-O2' files/lib/firmware 2>/dev/null; grep -L 'WIFIKEY' files/etc/uci-defaults/99-suncomm-firstboot; } || true)
	[ -z "$bad" ] || { log "REFUSE: public image has private files: $bad"; exit 1; }
	[ -x files/usr/sbin/suncomm-stock-import ] || { log "REFUSE: public image without suncomm-stock-import"; exit 1; }
	log "public: no private files (no Tailscale state, no board-2, Wi-Fi template unfilled)"
fi
# config = base (written by the setup) + main features + NSS
cat /port/openwrt-port/final-image/features.config /port/openwrt-port/nss/nss.config >> .config
# driver store (2026-12-08): stale "kmod-* is not set" lines from earlier defconfigs blocked ALL_KMODS (only 97 kmods) -> drop them
sed -i '/^# CONFIG_PACKAGE_kmod-.* is not set$/d' .config
make defconfig >>"$LOG" 2>&1
log "driver packages selected: $(grep -c '^CONFIG_PACKAGE_kmod-.*=m' .config) as modules, $(grep -c '^CONFIG_PACKAGE_kmod-.*=y' .config) built in"
grep -q "^CONFIG_PACKAGE_luci-app-nlbwmon=y" .config && log "CHECK: luci-app-nlbwmon still selected (should be off on NSS)"
for p in CONFIG_PACKAGE_luci-app-tailscale-community CONFIG_PACKAGE_nss-tools-dwmac CONFIG_ATH11K_NSS_SUPPORT CONFIG_NSS_DRV_RMNET_ENABLE CONFIG_TARGET_qualcommax_ipq50xx_DEVICE_suncomm_o2 CONFIG_BUSYBOX_CONFIG_MICROCOM CONFIG_BUSYBOX_CONFIG_STTY; do
	grep -q "^$p=y" .config && log "config ok: $p" || log "CONFIG MISSING: $p"
done
make -j"${JOBS:-$(nproc)}" download >>"$LOG" 2>&1 || make -j1 download >>"$LOG" 2>&1
if make -j"${JOBS:-$(nproc)}" IGNORE_ERRORS=m >>"$LOG" 2>&1; then log "NSS BUILD OK"; log "driver packages that failed to build: $(grep -oE 'ERROR: package/[^ ]+ failed' "$LOG" | sort -u | tr -s '[:space:]' ' ')"; else
	log "NSS BUILD FAILED at -j${JOBS:-$(nproc)} - re-running -j1 V=s"; make -j1 V=s >/out/build_nss_error.log 2>&1 || { log "NSS BUILD FAILED (see build_nss_error.log)"; exit 1; }
	log "NSS BUILD OK (after -j1)"
fi
OUTD=/out/images_nss${PUBLIC:+_public}${OCTEST:+_oc}${WEBTEST:+_web}; mkdir -p $OUTD; rm -f $OUTD/*
cp -a bin/targets/qualcommax/ipq50xx/*suncomm*squashfs-factory.ubi bin/targets/qualcommax/ipq50xx/*suncomm*squashfs-sysupgrade.bin bin/targets/qualcommax/ipq50xx/*suncomm*.manifest $OUTD/
(cd $OUTD && sha256sum * > SHA256SUMS)
# driver store export for THIS kernel (normal builds only): signed target packages + index, named after the kernel fingerprint
if [ -z "${LOADTEST:-}${OCTEST:-}${WEBTEST:-}${PUBLIC:-}" ]; then VM=$(cat build_dir/target-*/linux-qualcommax_ipq50xx/linux-*/.vermagic)
	rm -rf /out/driver_store_nss/feed; mkdir -p /out/driver_store_nss/feed; cp -a bin/targets/qualcommax/ipq50xx/packages/. /out/driver_store_nss/feed/
	echo "$VM" > /out/driver_store_nss/feed/KERNEL_VERMAGIC
	log "driver store: $(ls /out/driver_store_nss/feed/kmod-*.apk 2>/dev/null | wc -l) kmods, $(du -sh /out/driver_store_nss/feed | cut -f1), kernel $VM"; fi
for k in kmod-qca-nss-drv kmod-qca-nss-ecm kmod-qca-dwmac-nss nss-firmware kmod-ath11k xz; do grep -q "^$k " $OUTD/*.manifest && log "manifest has $k" || log "MANIFEST MISSING $k"; done
# private first-boot files out of the tree again
for f in $LIST; do rm -f "files/$f"; done
rm -f files/etc/rc.d/S11suncomm-modem-awake
rm -f files/etc/rc.d/S99suncomm-tune files/etc/rc.d/S99suncomm-octest files/etc/suncomm-octest.auto files/etc/rc.d/S99suncomm-webtest files/etc/suncomm-webtest.auto
rm -f files/etc/hotplug.d/ieee80211/20-suncomm-wifi-late
log "images ($OUTD): $(ls $OUTD | tr '\n' ' ')"

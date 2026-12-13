#!/bin/bash
# First OpenWrt 25.12 build for the Suncomm O2 Pro (inside suncomm-openwrt-build, user "builder").
# /work = docker volume (case-sensitive, on F:), /port = notes (read-only), /bdf = recon/bdf/out (read-only),
# /out = results folder on F:. Resumable: re-running skips steps already done.
set -euo pipefail
OWRT=${OWRT:-openwrt-25.12}
LOG=/out/build.log
log() { echo "$(date '+%F %T') $*" | tee -a "$LOG"; }
cd /work
if [ ! -d openwrt/.git ]; then
    log "clone $OWRT"
    git clone -q --branch $OWRT https://github.com/openwrt/openwrt.git
fi
cd openwrt
log "openwrt commit $(git log -1 --format='%h %cd')"
# git.openwrt.org is very slow from the owner's network (2026-12-12: ~12 KB/s vs GitHub 7 MB/s): fetch the
# feeds from their official GitHub mirrors (github.com/openwrt/{packages,luci,routing,telephony}).
git config --global --get-all url.https://github.com/openwrt/.insteadOf 2>/dev/null | grep -q feed/ || {
    git config --global --add url.https://github.com/openwrt/.insteadOf https://git.openwrt.org/feed/
    git config --global --add url.https://github.com/openwrt/.insteadOf https://git.openwrt.org/project/; }
# Source downloads (2026-12-12, new PC): the default GNU mirrors gave ~15 KB/s and one stalled at 0 B/s for good
# (curl has no stall limit). Fast from the owner's network: mirror.freedif.org (SG, ~20 MB/s), mirrors.dotsrc.org
# (~9 MB/s) -> put them first for @GNU, and make curl give up on a mirror below 20 KB/s for 30 s (next mirror).
python3 - <<'PYEOF'
import json, collections
p = 'scripts/projectsmirrors.json'
d = json.load(open(p), object_pairs_hook=collections.OrderedDict)
fast = ['https://mirror.freedif.org/GNU', 'https://mirrors.dotsrc.org/gnu']
d['@GNU'] = fast + [m for m in d['@GNU'] if m not in fast]
json.dump(d, open(p, 'w'), indent='\t')
PYEOF
grep -q -- '--speed-limit' scripts/download.pl || \
    sed -i 's/qw(curl -f --connect-timeout 5 --retry 3 --location)/qw(curl -f --connect-timeout 5 --retry 3 --speed-limit 20480 --speed-time 30 --location)/' scripts/download.pl
log "download mirrors: @GNU first $(python3 -c "import json;print(json.load(open('scripts/projectsmirrors.json'))['@GNU'][0])"); curl stall limit $(grep -c -- '--speed-limit' scripts/download.pl)"
if [ ! -f .feeds_done ]; then
    log "feeds update/install"
    ./scripts/feeds update -a >>"$LOG" 2>&1 && ./scripts/feeds install -a >>"$LOG" 2>&1 && touch .feeds_done
fi

log "add Suncomm O2 Pro board files"
Q=target/linux/qualcommax
# 25.12 keeps board DTS in files/arch/arm64/boot/dts/qcom (main moved them to dts/ in Feb 2026)
if [ -d $Q/dts ]; then D=$Q/dts; else D=$Q/files/arch/arm64/boot/dts/qcom; fi
ls $D/ipq5018-gl-b3000.dts >/dev/null && log "DTS folder: $D"
cp /port/dts/ipq5018-suncomm-o2.dts $D/
grep -q 'Device/suncomm_o2' $Q/image/ipq50xx.mk || cat /port/openwrt-port/ipq50xx.mk.build1.snippet >> $Q/image/ipq50xx.mk
# default DEVICE_DTS = $(SOC)-<last word of device name> = ipq5018-o2 -> must be set explicitly
grep -q 'DEVICE_DTS := ipq5018-suncomm-o2' $Q/image/ipq50xx.mk || \
    sed -i '/^define Device\/suncomm_o2/,/^endef/ s/^\tSOC := ipq5018$/\tSOC := ipq5018\n\tDEVICE_DTS := ipq5018-suncomm-o2/' $Q/image/ipq50xx.mk
N=$Q/ipq50xx/base-files/etc/board.d/02_network
if ! grep -q 'suncomm,o2' $N; then
python3 - "$N" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read(); snip = open('/port/openwrt-port/02_network.snippet').read()
a = '\tcase $board in\n'
assert a in s
k = s.index(a) + len(a)          # first case only = interface setup
open(p, 'w').write(s[:k] + snip + s[k:])
PY
fi
# keep our 02_network lan list in sync with the snippet (tree may hold an older entry)
L=$(grep -o 'ucidef_set_interface_lan "[^"]*"' /port/openwrt-port/02_network.snippet)
sed -i "/suncomm,o2)/,/;;/ s|ucidef_set_interface_lan \"[^\"]*\"|$L|" $N
grep -A2 'suncomm,o2)' $N | tee -a "$LOG"
# Our switch is an RTL8367S-VB (family D, chip id 0x6642: the only id the stock driver accepts).
# Mainline rtl8365mb rejects it -> add gusfm's family-D patches (kuncy7/openwrt-nss-edma, tested on
# TP-Link EX511 v2 IPQ5018). Numbered 950/951 to sort after main's 946-v7.4. Kernel 6.18 only (main).
if [ -d target/linux/generic/pending-6.18 ]; then
    cp /port/openwrt-port/patches-family-d/946-*.patch target/linux/generic/pending-6.18/950-net-dsa-realtek-rtl8365mb-add-RTL8367D-family-support.patch
    cp /port/openwrt-port/patches-family-d/947-*.patch target/linux/generic/pending-6.18/951-net-dsa-realtek-rtl8365mb-add-VLAN-support-for-RTL8367D.patch
    log "family-D switch patches added (950/951)"
    # Modem 17cb:0308 sub 17cb:5201 -> Quectel RM5xx MHI profile (IP_HW0_MBIM data channel for mhi_wwan_mbim)
    cp /port/openwrt-port/patches-modem/952-*.patch target/linux/generic/pending-6.18/
    log "modem PCI-ID patch added (952)"
    # WAN socket: RTL8367D SerDes 1 = ext interface 1 = port 7 (HSGMII 2.5G), our patch from stock disassembly (R9)
    cp /port/openwrt-port/patches-wan/953-*.patch target/linux/generic/pending-6.18/
    log "WAN SerDes-1 patch added (953)"
    # WAN port 7 rate limits + line-rate bypass bit (R9 follow-up, from stock formulas)
    cp /port/openwrt-port/patches-wan/954-*.patch target/linux/generic/pending-6.18/
    log "WAN port-7 limits patch added (954)"
    # Switch revision 0x0050 (RTL8367SC marking): accept all family D revisions (N4-auto run 4 finding)
    cp /port/openwrt-port/patches-switch-ver/955-*.patch target/linux/generic/pending-6.18/
    log "family-D revision patch added (955)"
    # Headerless CPU port (gusfm/kuncy7 948): this RTL8367S-VB hands frames to the CPU untagged at 2.5G
    # (N4-auto runs 18-22); with DT realtek,headerless-cpu-port the fabric switches lan1/lan2/wan, host on eth0 (run 24b)
    cp /port/openwrt-port/patches-wan/956-*.patch target/linux/generic/pending-6.18/
    log "headerless CPU port patch added (956)"
fi
C=$Q/ipq50xx/base-files/etc/hotplug.d/firmware/11-ath11k-caldata
if ! grep -q 'suncomm,o2' $C; then
python3 - "$C" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
ipq = '''\tsuncomm,o2)
\t\tcaldata_extract "0:ART" 0x1000 0x20000
\t\tlabel_mac=$(mtd_get_mac_binary ledeinfo 0x18)
\t\tath11k_patch_mac $(macaddr_add $label_mac 1) 0
\t\tath11k_remove_regdomain
\t\tath11k_set_macflag
\t\t;;
'''
qcn = '''\tsuncomm,o2)
\t\tcaldata_extract "0:ART" 0x4c000 0x20000
\t\tlabel_mac=$(mtd_get_mac_binary ledeinfo 0x18)
\t\tath11k_patch_mac $(macaddr_add $label_mac 2) 0
\t\tath11k_remove_regdomain
\t\tath11k_set_macflag
\t\t;;
'''
a = '"ath11k/IPQ5018/hw1.0/cal-ahb-c000000.wifi.bin")\n\tcase "$board" in\n'
b = '"ath11k/QCN6122/hw1.0/cal-ahb-b00b040.wifi.bin")\n\tcase "$board" in\n'
assert a in s and b in s
s = s.replace(a, a + ipq, 1).replace(b, b + qcn, 1)
open(p, "w").write(s)
PY
fi
python3 /scripts/fix_caldata_case.py $C | tee -a "$LOG"
P=$Q/ipq50xx/base-files/lib/upgrade/platform.sh
if ! grep -q 'suncomm,o2' $P; then
python3 - "$P" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
for a in ('\tliteon,wpx8324)\n', '\tyuncore,ax830|\\\n'):   # main / 25.12
    if a in s:
        s = s.replace(a, '\tsuncomm,o2|\\\n' + a, 1); break
else:
    raise SystemExit('platform.sh: no anchor')
open(p, 'w').write(s)
PY
fi
# WiFi board data straight into the image (ipq-wifi equivalent)
mkdir -p files/lib/firmware/ath11k/IPQ5018/hw1.0 files/lib/firmware/ath11k/QCN6122/hw1.0
cp /bdf/board-suncomm_o2.ipq5018 files/lib/firmware/ath11k/IPQ5018/hw1.0/board-2.bin
cp /bdf/board-suncomm_o2.qcn6122 files/lib/firmware/ath11k/QCN6122/hw1.0/board-2.bin
# Our own files (e.g. TTL 64 / hop limit 64 on the modem link, the owner's decision 2026-11-29)
cp -r /port/openwrt-port/files/. files/
chmod 755 files/etc/rc.button/* 2>/dev/null || true   # button scripts must be executable
git diff --stat >> "$LOG"; git status --short | head -20 >> "$LOG"

log "config"
cat > .config <<'CFG'
CONFIG_TARGET_qualcommax=y
CONFIG_TARGET_qualcommax_ipq50xx=y
CONFIG_TARGET_qualcommax_ipq50xx_DEVICE_suncomm_o2=y
CONFIG_TARGET_ROOTFS_INITRAMFS=y
CONFIG_PACKAGE_luci=y
CONFIG_PACKAGE_iperf3=y
CONFIG_PACKAGE_tcpdump=y
CONFIG_PACKAGE_ethtool=y
CONFIG_PACKAGE_pciutils=y
CONFIG_PACKAGE_usbutils=y
CONFIG_PACKAGE_mtd-utils-flash-otp=y
CONFIG_PACKAGE_kmod-tcp-bbr=y
CONFIG_PACKAGE_luci-proto-mbim=y
CONFIG_PACKAGE_tailscale=y
# RAM-test helpers (build 4): read the 2.5G WAN PHY at mdio1:6 (read-only use), test ModemManager (E6b)
CONFIG_PACKAGE_mdio-tools=y
CONFIG_PACKAGE_modemmanager=y
CFG
make defconfig >>"$LOG" 2>&1
grep -E 'DEVICE_suncomm_o2|ROOTFS_INITRAMFS' .config | tee -a "$LOG"

log "download sources"
make -j4 download >>"$LOG" 2>&1 || { log "download had errors, retrying single-threaded"; make -j1 download V=s >>"$LOG" 2>&1; }
log "build (-j2)"
if make -j2 >>"$LOG" 2>&1; then
    log "BUILD OK"
else
    log "BUILD FAILED at -j2, re-running -j1 V=s to show the error"
    make -j1 V=s >>/out/build_error.log 2>&1 || log "BUILD FAILED (see build_error.log)"
fi
ls -la bin/targets/qualcommax/ipq50xx/ 2>/dev/null | tee -a "$LOG" || true
mkdir -p /out/images && cp -a bin/targets/qualcommax/ipq50xx/*suncomm* /out/images/ 2>/dev/null || true
log "done"

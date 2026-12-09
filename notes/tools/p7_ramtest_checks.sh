#!/bin/sh
# P7: READ-ONLY checks on the RAM-booted OpenWrt test image (network RAM boot, no UART).
# Run on the router over SSH (root@192.168.1.1, or via the test Wi-Fi "Suncomm-TEST"):
#   ssh root@192.168.1.1 'sh -s' < notes/tools/p7_ramtest_checks.sh > recon/ramtest/p7_<part>.txt
# or one part only:  ... 'sh -s' -- switch < notes/tools/p7_ramtest_checks.sh
# Nothing here writes flash (all partitions are read-only in the test DTS anyway) or changes the modem.
PART=${1:-all}
s() { echo; echo "=== $*"; }
run() { [ "$PART" = all ] || [ "$PART" = "$1" ]; }

if run base; then
	s "base: version, uptime, memory, boot command line"
	cat /etc/openwrt_release | grep -E 'DESCRIPTION|TARGET'; uname -a; uptime; free
	cat /proc/cmdline; echo; cat /proc/device-tree/model; echo
	s "flash: every partition must be read-only (flags without 0x400 = MTD_WRITEABLE)"
	cat /proc/mtd; for m in /sys/class/mtd/mtd[0-9]*; do [ -f $m/flags ] && printf '%s %s %s\n' "$(basename $m)" "$(cat $m/name)" "$(cat $m/flags)"; done
	s "kernel warnings/errors"; dmesg | grep -iE 'error|fail|warn|oops|bug|timeout' | head -60
fi
if run switch; then
	s "switch (E3/E3c/E4): rtl8365mb probe, ports, MACs"
	dmesg | grep -iE 'rtl8365|realtek|dsa|qca-nss|ipq5018|uniphy|sgmii|hsgmii|2500' | head -60
	ip -br link; ip -br addr
	for p in lan1 lan2 wan; do s "ethtool $p"; ethtool $p 2>&1 | grep -E 'Speed|Duplex|Link detected|Port'; done
	cat /sys/class/net/br-lan/address 2>/dev/null
fi
if run wan; then
	s "WAN PHY (D16): scan mdio buses read-only for the RTL8221B (ID 001c c849)"
	mdio 2>&1 | head
	for b in $(mdio 2>/dev/null | awk 'NR>1{print $1}'); do echo "-- bus $b"; mdio "$b" 2>&1 | head -40; done
fi
if run modem; then
	s "modem (E6/E6b): PCIe, MHI, wwan, ModemManager"
	lspci 2>/dev/null || cat /sys/bus/pci/devices/*/uevent
	dmesg | grep -iE 'mhi|wwan|mbim|quectel|17cb' | head -40
	ls -la /dev/wwan* 2>&1
	mmcli -L 2>&1; mmcli -m any 2>&1 | head -60
	mmcli -m any --command='AT+QNWPREFCFG="mode_pref"' 2>&1   # read-only query: must still say NR5G (5G-only lock)
fi
if run wifi; then
	s "WiFi (E7/E7b): ath11k, caldata, radios, test AP"
	dmesg | grep -iE 'ath11k|cnss|qcn|calib|board' | head -60
	iw dev 2>&1; iw reg get 2>&1 | head -20; iwinfo 2>&1 | head -40
	logread 2>/dev/null | grep -iE 'hostapd|wpa' | tail -15
fi
if run leds; then
	s "LEDs/buttons (E8): names, triggers, gpio-keys"
	for l in /sys/class/leds/*; do printf '%s: %s\n' "$(basename $l)" "$(sed -n 's/.*\[\(.*\)\].*/\1/p' $l/trigger)"; done
	cat /proc/bus/input/devices 2>/dev/null | grep -A4 -i keys
fi
if run thermal; then
	s "temperature + CPU (E9/E10)"
	for t in /sys/class/thermal/thermal_zone*; do printf '%s %s %s\n' "$(basename $t)" "$(cat $t/type)" "$(cat $t/temp)"; done
	cat /sys/devices/system/cpu/cpu*/cpufreq/scaling_cur_freq 2>/dev/null
fi

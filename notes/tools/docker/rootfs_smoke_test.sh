#!/bin/sh
# S2: smoke test of OUR built OpenWrt root filesystem (final-image test build) under arm64 emulation.
# Runs on the PC (Git Bash). Nothing touches the router.
#  1. unpack sysupgrade.bin -> squashfs -> rootfs tar           (alpine container)
#  2. docker import as an arm64 image + a preinit hook that fakes the board name "suncomm,o2"
#     (no device tree inside Docker; the real router gets it from the DTS compatible)
#  3. boot it with procd (/sbin/init) and check board.json, network config, uci-defaults, services, LuCI
set -u
export MSYS_NO_PATHCONV=1   # Git Bash must not rewrite /sbin/init etc.
P=/f/p-suncomm; O=$P/recon/software_checks/s2_rootfs; mkdir -p $O
IMG=$(ls $P/recon/openwrt_build_main/images_final_test/*squashfs-sysupgrade.bin)
echo "image: $IMG" > $O/result.txt
sha256sum "$IMG" | cut -c1-16 >> $O/result.txt

MSYS_NO_PATHCONV=1 docker run --rm -v "$(dirname $IMG | sed 's#^/f#F:#'):/img:ro" -v "F:/p-suncomm/recon/software_checks/s2_rootfs:/out" alpine:latest sh -c '
  apk add -q squashfs-tools >/dev/null
  cd /tmp && tar -xf /img/$(basename '"$IMG"') sysupgrade-suncomm_o2/root
  unsquashfs -q -d /tmp/r sysupgrade-suncomm_o2/root >/dev/null
  # preinit hook: runs after 02_sysinfo, sets the board name like the real DTS would
  cat > /tmp/r/lib/preinit/99_test_fake_board <<EOF
fake_board() { mkdir -p /tmp/sysinfo; echo "suncomm,o2" > /tmp/sysinfo/board_name; echo "Suncomm O2 Pro" > /tmp/sysinfo/model; }
boot_hook_add preinit_main fake_board
EOF
  tar -C /tmp/r -cf /out/rootfs.tar .
  ls -l /out/rootfs.tar'
docker rm -f suncomm-rootfs-test >/dev/null 2>&1
docker rmi -f suncomm-o2-rootfs:test >/dev/null 2>&1
docker import --platform linux/arm64 F:/p-suncomm/recon/software_checks/s2_rootfs/rootfs.tar suncomm-o2-rootfs:test >/dev/null
docker run -d --name suncomm-rootfs-test --platform linux/arm64 --memory 512m --cap-add NET_ADMIN --cap-add NET_RAW \
  --tmpfs /tmp:exec suncomm-o2-rootfs:test /sbin/init >/dev/null
echo "booting (emulated arm64, slow) ..." >> $O/result.txt
i=0; until docker exec suncomm-rootfs-test sh -c 'pidof dnsmasq uhttpd >/dev/null' 2>/dev/null || [ $i -ge 240 ]; do sleep 5; i=$((i+5)); done
echo "services after ${i}s" >> $O/result.txt
sleep 30
X() { echo "### $*" >> $O/result.txt; docker exec suncomm-rootfs-test sh -c "$*" >> $O/result.txt 2>&1; echo >> $O/result.txt; }
X 'cat /tmp/sysinfo/board_name; cat /etc/openwrt_release | grep -E "DESCRIPTION|TARGET"'
X 'jsonfilter -i /etc/board.json -e "@.network.lan.ports" -e "@.network.wan.device" -e "@.network.wan.ports" -e "@.model.id"'
X 'uci show network | grep -E "device|ports|proto|ipaddr|ip6assign|packet_steering|allowedmode"'
X 'ls /etc/uci-defaults/ 2>&1 | head; echo "(empty = all uci-defaults ran OK and were deleted)"'
X 'uci show system | grep -E "hostname|zonename"; uci show wireless 2>&1 | head -3'
X 'ls /etc/nftables.d/ /etc/rc.button/ /etc/init.d/ | tr "\n" " "'
X 'ps w | grep -vE "\[|ps w|grep" | sed -n "2,60p"'
X 'for b in tailscaled ModemManager mmcli uqmi umbim mdio odhcpd dnsmasq uhttpd nft; do printf "%s: " $b; command -v $b >/dev/null && echo present || echo MISSING; done'
X 'tailscale version 2>&1 | head -1; mmcli --version 2>&1 | head -1'
X 'wget -q -O - http://127.0.0.1/cgi-bin/luci 2>&1 | grep -o "<title>[^<]*</title>" | head -1 || echo "luci: no page"'
X 'nft list ruleset 2>&1 | grep -c . ; nft list chain inet fw4 suncomm_ttl 2>&1 | head -6'
X 'logread 2>/dev/null | grep -iE "error|fail|crash|segfault" | grep -viE "wifi|wpa|hostapd|modem|mhi|wwan|regdb" | head -25'
docker stop suncomm-rootfs-test >/dev/null 2>&1; docker rm suncomm-rootfs-test >/dev/null 2>&1
echo "done" >> $O/result.txt

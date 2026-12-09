# ---- RUN 9 (N4_PLAN=r9, 2026-12-01): software replacements for "physical" items. Sourced by n4auto.sh after
# "checkpoint extras"; ends with its own final checkpoint + reboot, so the run-6/8 sequence does not run.
#   R9a  final-image style 5G link: netifd wwan = proto modemmanager (apn yes, ipv4v6, allowedmode 5g = current
#        modem value) + IPv6 method 1 (carrier /64 on the LAN, odhcpd server) from final-image/ipv6.md
#   R9b  virtual LAN client: network namespace + veth on br-lan; DHCPv4 + SLAAC like a phone; ping/HTTP via 5G;
#        tcpdump on the 5G netdev: forwarded TTL / hop limit (client sends 100 -> 99 without our rule, 64 with it)
#   R9c  loopback: WAN RTL8221B PCS loopback (C45 3.0 bit 14) and LAN PHY BMCR loopback (C22 0 bit 14), traffic
#        counters before/after; registers restored right after (and every chip is reset on the next boot)
#   R9d  Wi-Fi neighbour scan via a temporary managed interface per radio (counts per channel only, no SSIDs)
#   R9e  buttons: GPIO 23/29/38 idle levels + gpio-keys driver bound (pressing needs the owner)
R9S=run9_summary.txt
# run 9b: BusyBox `timeout` runs its own `ip` applet for a bare "ip" (no netns) -> always use the full ip by path
IPT=/usr/libexec/ip-tiny; [ -x $IPT ] || IPT=/sbin/ip
r9() { echo "$(cut -d' ' -f1 /proc/uptime) $*" >> $D/$R9S; logger -t n4auto "r9: $*"; }

run9_buttons() {
	O=r9_buttons.txt
	tm 10 $O sh -c "grep -E 'gpio(23|29|38) ' /sys/kernel/debug/gpio"
	tm 10 $O sh -c 'ls -l /sys/bus/platform/drivers/ | grep -i key; ls /sys/bus/platform/drivers/gpio-keys* 2>/dev/null'
	tm 10 $O sh -c 'grep -iE "key|button" /proc/interrupts'
	r9 "R9e: buttons idle: $(grep -E 'gpio(23|29|38) ' /sys/kernel/debug/gpio 2>/dev/null | awk '{printf "%s=%s(%s) ", $1, $4, $3}') driver=$(ls /sys/bus/platform/drivers 2>/dev/null | grep -c -i gpio-keys)"
	checkpoint r9_buttons
}

cnt() { echo "rx=$(cat /sys/class/net/$1/statistics/rx_packets 2>/dev/null) tx=$(cat /sys/class/net/$1/statistics/tx_packets 2>/dev/null) carrier=$(cat /sys/class/net/$1/carrier 2>/dev/null)"; }
hexor() { printf '0x%04x' $(( $1 | $2 )); }

run9_loop() {
	O=r9_loop.txt
	have 150 "R9c loopback" || return
	tm 10 $O sh -c 'mdio 2>&1 | head -20'
	# --- WAN: RTL8221B at 90000.mdio-1 address 6, PCS control (MMD 3, reg 0), bit 14 = loopback
	WB=90000.mdio-1; WA=6
	WO=mmd; V=$(mdio $WB mmd $WA:3 raw 0 2>/dev/null | grep -oE '0x[0-9a-fA-F]+' | head -1)
	[ -n "$V" ] || { WO=mmd-c22; V=$(mdio $WB mmd-c22 $WA:3 raw 0 2>/dev/null | grep -oE '0x[0-9a-fA-F]+' | head -1); }
	echo "### WAN access method: $WO" >> $D/$O
	echo "### WAN PCS ctrl before: $V" >> $D/$O
	if [ -n "$V" ]; then
		$IPT addr add 10.99.7.1/24 dev wan 2>/dev/null; $IPT link set wan up
		B0=$(cnt wan); sleep 10; B1=$(cnt wan)
		echo "### wan idle 10 s: $B0 -> $B1" >> $D/$O
		mdio $WB $WO $WA:3 raw 0 $(hexor $V 0x4000) >> $D/$O 2>&1; sleep 3
		echo "### WAN PCS ctrl in loopback: $(mdio $WB $WO $WA:3 raw 0 2>&1)" >> $D/$O
		L0=$(cnt wan); timeout 15 ping -c 6 -W 1 -I wan 10.99.7.2 >> $D/$O 2>&1; sleep 2; L1=$(cnt wan)   # ARP requests out of wan
		echo "### wan with loopback + ping (ARP) 6 s: $L0 -> $L1" >> $D/$O
		timeout 10 ethtool -S wan >> $D/$O 2>&1
		mdio $WB $WO $WA:3 raw 0 $V >> $D/$O 2>&1
		echo "### WAN PCS ctrl restored: $(mdio $WB $WO $WA:3 raw 0 2>&1)" >> $D/$O
		$IPT addr del 10.99.7.1/24 dev wan 2>/dev/null
		r9 "R9c: WAN idle 10 s: $B0 -> $B1 | loopback + ping: $L0 -> $L1"
	else r9 "R9c: WAN PCS register not readable (mdio C45 syntax?) - skipped"; fi
	# --- LAN: switch-internal PHYs on 90000.mdio-1:1d:user_mii (lan2 = 0, lan1 = 1), BMCR bit 14 = loopback
	LB=90000.mdio-1:1d:user_mii
	for p in 1:lan1 0:lan2; do
		a=${p%%:*}; n=${p#*:}
		V=$(mdio $LB phy $a raw 0 2>/dev/null | grep -oE '0x[0-9a-fA-F]+' | head -1)
		echo "### $n BMCR before: $V" >> $D/$O
		[ -n "$V" ] || { r9 "R9c: $n BMCR not readable - skipped"; continue; }
		B0=$(cnt $n); timeout 15 ping -c 6 -W 1 192.168.1.251 >/dev/null 2>&1; sleep 2; B1=$(cnt $n)
		echo "### $n WITHOUT loopback + ping (ARP): $B0 -> $B1" >> $D/$O
		mdio $LB phy $a raw 0 $(hexor $V 0x4000) >> $D/$O 2>&1; sleep 6
		L0=$(cnt $n); timeout 15 ping -c 6 -W 1 192.168.1.250 >> $D/$O 2>&1; sleep 2; L1=$(cnt $n)   # ARP requests flood br-lan ports
		echo "### $n with loopback + ping (ARP) on br-lan: $L0 -> $L1" >> $D/$O
		timeout 10 ethtool -S $n >> $D/$O 2>&1
		mdio $LB phy $a raw 0 $V >> $D/$O 2>&1
		echo "### $n BMCR restored: $(mdio $LB phy $a raw 0 2>&1)" >> $D/$O
		r9 "R9c: $n without loopback: $B0 -> $B1 | with loopback: $L0 -> $L1"
	done
	checkpoint r9_loop
}

run9_scan() {
	O=r9_scan.txt
	have 120 "R9d scan" || return
	for ph in phy0 phy1; do
		[ -d /sys/class/ieee80211/$ph ] || continue
		IF=$(iw dev 2>/dev/null | awk -v p="phy#${ph#phy}" '$1==p{f=1;next} /^phy#/{f=0} f&&/Interface/{print $2; exit}')
		[ -n "$IF" ] || { r9 "R9d: $ph no interface"; continue; }
		timeout 40 iw dev $IF scan ap-force > /tmp/r9_scan.$ph 2>> $D/$O
		N=$(grep -c '^BSS ' /tmp/r9_scan.$ph)
		{ echo "### $ph ($IF, ap-force): $N networks; per frequency: count / strongest dBm"
		  awk '/^BSS /{if(fq!="")print fq, s; fq=""; s=""} /^\tfreq:/{fq=$2} /^\tsignal:/{s=$2} END{if(fq!="")print fq, s}' /tmp/r9_scan.$ph | \
		    awk '{c[$1]++; if(!($1 in m)||$2>m[$1])m[$1]=$2} END{for(f in c)print f, c[f], m[f]}' | sort -n; } >> $D/$O
		rm -f /tmp/r9_scan.$ph
		r9 "R9d: $ph scan via $IF: $N networks"
	done
	checkpoint r9_scan
}

WWAN_L3=""
run9_wwan() {
	O=r9_wwan.txt
	have 260 "R9a wwan" || return 1
	i=0; while [ $i -lt 90 ]; do mmcli -L 2>/dev/null | grep -q '/Modem/' && break; sleep 5; i=$((i + 5)); done
	timeout 15 mmcli -m any -K > /tmp/r9_m.kv 2>&1
	DEV=$(kv modem.generic.device /tmp/r9_m.kv)
	r9 "R9a: modem device=$DEV (waited $i s); modes before: $(mmcli -m any 2>/dev/null | grep -o 'current: allowed: [^;]*; preferred: [a-z]*' | head -1)"
	[ -n "$DEV" ] || { r9 "R9a: no modem - skipped"; return 1; }
	uci set network.wwan=interface
	uci set network.wwan.proto='modemmanager'; uci set network.wwan.device="$DEV"
	uci set network.wwan.apn='yes'; uci set network.wwan.iptype='ipv4v6'; uci set network.wwan.allowedmode='5g'
	uci set network.wwan.metric='10'
	Z=$(uci show firewall | sed -n "s/^firewall\.\(@zone\[[0-9]*\]\)\.name='wan'$/\1/p" | head -1)
	[ -n "$Z" ] && uci add_list firewall.$Z.network='wwan'
	# IPv6 method 1 (final-image/ipv6.md)
	uci set network.lan.ip6assign='64'; uci set network.lan.ip6ifaceid='::1'
	uci set dhcp.lan.ra='server'; uci set dhcp.lan.dhcpv6='server'; uci set dhcp.lan.ra_flags='other-config'; uci set dhcp.lan.ndp='disabled'
	uci -q delete dhcp.wwan
	uci commit network; uci commit firewall; uci commit dhcp
	tm 40 $O /etc/init.d/network reload; sleep 3
	tm 20 $O /etc/init.d/odhcpd restart
	i=0; while [ $i -lt 150 ]; do
		for ifc in wwan wwan_4 wwan_6; do [ "$(ifstatus $ifc 2>/dev/null | jsonfilter -e '@.up')" = true ] && break 2; done
		sleep 5; i=$((i + 5))
	done
	sleep 10
	tm 30 $O fw4 reload
	{ echo "### ntpd (run 9c: HTTPS needs the clock)"; timeout 20 ntpd -q -n -p 162.159.200.1 -p 216.239.35.0; date; } >> $D/$O 2>&1
	for ifc in wwan wwan_4 wwan_6; do tm 10 $O ifstatus $ifc; done
	WWAN_L3=$(for ifc in wwan wwan_4 wwan_6; do ifstatus $ifc 2>/dev/null | jsonfilter -e '@.l3_device'; done | grep -v '^$' | head -1)
	PFX=$(for ifc in wwan wwan_6 wwan_4; do ifstatus $ifc 2>/dev/null | jsonfilter -e '@["ipv6-prefix"][0].mask'; done | grep -v '^$' | head -1)
	tm 10 $O ip -6 addr show dev br-lan; tm 10 $O ip -6 route; tm 10 $O ip -4 route; tm 10 $O ip -4 addr
	tm 10 $O sh -c 'nft list ruleset | grep -B2 -A6 suncomm'
	tm 15 $O mmcli -m any
	r9 "R9a: wwan up after $i s, l3=$WWAN_L3, ipv6-prefix ${PFX:+/$PFX}${PFX:-none}, br-lan global v6: $(ip -6 addr show dev br-lan scope global 2>/dev/null | grep -c inet6); modes after: $(mmcli -m any 2>/dev/null | grep -o 'current: allowed: [^;]*; preferred: [a-z]*' | head -1)"
	checkpoint r9_wwan
	[ -n "$WWAN_L3" ]
}

run9_client() {
	O=r9_client.txt
	have 220 "R9b client" || return
	N="$IPT netns exec c1"
	echo "### ip tool: $IPT" >> $D/$O
	$IPT netns add c1 && $IPT link add vc0 type veth peer name vc1 && $IPT link set vc0 netns c1 && \
	$IPT link set vc1 master br-lan && $IPT link set vc1 up || { r9 "R9b: netns/veth setup failed"; tm 5 $O sh -c 'ls /lib/modules/*/ | grep -i veth; lsmod | grep veth'; return; }
	mkdir -p /etc/netns/c1; echo 'nameserver 192.168.1.1' > /etc/netns/c1/resolv.conf   # ip netns exec bind-mounts it
	$N $IPT link set lo up; $N sh -c 'echo 0 > /proc/sys/net/ipv6/conf/vc0/disable_ipv6; echo 0 > /proc/sys/net/ipv6/conf/vc0/addr_gen_mode; echo 1 > /proc/sys/net/ipv6/conf/vc0/autoconf; echo 2 > /proc/sys/net/ipv6/conf/vc0/accept_ra; echo 100 > /proc/sys/net/ipv4/ip_default_ttl; echo 100 > /proc/sys/net/ipv6/conf/all/hop_limit; echo 100 > /proc/sys/net/ipv6/conf/vc0/hop_limit'
	$N $IPT link set vc0 up
	cat > /tmp/r9_dhcp.sh <<'EOS'
#!/bin/sh
[ "$1" = bound ] || [ "$1" = renew ] || exit 0
ip addr flush dev $interface; ip addr add $ip/${mask:-24} dev $interface
for r in $router; do ip route replace default via $r dev $interface; break; done
EOS
	chmod 755 /tmp/r9_dhcp.sh
	tm 30 $O $N udhcpc -i vc0 -n -q -t 6 -s /tmp/r9_dhcp.sh
	i=0; while [ $i -lt 30 ]; do $N $IPT -6 addr show dev vc0 scope global 2>/dev/null | grep -v tentative | grep -q inet6 && break; sleep 2; i=$((i + 2)); done
	echo "### global IPv6 after $i s" >> $D/$O
	tm 5 $O $N sh -c "cat /proc/sys/net/ipv6/conf/vc0/autoconf /proc/sys/net/ipv6/conf/vc0/addr_gen_mode /proc/sys/net/ipv6/conf/vc0/accept_ra /proc/sys/net/ipv6/conf/vc0/disable_ipv6"
	tm 10 $O $N $IPT addr; tm 10 $O $N $IPT route; tm 10 $O $N $IPT -6 route
	A4=$($N $IPT -4 addr show dev vc0 | awk '/inet /{print $2}' | head -1)
	A6=$($N $IPT -6 addr show dev vc0 scope global | awk '/inet6/{print $2}' | grep -v '^f[cd]' | head -1)   # carrier address, not the ULA
	U6=$($N $IPT -6 addr show dev vc0 scope global | awk '/inet6/{print $2}' | grep '^f[cd]' | head -1)
	r9 "R9b: client IPv4 ${A4:-none}, IPv6 carrier ${A6:+yes /${A6#*/}}${A6:+}$([ -z "$A6" ] && echo none), ULA ${U6:+yes}$([ -z "$U6" ] && echo none)"
	tm 20 $O $N ping -c 3 -W 3 9.9.9.9; P4=$?
	tm 20 $O $N sh -c 'ping -6 -c 3 -W 3 2606:4700:4700::1111 2>/dev/null || ping6 -c 3 -W 3 2606:4700:4700::1111'; P6=$?
	tm 20 $O $N uclient-fetch -4 -O /dev/null http://1.1.1.1/; H4=$?
	tm 20 $O $N uclient-fetch -6 -O /dev/null 'http://[2606:4700:4700::1111]/'; H6=$?
	r9 "R9b: client ping v4 rc=$P4 v6 rc=$P6 | http v4 rc=$H4 v6 rc=$H6"
	if [ -n "$WWAN_L3" ] && command -v tcpdump >/dev/null; then
		timeout 25 tcpdump -ni "$WWAN_L3" -c 3 -v 'tcp and dst host 1.1.1.1' > /tmp/r9_t4.txt 2>&1 & TP=$!
		sleep 2; $N uclient-fetch -4 -O /dev/null http://1.1.1.1/ >/dev/null 2>&1; sleep 3; kill $TP 2>/dev/null; wait $TP 2>/dev/null
		timeout 25 tcpdump -ni "$WWAN_L3" -c 4 -v 'ip6 and tcp and dst host 2606:4700:4700::1111' > /tmp/r9_t6.txt 2>&1 & TP=$!
		sleep 2; $N uclient-fetch -6 -O /dev/null 'http://[2606:4700:4700::1111]/' >/dev/null 2>&1; sleep 3; kill $TP 2>/dev/null; wait $TP 2>/dev/null
		{ echo "### tcpdump v4"; cat /tmp/r9_t4.txt; echo "### tcpdump v6"; cat /tmp/r9_t6.txt; } | mask >> $D/$O
		T4=$(grep -oE 'ttl [0-9]+' /tmp/r9_t4.txt | sort | uniq -c | tr '\n' ' ')
		T6=$(grep -oE 'hlim [0-9]+' /tmp/r9_t6.txt | sort | uniq -c | tr '\n' ' ')
		r9 "R9b: forwarded TCP on $WWAN_L3 (client sends TTL/HL 100; rule -> 64, none -> 99; ICMP is excluded like stock): IPv4 [$T4] IPv6 [$T6]"
	else r9 "R9b: TTL capture skipped (l3='$WWAN_L3', tcpdump $(command -v tcpdump >/dev/null && echo yes || echo no))"; fi
	run9_offload
	$IPT netns del c1 2>/dev/null; $IPT link del vc1 2>/dev/null; rm -rf /etc/netns/c1
	checkpoint r9_client
}

cpu_busy() { awk '/^cpu /{print $2+$3+$4+$6+$7+$8, $2+$3+$4+$5+$6+$7+$8}' /proc/stat; }
dl4() {   # dl4 <label>: 4 parallel 10 MB HTTPS downloads from the client namespace; Mbit/s + CPU busy %
	a=$(upt); c0=$(cpu_busy); P=""
	for k in 1 2 3 4; do ( timeout 60 $N uclient-fetch -q -O - https://proof.ovh.net/files/10Mb.dat 2>/dev/null | wc -c > /tmp/r9_dl.$k ) & P="$P $!"; done
	sleep 6; OFF=$(grep -c OFFLOAD /proc/net/nf_conntrack 2>/dev/null)
	wait $P; b=$(upt); c1=$(cpu_busy)
	n=0; for k in 1 2 3 4; do n=$((n + $(cat /tmp/r9_dl.$k 2>/dev/null || echo 0))); rm -f /tmp/r9_dl.$k; done
	echo "$c0 $c1" | awk -v a="$a" -v b="$b" -v n="$n" -v l="$1" -v off="$OFF" '{ db=$3-$1; dt=$4-$2; d=b-a;
		printf "%s: bytes=%d secs=%.2f mbit_s=%.1f cpu_busy=%.0f%% offloaded_conns=%s", l, n, d, (d>0?n*8/d/1e6:0), (dt>0?100*db/dt:0), off }'
}
run9_offload() {
	O=r9_offload.txt
	have 200 "R9f flow offloading" || return
	r9 "R9f: $(dl4 'no offload')"
	uci set firewall.@defaults[0].flow_offloading='1'; uci commit firewall
	tm 30 $O fw4 reload; sleep 3
	tm 10 $O nft list flowtables
	r9 "R9f: $(dl4 'sw flow offload')"
	tm 10 $O sh -c 'grep -c OFFLOAD /proc/net/nf_conntrack; nft list flowtables'
}

run9_main() {
	log "run 9 start (elapsed $(el) s)"
	r9 "run 9 start: elapsed $(el) s"
	if [ "${N4_R9C:-0}" != 1 ]; then run9_buttons; run9_loop; run9_scan; fi   # 9c: proven in 9/9b
	run9_wwan && run9_client
	r9 "run 9 end: elapsed $(el) s"
	checkpoint final
	sync; logger -t n4auto "rebooting"; reboot; sleep 60; reboot -f
}

# ---- RUN 10 (N4_PLAN=r10, 2026-12-01): same-hour speed twin of stock (notes/tools/stock_speed4.sh) + WireGuard (O15)
run10_speed() {
	have 120 "R10 speed" || return
	for run in 1 2; do
		a=$(upt); c0=$(cpu_busy); P=""
		for k in 1 2 3 4; do ( timeout 60 uclient-fetch -4 -q -O - https://proof.ovh.net/files/10Mb.dat 2>/dev/null | wc -c > /tmp/r10.$k ) & P="$P $!"; done
		wait $P; b=$(upt); c1=$(cpu_busy)
		n=0; for k in 1 2 3 4; do n=$((n + $(cat /tmp/r10.$k 2>/dev/null || echo 0))); rm -f /tmp/r10.$k; done
		r9 "R10: $(echo "$c0 $c1" | awk -v a="$a" -v b="$b" -v n="$n" -v r="$run" '{ db=$3-$1; dt=$4-$2; d=b-a;
			printf "openwrt run %s: streams=4 bytes=%d secs=%.2f mbit_s=%.1f cpu_busy=%.0f%%", r, n, d, (d>0?n*8/d/1e6:0), (dt>0?100*db/dt:0) }')"
		sleep 5
	done
	checkpoint r10_speed
}
run10_wg() {
	O=r10_wg.txt
	have 150 "R10 WireGuard" || return
	command -v wg >/dev/null && command -v iperf3 >/dev/null || { r9 "R10: wg or iperf3 missing"; return; }
	N="$IPT netns exec w1"
	$IPT netns add w1 && $IPT link add wa type veth peer name wb && $IPT link set wb netns w1 || { r9 "R10: netns failed"; return; }
	$IPT addr add 10.201.0.1/30 dev wa; $IPT link set wa up; $N $IPT addr add 10.201.0.2/30 dev wb; $N $IPT link set wb up; $N $IPT link set lo up
	K1=$(wg genkey); K2=$(wg genkey); P1=$(echo "$K1" | wg pubkey); P2=$(echo "$K2" | wg pubkey)
	echo "$K1" > /tmp/r10_k1; echo "$K2" > /tmp/r10_k2; chmod 600 /tmp/r10_k1 /tmp/r10_k2
	$IPT link add wg0 type wireguard && wg set wg0 private-key /tmp/r10_k1 listen-port 51820 peer "$P2" allowed-ips 10.202.0.2/32 endpoint 10.201.0.2:51821
	$IPT addr add 10.202.0.1/30 dev wg0; $IPT link set wg0 up
	$N $IPT link add wg1 type wireguard && $N wg set wg1 private-key /tmp/r10_k2 listen-port 51821 peer "$P1" allowed-ips 10.202.0.1/32 endpoint 10.201.0.1:51820
	$N $IPT addr add 10.202.0.2/30 dev wg1; $N $IPT link set wg1 up
	rm -f /tmp/r10_k1 /tmp/r10_k2; K1=""; K2=""
	$N iperf3 -s -D -1 >/dev/null 2>&1; sleep 1
	tm 30 $O iperf3 -c 10.201.0.2 -t 8 -f m; PL=$(grep -E 'receiver' $D/$O | tail -1 | awk '{print $(NF-2)}')
	$N iperf3 -s -D -1 >/dev/null 2>&1; sleep 1
	c0=$(cpu_busy); tm 30 $O iperf3 -c 10.202.0.2 -t 8 -f m; c1=$(cpu_busy)
	WG=$(grep -E 'receiver' $D/$O | tail -1 | awk '{print $(NF-2)}')
	CB=$(echo "$c0 $c1" | awk '{db=$3-$1; dt=$4-$2; printf "%.0f", (dt>0?100*db/dt:0)}')
	tm 10 $O wg show all transfer
	r9 "R10: iperf3 plain veth ${PL:-?} Mbit/s | through WireGuard (kernel, ChaCha20-Poly1305, both ends on this CPU) ${WG:-?} Mbit/s, CPU busy ${CB}%"
	$IPT link del wg0 2>/dev/null; $IPT netns del w1 2>/dev/null; $IPT link del wa 2>/dev/null
	checkpoint r10_wg
}
run10_main() {
	log "run 10 start (elapsed $(el) s)"; r9 "run 10 start: elapsed $(el) s"
	run9_wwan
	run10_speed
	run10_wg
	r9 "run 10 end: elapsed $(el) s"
	checkpoint final
	sync; logger -t n4auto "rebooting"; reboot; sleep 60; reboot -f
}

# ---- RUN 11 (N4_PLAN=r11, 2026-12-01): T15 - why did `fw_setenv fb_count 0` not take effect on installed OpenWrt?
# APPSBLENV (writable in the ramtest2 DTS) holds the one-shot block now (valid CRC). Try fw_setenv with 3 configs,
# capture stderr/rc, read back with fw_printenv AND with a raw read of the partition. The block is replaced by zeros
# from stock afterwards anyway (normal clean-up).
run11_env() {
	O=r11_env.txt
	M=$(grep '"0:APPSBLENV"' /proc/mtd | cut -d: -f1)
	{ echo "### mtd: $M  flags=$(cat /sys/class/mtd/$M/flags) size=$(cat /sys/class/mtd/$M/size) erasesize=$(cat /sys/class/mtd/$M/erasesize) writesize=$(cat /sys/class/mtd/$M/writesize)"
	  ls -l /usr/sbin/fw_printenv /usr/sbin/fw_setenv 2>&1; readlink -f /usr/sbin/fw_setenv
	  opkg list-installed 2>/dev/null | grep -iE 'uboot-envtools|libubootenv'; ls /usr/lib/libubootenv* 2>/dev/null
	  dmesg | grep -iE 'spi-nor|spi_nor|nor.*lock|gd25|m25p' | head
	  echo "### md5 before: $(md5sum < /dev/$M | cut -d' ' -f1)"; } >> $D/$O 2>&1
	n=0
	for cfg in "/dev/$M 0x0 0x10000 0x1000 16" "/dev/$M 0x0 0x10000 0x1000" "/dev/$M 0x0 0x10000 0x10000"; do
		n=$((n + 1)); echo "$cfg" > /etc/fw_env.config
		{ echo "### config $n: $cfg"
		  echo "--- fw_printenv rb_armed:"; fw_printenv rb_armed 2>&1; echo "rc=$?"
		  echo "--- fw_setenv r11_t$n yes:"; fw_setenv r11_t$n yes 2>&1; echo "rc=$?"
		  echo "--- read back:"; fw_printenv r11_t$n 2>&1; echo "rc=$?"
		  echo "--- raw: $(grep -a -c "r11_t$n=yes" /dev/$M 2>/dev/null) hit(s) in /dev/$M; md5 $(md5sum < /dev/$M | cut -d' ' -f1)"; } >> $D/$O 2>&1
		r9 "R11 config $n ($cfg): fw_setenv rc=$(fw_printenv -n r11_t$n >/dev/null 2>&1; echo $?) read-back '$(fw_printenv -n r11_t$n 2>/dev/null)' raw=$(grep -a -c "r11_t$n=yes" /dev/$M 2>/dev/null)"
	done
	checkpoint r11_env
}
run11_main() {
	log "run 11 start (elapsed $(el) s)"; r9 "run 11 start: elapsed $(el) s"
	run11_env
	r9 "run 11 end: elapsed $(el) s"
	checkpoint final
	sync; logger -t n4auto "rebooting"; reboot; sleep 60; reboot -f
}

# ---- RUN 12 (N4_PLAN=r12, 2026-12-01): T14 speed tuning (per-core CPU) + button-press window for the owner
pcore() { awk '/^cpu[01] /{printf "%d %d ", $2+$3+$4+$6+$7+$8, $2+$3+$4+$5+$6+$7+$8}' /proc/stat; }
speed4() {   # speed4 <label>: 4 x 10 MB HTTPS from the router (same as notes/tools/stock_speed4.sh), Mbit/s + CPU per core
	a=$(upt); p0=$(pcore); P=""
	for k in 1 2 3 4; do ( timeout 60 uclient-fetch -4 -q -O - https://proof.ovh.net/files/10Mb.dat 2>/dev/null | wc -c > /tmp/r12.$k ) & P="$P $!"; done
	wait $P; b=$(upt); p1=$(pcore)
	n=0; for k in 1 2 3 4; do n=$((n + $(cat /tmp/r12.$k 2>/dev/null || echo 0))); rm -f /tmp/r12.$k; done
	r9 "R12 $1: $(echo "$p0 $p1" | awk -v a="$a" -v b="$b" -v n="$n" '{ d=b-a;
		printf "bytes=%d secs=%.2f mbit_s=%.1f cpu0=%.0f%% cpu1=%.0f%%", n, d, (d>0?n*8/d/1e6:0), 100*($5-$1)/($6-$2), 100*($7-$3)/($8-$4) }')"
	sleep 3
}
run12_speed() {
	have 240 "R12 speed" || return
	{ echo "### irq affinity / rps before"; grep -iE 'mhi|pcie|wwan' /proc/interrupts; cat /sys/class/net/wwan0/queues/rx-0/rps_cpus 2>&1
	  sysctl net.ipv4.tcp_rmem net.core.rmem_max net.ipv4.tcp_congestion_control 2>&1; } >> $D/r12_speed.txt
	speed4 "base 1"; speed4 "base 2"
	echo 3 > /sys/class/net/wwan0/queues/rx-0/rps_cpus 2>>$D/r12_speed.txt
	r9 "R12: RPS on wwan0 rx-0 = $(cat /sys/class/net/wwan0/queues/rx-0/rps_cpus 2>/dev/null) (both cores)"
	speed4 "rps 1"; speed4 "rps 2"
	sysctl -w net.core.rmem_max=8388608 net.ipv4.tcp_rmem="4096 262144 8388608" >> $D/r12_speed.txt 2>&1
	speed4 "rps+tcp 1"; speed4 "rps+tcp 2"
	{ echo "### interrupts after"; grep -iE 'mhi|pcie|wwan' /proc/interrupts; } >> $D/r12_speed.txt
	checkpoint r12_speed
}
run12_buttons() {   # window for the owner: button presses + cables in LAN1 / LAN2 / WAN (until uptime N4_BTN_UNTIL)
	U=${N4_BTN_UNTIL:-900}; O=r12_ports.txt
	r9 "R12 window: open until uptime $U s (Reset = log only, MESH = log only, LIGHT = log + logo light; cables in LAN1/LAN2/WAN are logged)"
	LAST=""; WANDONE=0
	while [ "$(cut -d. -f1 /proc/uptime)" -lt "$U" ] && have 60 "R12 window"; do
		NOW=""
		for p in lan1 lan2 wan; do
			c=$(cat /sys/class/net/$p/carrier 2>/dev/null); sp=$(cat /sys/class/net/$p/speed 2>/dev/null); du=$(cat /sys/class/net/$p/duplex 2>/dev/null)
			NOW="$NOW $p=${c:-?}/${sp:-?}/${du:-?}"
		done
		if [ "$NOW" != "$LAST" ]; then
			echo "$(cut -d' ' -f1 /proc/uptime) links:$NOW" >> $D/$O
			r9 "R12 links:$NOW"
			LAST="$NOW"
		fi
		# WAN cable from the ASUS: OpenWrt's default "wan" interface asks for DHCP on it
		if [ "$WANDONE" = 0 ] && [ "$(cat /sys/class/net/wan/carrier 2>/dev/null)" = 1 ]; then
			sleep 8
			W4=$(ifstatus wan 2>/dev/null | jsonfilter -e '@["ipv4-address"][0].address' 2>/dev/null)
			if [ -n "$W4" ]; then
				P=$(ping -c 3 -W 3 -I wan 1.1.1.1 >/dev/null 2>&1 && echo OK || echo FAIL)
				{ echo "### wan up: $(ifstatus wan 2>/dev/null | jsonfilter -e '@.l3_device')"; ethtool wan 2>&1 | grep -E 'Speed|Duplex|Link'; } >> $D/$O 2>&1
				r9 "R12 WAN: DHCP address from the upstream router = yes (${W4%.*}.x), ping 1.1.1.1 via wan $P, link $(cat /sys/class/net/wan/speed 2>/dev/null) Mbit/s"
				WANDONE=1
			fi
		fi
		sleep 5
	done
	{ echo "### DHCP leases handed out on LAN"; cat /tmp/dhcp.leases 2>/dev/null | awk '{print $1, $3}' | sed -E 's/([0-9]+\.[0-9]+\.[0-9]+)\.[0-9]+/\1.x/'; } >> $D/$O
	r9 "R12 LAN DHCP leases: $(wc -l < /tmp/dhcp.leases 2>/dev/null)"
	cp $D/buttons.txt $D/r12_buttons.txt 2>/dev/null
	r9 "R12 buttons: $(grep -oE 'rc.button [A-Za-z0-9_]+ action=[a-z]+' $D/buttons.txt 2>/dev/null | sed 's/rc.button //' | sort | uniq -c | tr '\n' ' ')"
	checkpoint r12_buttons
}
run12_main() {
	log "run 12 start (elapsed $(el) s)"; r9 "run 12 start: elapsed $(el) s"
	run9_wwan && run12_speed
	run12_buttons
	r9 "run 12 end: elapsed $(el) s"
	checkpoint final
	sync; logger -t n4auto "rebooting"; reboot; sleep 60; reboot -f
}

# ---- RUN 13 (N4_PLAN=r13, 2026-12-01): WAN socket with the ASUS WAN port connected (run 12e: 0 DHCP requests).
# Read the RTL8221B (mdio1 address 6) state, then apply the host-side setup that Linux' realtek.c (rtl822xb_config_init)
# uses for a 2500base-x-only host: SERDES_OPTION mode 2500BASEX (= rate matching by pause frames) + its fixed register
# sequence, restart autoneg, and watch for frames / DHCP from the ASUS after each step. Volatile PHY registers only
# (the PHY is reset by GPIO 39 at the next boot).
WB=90000.mdio-1; WA=6
rd() { mdio $WB mmd $WA:$1 raw $2 2>/dev/null | grep -oE '0x[0-9a-fA-F]+' | head -1; }
wanstate() {   # wanstate <tag>: PHY registers + switch port 7 counters + bridge MACs + DHCP requests seen
	O=r13_wan.txt
	{ echo "### $1 @ $(cut -d' ' -f1 /proc/uptime)"
	  echo "C22 BMCR $(mdio $WB phy $WA raw 0 2>&1 | grep -oE '0x[0-9a-f]+' | head -1) BMSR $(mdio $WB phy $WA raw 1 2>&1 | grep -oE '0x[0-9a-f]+' | head -1)"
	  echo "PMA(1).1 $(rd 1 1)  AN(7).1 $(rd 7 1)  AN(7).0x21 $(rd 7 0x21)  PHYSR(31).0xa434 $(rd 31 0xa434)"
	  echo "VEND1(30): SERDES_OPTION 0x697a=$(rd 30 0x697a) 0x75f3=$(rd 30 0x75f3) 0x6a04=$(rd 30 0x6a04) 0x6f10=$(rd 30 0x6f10) 0x6f11=$(rd 30 0x6f11)"
	  ethtool -S wan 2>/dev/null | grep -E 'ifInOctets|ifInUcastPkts|ifInBroadcastPkts|ifInMulticastPkts|ifOutOctets|ifOutBroadcastPkts|rx_packets|tx_packets'
	  echo "bridge MACs on wan: $(bridge fdb show br br-lan 2>/dev/null | grep -c ' dev wan .*master')"
	  echo "dnsmasq DHCPDISCOVER so far: $(logread | grep -c DHCPDISCOVER)  leases: $(wc -l < /tmp/dhcp.leases 2>/dev/null)"; } >> $D/$O 2>&1
	x=$(rd 31 0xa434)
	r9 "R13 $1: PHYSR=$x (link $( [ -n "$x" ] && [ $(( x & 4 )) -ne 0 ] && echo up || echo down)) SERDES_OPTION=$(rd 30 0x697a) wan_in_octets=$(ethtool -S wan 2>/dev/null | awk '/ifInOctets/{print $2}') DHCPDISCOVER=$(logread | grep -c DHCPDISCOVER) leases=$(wc -l < /tmp/dhcp.leases 2>/dev/null)"
}
run13_main() {
	log "run 13 start (elapsed $(el) s)"; r9 "run 13 start: elapsed $(el) s"
	wanstate "before (as booted)"
	sleep 60; wanstate "before +60 s"
	# fix test: host side fixed 2500base-x with rate matching (realtek.c: has_2500 && !has_sgmii)
	{ echo "### fix: VEND1 0x75f3=0, 0x697a mode=2 (2500BASEX), 0x6a04=0x0503, 0x6f10=0xd455, 0x6f11=0x8020, AN restart"
	  v=$(rd 30 0x697a); [ -n "$v" ] && mdio $WB mmd $WA:30 raw 0x697a $(printf '0x%04x' $(( (v & ~0x3f) | 2 )))
	  mdio $WB mmd $WA:30 raw 0x75f3 0x0000
	  mdio $WB mmd $WA:30 raw 0x6a04 0x0503; mdio $WB mmd $WA:30 raw 0x6f10 0xd455; mdio $WB mmd $WA:30 raw 0x6f11 0x8020
	  b=$(rd 7 0); [ -n "$b" ] && mdio $WB mmd $WA:7 raw 0 $(printf '0x%04x' $(( b | 0x200 ))); } >> $D/r13_wan.txt 2>&1
	sleep 15; wanstate "after fix +15 s"
	i=0; while [ $i -lt 150 ] && have 60 "R13 wait"; do
		sleep 15; i=$((i + 15))
		[ "$(logread | grep -c DHCPDISCOVER)" -gt 0 ] && break
	done
	wanstate "after fix +$((i + 15)) s"
	logread | grep -iE 'dnsmasq-dhcp' | sed -E 's/(([0-9a-f]{2}:){3})([0-9a-f]{2}:){2}[0-9a-f]{2}/\1xx:xx:xx/g' | tail -20 >> $D/r13_wan.txt
	checkpoint r13
	r9 "run 13 end: elapsed $(el) s"
	checkpoint final
	sync; logger -t n4auto "rebooting"; reboot; sleep 60; reboot -f
}

# ---- RUN 14 (N4_PLAN=r14, 2026-12-01): WAN socket. Run 13 showed: copper link up 1000/full with the ASUS, but the
# switch port 7 counters do not move (no frames from the PHY) -> replay the STOCK PHY init from rtl8367s_gsw.ko
# init_gsw (recon/research_refs/stock_init_gsw.txt 0x5e8-0x7c4): PHY SerDes reg 2 = 0x71d0 (in-band AN OFF) via
# VEND1 0x7588/0x7589/0x7587, 0x75b5[3:0]=8, 0x75f3 bit0=0, 0x697a mode 3 (HISGMII), 0x6a04=0x0503, 0x6f10=0xd433,
# 0x6f11=0x8020, PHYCR 0xa400 bit14 toggle, PMA reset (MMD1.0 bit15, poll), LEDs. Volatile PHY registers only.
dhcpn() { logread | grep -v 'n4auto' | grep -c 'DHCPDISCOVER'; }
sdsrd() {   # sdsrd <serdes reg>: PHY-internal SerDes register via VEND1 0x7588 (addr) / 0x7587 (cmd 1 = read) / 0x7589 (data)
	mdio $WB mmd $WA:30 raw 0x7588 $1 >/dev/null 2>&1; mdio $WB mmd $WA:30 raw 0x7587 0x0001 >/dev/null 2>&1
	k=0; while [ $k -lt 20 ]; do c=$(rd 30 0x7587); [ -n "$c" ] && [ $(( c & 1 )) -eq 0 ] && break; k=$((k + 1)); done
	echo "$(rd 30 0x7589) (cmd=$c)"
}
wan14() {   # wan14 <tag>: compact state + full state into r14_wan.txt
	O=r14_wan.txt
	{ echo "### $1 @ $(upt)"
	  echo "C22 BMCR $(mdio $WB phy $WA raw 0 2>&1 | grep -oE '0x[0-9a-f]+' | head -1) BMSR $(mdio $WB phy $WA raw 1 2>&1 | grep -oE '0x[0-9a-f]+' | head -1)"
	  echo "PMA(1).0 $(rd 1 0) PMA(1).1 $(rd 1 1)  AN(7).0 $(rd 7 0) AN(7).1 $(rd 7 1)  PHYSR(31).0xa434 $(rd 31 0xa434)  PHYCR 0xa400 $(rd 31 0xa400)"
	  echo "VEND1: 0x697a=$(rd 30 0x697a) 0x75b5=$(rd 30 0x75b5) 0x75f3=$(rd 30 0x75f3) 0x6a04=$(rd 30 0x6a04) 0x6f10=$(rd 30 0x6f10) 0x6f11=$(rd 30 0x6f11) 0x7587=$(rd 30 0x7587)"
	  [ "${R14SDS:-1}" = 1 ] && echo "PHY SerDes reg 2 (in-band AN, 0x71d0 = off, 0x70d0 = on): $(sdsrd 0x0002)"
	  ethtool -S wan 2>/dev/null | grep -E 'ifInOctets|ifInUcastPkts|ifInBroadcastPkts|ifInMulticastPkts|ifOutOctets|ifOutBroadcastPkts|dot3StatsFCSErrors|etherStatsFragments|etherStatsUndersizePkts|dot3InPauseFrames|dot3OutPauseFrames|rx_packets|tx_packets'
	  echo "dnsmasq DHCPDISCOVER (real) so far: $(dhcpn)  leases: $(wc -l < /tmp/dhcp.leases 2>/dev/null)"; } >> $D/$O 2>&1
	x=$(rd 31 0xa434)
	r9 "R14 $1: PHYSR=$x (link $( [ -n "$x" ] && [ $(( x & 4 )) -ne 0 ] && echo up || echo down)) sds2=$([ "${R14SDS:-1}" = 1 ] && sdsrd 0x0002 | cut -d' ' -f1) wan_in_octets=$(ethtool -S wan 2>/dev/null | awk '/ifInOctets/{print $2}') wan_out_octets=$(ethtool -S wan 2>/dev/null | awk '/ifOutOctets/{print $2}') dhcp_discover=$(dhcpn) leases=$(wc -l < /tmp/dhcp.leases 2>/dev/null)"
}
wwr() { mdio $WB mmd $WA:$1 raw $2 $3 >> $D/r14_wan.txt 2>&1; }   # wwr <mmd> <reg> <val>
stock_phy_init() {   # exact order of stock init_gsw (PHY part)
	echo "### stock PHY init (mode $1, in-band value $2) @ $(upt)" >> $D/r14_wan.txt
	wwr 30 0x7588 0x0002; wwr 30 0x7589 $2; wwr 30 0x7587 0x0003
	k=0; while [ $k -lt 50 ]; do c=$(rd 30 0x7587); [ -n "$c" ] && [ $(( c & 1 )) -eq 0 ] && break; k=$((k + 1)); done
	echo "serdes write done after $k polls (cmd=$c)" >> $D/r14_wan.txt
	v=$(rd 30 0x75b5); [ -n "$v" ] && wwr 30 0x75b5 $(printf '0x%04x' $(( (v & 0xfff0) | 8 )))
	v=$(rd 30 0x75f3); [ -n "$v" ] && wwr 30 0x75f3 $(printf '0x%04x' $(( v & 0xfffe )))
	v=$(rd 30 0x697a); [ -n "$v" ] && wwr 30 0x697a $(printf '0x%04x' $(( (v & 0xffc0) | $1 )))
	wwr 30 0x6a04 0x0503; wwr 30 0x6f10 0xd433; wwr 30 0x6f11 0x8020
	v=$(rd 31 0xa400); [ -n "$v" ] && { wwr 31 0xa400 $(printf '0x%04x' $(( v | 0x4000 ))); v=$(rd 31 0xa400); wwr 31 0xa400 $(printf '0x%04x' $(( v & 0xbfff ))); }
	p=$(rd 1 0); wwr 1 0 0x8000
	k=0; while [ $k -lt 500 ]; do c=$(rd 1 0); [ -n "$c" ] && [ $(( c & 0x8000 )) -eq 0 ] && break; k=$((k + 1)); done
	echo "PMA reset done after $k polls" >> $D/r14_wan.txt
	[ -n "$p" ] && wwr 1 0 $p
	wwr 31 0xd032 0x0020; wwr 31 0xd034 0x0007
}
r14_wait() {   # r14_wait <tag> <max s>: wait for a real DHCPDISCOVER from the ASUS
	n0=$(dhcpn); i=0
	while [ $i -lt $2 ] && have 60 "R14 wait"; do sleep 10; i=$((i + 10)); [ "$(dhcpn)" -gt "$n0" ] && break; done
	wan14 "$1 +$i s"
	[ "$(dhcpn)" -gt "$n0" ]
}
run14_main() {
	log "run 14 start (elapsed $(el) s)"; r9 "run 14 start: elapsed $(el) s"
	wan14 "before (as booted)"
	ok=no
	stock_phy_init 3 0x71d0; sleep 5; wan14 "A stock init (HISGMII, in-band off) +5 s"
	r14_wait "A" 120 && ok=A
	if [ $ok = no ]; then
		stock_phy_init 2 0x71d0; sleep 5; wan14 "B 2500BASEX, in-band off +5 s"
		r14_wait "B" 90 && ok=B
	fi
	if [ $ok = no ]; then
		stock_phy_init 3 0x70d0; sleep 5; wan14 "C HISGMII, in-band ON +5 s"
		r14_wait "C" 90 && ok=C
	fi
	if [ $ok = no ]; then
		echo "### wan port down/up (phylink re-config of SerDes 1) with stock init A" >> $D/r14_wan.txt
		stock_phy_init 3 0x71d0; ip link set wan down; sleep 3; ip link set wan up; sleep 5; wan14 "D A + wan down/up +5 s"
		r14_wait "D" 90 && ok=D
	fi
	r9 "R14 result: working step = $ok"
	{ echo "### regmap debugfs"; ls /sys/kernel/debug/regmap/ 2>&1; } >> $D/r14_wan.txt
	logread | grep -E 'dnsmasq-dhcp|DHCP' | grep -v n4auto | sed -E 's/(([0-9a-f]{2}:){3})([0-9a-f]{2}:){2}[0-9a-f]{2}/\1xx:xx:xx/g' | tail -20 >> $D/r14_wan.txt
	cp /tmp/dhcp.leases $D/r14_leases.raw 2>/dev/null; sed -E 's/(([0-9a-f]{2}:){3})([0-9a-f]{2}:){2}[0-9a-f]{2}/\1xx:xx:xx/g' $D/r14_leases.raw > $D/r14_leases.txt 2>/dev/null; rm -f $D/r14_leases.raw
	checkpoint r14
	r9 "run 14 end: elapsed $(el) s"
	checkpoint final
	sync; logger -t n4auto "rebooting"; reboot; sleep 60; reboot -f
}

# ---- RUN 15 (N4_PLAN=r15, 2026-12-01): WAN socket with the RTL8221B managed by the Linux realtek PHY driver
# (DTS ethernet-phy@6 + port@7 phy-handle). Read-only: PHY registers, switch registers via regmap debugfs, counters.
RM=/sys/kernel/debug/regmap/90000.mdio-1:1d/registers
sw() {   # sw <reg>: switch register via regmap debugfs (11-byte lines "rrrr: vvvv")
	dd if=$RM bs=11 skip=$(( $1 )) count=1 2>/dev/null | tr -d '\n'
}
swdump() {   # swdump <tag>
	{ echo "### switch registers $1 @ $(upt)"
	  for r in 0x1305 0x1d70 0x1d78 0x1d11 0x13e8 0x13f9 0x612f 0x03f7 0x12c6 0x12c7 0x12ce 0x12cf 0x1352 0x1353 0x1354 0x1358 0x1359 0x1322 0x1210; do echo "$r = $(sw $r)"; done
	  for r in 0x00cf 0x00d0 0x00ef 0x00f0 0x0398 0x0399 0x039a 0x039b; do echo "rate $r = $(sw $r)"; done; } >> $D/r15_wan.txt 2>&1
}
run15_main() {
	log "run 15 start (elapsed $(el) s)"; r9 "run 15 start: elapsed $(el) s"
	R14SDS=0
	{ echo "### PHY driver binding"; ls -l /sys/bus/mdio_bus/devices/90000.mdio-1:06/driver 2>&1; cat /sys/bus/mdio_bus/devices/90000.mdio-1:06/phy_id 2>&1
	  dmesg | grep -iE 'wan|8221|realtek|phy' | grep -v wwan | tail -30; ethtool wan 2>&1; ls $RM 2>&1; } >> $D/r15_wan.txt
	r9 "R15 wan PHY driver: $(basename "$(readlink /sys/bus/mdio_bus/devices/90000.mdio-1:06/driver 2>/dev/null)" 2>/dev/null); ethtool wan: $(ethtool wan 2>/dev/null | grep -E 'Speed|Link detected' | tr -d '\t\n')"
	swdump "before"; wan14 "R15 before (as booted)"
	ok=no
	r14_wait "R15 wait 1" 240 && ok=1
	if [ $ok = no ]; then ip link set wan down; sleep 3; ip link set wan up; sleep 10; wan14 "R15 after wan down/up +10 s"; r14_wait "R15 wait 2" 120 && ok=2; fi
	swdump "end"
	r9 "R15 result: DHCP from the ASUS = $ok"
	logread | grep -E 'dnsmasq-dhcp|DHCP' | grep -v n4auto | sed -E 's/(([0-9a-f]{2}:){3})([0-9a-f]{2}:){2}[0-9a-f]{2}/\1xx:xx:xx/g' | tail -20 >> $D/r15_wan.txt
	checkpoint r15
	r9 "run 15 end: elapsed $(el) s"
	checkpoint final
	sync; logger -t n4auto "rebooting"; reboot; sleep 60; reboot -f
}

# ---- RUN 16 (N4_PLAN=r16, 2026-12-02): run 15 (PHY driver via DTS) -> dmesg "eth0: non-realtek ethertype 0x0800"
# every 3/3/8 s (DHCP retry pattern) = frames reach the CPU port WITHOUT the Realtek CPU tag. Identify them
# (tcpdump on eth0, MACs masked) + read CPU-tag / isolation registers. Read-only.
maskmac() { sed -E 's/(([0-9a-f]{2}:){3})([0-9a-f]{2}:){2}[0-9a-f]{2}/\1xx:xx:xx/g'; }
run16_main() {
	log "run 16 start (elapsed $(el) s)"; r9 "run 16 start: elapsed $(el) s"
	R14SDS=0; O=r16_wan.txt
	{ echo "### PHY driver: $(basename "$(readlink /sys/bus/mdio_bus/devices/90000.mdio-1:06/driver 2>/dev/null)" 2>/dev/null)"
	  echo "### untagged-frame messages so far: $(dmesg | grep -c 'non-realtek ethertype')"; dmesg | grep 'non-realtek' | head -3
	  echo "### CPU tag / port regs"
	  for r in 0x1219 0x121a 0x121b 0x121c 0x121d 0x121e 0x1305 0x1d78 0x12c7; do echo "$r = $(sw $r)"; done
	  for k in 0 1 2 3 4 5 6 7 8 9 10; do echo "isolation port $k = $(sw $(( 0x08a2 + k )))"; done; } >> $D/$O 2>&1
	{ echo "### tcpdump eth0: frames that are NOT Realtek-tagged (IPv4 / ARP / IPv6), 45 s"
	  timeout 45 tcpdump -i eth0 -e -nn -v -c 15 'ether proto 0x0800 or ether proto 0x0806 or ether proto 0x86dd' 2>&1 | maskmac
	  echo "### tcpdump eth0: Realtek-tagged frames (0x8899), first 6, hex of the tag"
	  timeout 20 tcpdump -i eth0 -e -nn -c 6 -x 'ether proto 0x8899' 2>&1 | maskmac | head -30
	  echo "### tcpdump br-lan: DHCP seen by the bridge, 30 s"
	  timeout 30 tcpdump -i br-lan -e -nn -c 6 'udp port 67 or udp port 68' 2>&1 | maskmac; } >> $D/$O 2>&1
	n=$(grep -cE ' > ' $D/$O)
	r9 "R16: untagged msgs=$(dmesg | grep -c 'non-realtek ethertype') tcpdump lines=$n bootp=$(grep -ciE 'bootp|dhcp' $D/$O) CPU_PORT_MASK=$(sw 0x1219 | cut -d' ' -f2) CPU_CTRL=$(sw 0x121a | cut -d' ' -f2) iso7=$(sw 0x08a9 | cut -d' ' -f2)"
	wan14 "R16 state"
	checkpoint r16
	r9 "run 16 end: elapsed $(el) s"
	checkpoint final
	sync; logger -t n4auto "rebooting"; reboot; sleep 60; reboot -f
}

# ---- RUN 17 (N4_PLAN=r17, 2026-12-02): capture the untagged frames on eth0 (DSA conduit needs -y EN10MB),
# OUIs kept / device part of MACs masked. Plus what the O2 sends out of wan. Read-only.
run17_main() {
	log "run 17 start (elapsed $(el) s)"; r9 "run 17 start: elapsed $(el) s"
	R14SDS=0; O=r17_cap.txt
	{ echo "### own MACs (OUI only): eth0 $(cut -c1-8 /sys/class/net/eth0/address) br-lan $(cut -c1-8 /sys/class/net/br-lan/address) wan $(cut -c1-8 /sys/class/net/wan/address)"
	  echo "### eth0 all frames, Ethernet decode (-y EN10MB), 25 s, max 40"
	  timeout 25 tcpdump -y EN10MB -i eth0 -e -nn -c 40 2>&1 | maskmac
	  echo "### eth0 hex of 4 untagged ARP frames"
	  timeout 20 tcpdump -y EN10MB -i eth0 -e -nn -c 4 -x arp 2>&1 | maskmac
	  echo "### wan (what OpenWrt sends to the ASUS side), 20 s"
	  timeout 20 tcpdump -i wan -e -nn -c 15 2>&1 | maskmac
	  echo "### dmesg untagged: $(dmesg | grep -c 'non-realtek ethertype')"; dmesg | grep 'non-realtek' | awk '{print $NF}' | sort | uniq -c; } >> $D/$O 2>&1
	r9 "R17: captured $(grep -cE ' > |ARP|Request|Reply' $D/$O) lines; untagged msgs $(dmesg | grep -c 'non-realtek ethertype')"
	wan14 "R17 state"
	checkpoint r17
	r9 "run 17 end: elapsed $(el) s"
	checkpoint final
	sync; logger -t n4auto "rebooting"; reboot; sleep 60; reboot -f
}

# ---- RUN 18 (N4_PLAN=r18, 2026-12-02): raw hex capture on eth0 (the DSA conduit offers no EN10MB decode) -> decoded on
# the PC (recon/ only, private). Also raw on wan and lan1. Read-only.
run18_main() {
	log "run 18 start (elapsed $(el) s)"; r9 "run 18 start: elapsed $(el) s"
	R14SDS=0; O=r18_cap_raw.txt
	{ echo "### tcpdump -D"; tcpdump -D 2>&1; echo "### eth0 DLTs"; tcpdump -i eth0 -L 2>&1
	  echo "### eth0 raw, 25 s, max 80"; timeout 25 tcpdump -i eth0 -nn -xx -c 80 2>&1
	  echo "### wan raw, 15 s"; timeout 15 tcpdump -i wan -nn -xx -c 20 2>&1
	  echo "### br-lan arp, 15 s"; timeout 15 tcpdump -i br-lan -nn -e -c 10 arp 2>&1 | maskmac; } >> $D/$O 2>&1
	r9 "R18: raw lines $(wc -l < $D/$O); untagged msgs $(dmesg | grep -c 'non-realtek ethertype')"
	wan14 "R18 state"
	checkpoint r18
	r9 "run 18 end: elapsed $(el) s"
	checkpoint final
	sync; logger -t n4auto "rebooting"; reboot; sleep 60; reboot -f
}

# ---- RUN 19 (N4_PLAN=r19, 2026-12-02): run 18 proved the ASUS ARP frames reach eth0 WITHOUT the Realtek CPU tag.
# Stock uploads a 258-write DW8051 (switch microcontroller) table (0x6100-0x6104, 0x6135/0x6136) when it sets up
# EXT1; our driver skips it. Test (volatile switch registers, TEST-ONLY regmap debugfs write; switch is reset by
# GPIO 39 at the next boot): A = upload the stock table exactly; B = also release the family-C DW8051 hold bits.
wsw() { a=$(echo "${1#0x}" | tr -d '\r'); b=$(echo "${2#0x}" | tr -d '\r'); echo "$a $b" > $RM 2>>$D/r19_wan.txt || WERR=$((WERR + 1)); }
r19st() {   # r19st <tag>
	u=$(dmesg | grep -c 'non-realtek ethertype'); rx=$(cat /sys/class/net/wan/statistics/rx_packets)
	{ echo "### $1 @ $(upt): untagged=$u wan_rx_packets=$rx wan_tx_packets=$(cat /sys/class/net/wan/statistics/tx_packets) ifIn=$(ethtool -S wan | awk '/ifInOctets/{print $2}')"
	  for r in 0x1322 0x130c 0x6100 0x6101 0x6102 0x6103 0x6104 0x1d78 0x1d11 0x612f 0x121a; do echo "$r = $(sw $r)"; done; } >> $D/r19_wan.txt
	r9 "R19 $1: untagged=$u wan_rx=$rx ifIn=$(ethtool -S wan | awk '/ifInOctets/{print $2}') dhcp=$(dhcpn) leases=$(wc -l < /tmp/dhcp.leases 2>/dev/null) 6100=$(sw 0x6100 | cut -d' ' -f2) 1322=$(sw 0x1322 | cut -d' ' -f2)"
}
run19_main() {
	log "run 19 start (elapsed $(el) s)"; r9 "run 19 start: elapsed $(el) s"
	R14SDS=0
	{ echo "### registers file: $(ls -l $RM)"; } >> $D/r19_wan.txt 2>&1
	r19st "before"; sleep 20; r19st "before +20 s"
	WERR=0; wsw 0x0000 $(sw 0x0000 | cut -d' ' -f2); r9 "R19 write self-test (reg 0 rewritten with its own value): errors=$WERR"
	T=/usr/share/n4/dw8051_table.txt; n=0
	while read r v; do wsw $r $v; n=$((n + 1)); done < $T
	r9 "R19 A: DW8051 table written ($n writes, $WERR write errors)"
	sleep 5; r19st "A +5 s"; sleep 30; r19st "A +35 s"
	r14_wait "R19 A" 60 >/dev/null; r19st "A +95 s"
	u1=$(dmesg | grep -c 'non-realtek ethertype'); sleep 10
	if [ "$(dmesg | grep -c 'non-realtek ethertype')" -gt "$u1" ]; then
		v=$(sw 0x1322 | cut -d' ' -f2); wsw 0x1322 $(printf '%x' $(( 0x$v & ~0x10 )))
		v=$(sw 0x130c | cut -d' ' -f2); wsw 0x130c $(printf '%x' $(( 0x$v | 0x20 )))
		sleep 5; r19st "B (DW8051 released) +5 s"; sleep 30; r19st "B +35 s"
		r14_wait "R19 B" 60 >/dev/null; r19st "B +95 s"
	fi
	wan14 "R19 end"; swdump "R19 end"
	logread | grep -E 'dnsmasq-dhcp' | grep -v n4auto | maskmac | tail -10 >> $D/r19_wan.txt
	checkpoint r19
	r9 "run 19 end: elapsed $(el) s"
	checkpoint final
	sync; logger -t n4auto "rebooting"; reboot; sleep 60; reboot -f
}

# ---- RUN 20 (N4_PLAN=r20, 2026-12-02): find the switch register change that makes port 7 frames reach the CPU untagged.
# /tmp/wanprobe (uci-defaults 98-wanprobe): 1-s timeline 10-100 s + register dumps A (before wan setup) / B / C.
# Then per register that differs A -> C: write the A value, watch 6 s (wan rx = tagged ASUS frames?), write C back.
# Finally all A values at once. Volatile switch registers only (TEST-ONLY regmap debugfs write).
rxw() { cat /sys/class/net/wan/statistics/rx_packets; }
untg() { dmesg | grep -c 'non-realtek'; }
run20_main() {
	log "run 20 start (elapsed $(el) s)"; r9 "run 20 start: elapsed $(el) s"
	O=r20_wan.txt; cp -a /tmp/wanprobe $D/wanprobe 2>/dev/null
	r9 "R20 timeline: $(grep -c ' rx=' /tmp/wanprobe/ts.txt 2>/dev/null) samples; dumps: $(grep -c dump /tmp/wanprobe/ts.txt 2>/dev/null)"
	A=/tmp/wanprobe/regs_A.txt; C=/tmp/wanprobe/regs_C.txt
	[ -s $A ] && [ -s $C ] || { r9 "R20: register dumps missing - abort"; checkpoint final; sync; reboot; sleep 60; reboot -f; }
	paste -d' ' $A $C | awk '$2 != $4 {print $1, $2, $4}' | tr -d ':' > /tmp/r20_diff.txt
	{ echo "### registers A (before wan setup) -> C (after): reg A C"; cat /tmp/r20_diff.txt; } >> $D/$O
	r9 "R20: $(wc -l < /tmp/r20_diff.txt) registers differ A -> C: $(awk '{printf "%s:%s>%s ", $1, $2, $3}' /tmp/r20_diff.txt | cut -c1-600)"
	WERR=0
	while read r a c; do
		have 40 "R20 reg $r" || break
		x0=$(rxw); u0=$(untg); wsw 0x$r 0x$a; sleep 6; x1=$(rxw); u1=$(untg); wsw 0x$r 0x$c; sleep 2
		echo "reg $r: A=$a (C=$c) -> wan_rx +$((x1 - x0)) untagged +$((u1 - u0))" >> $D/$O
		[ $((x1 - x0)) -gt 0 ] && r9 "R20 HIT: reg $r = $a (instead of $c) -> wan_rx +$((x1 - x0)), untagged +$((u1 - u0))"
	done < /tmp/r20_diff.txt
	if have 60 "R20 all-A"; then
		x0=$(rxw); u0=$(untg)
		while read r a c; do wsw 0x$r 0x$a; done < /tmp/r20_diff.txt
		sleep 10; x1=$(rxw); u1=$(untg)
		r9 "R20 all A values: wan_rx +$((x1 - x0)) untagged +$((u1 - u0)) dhcp=$(dhcpn)"
		echo "all A: wan_rx +$((x1 - x0)) untagged +$((u1 - u0))" >> $D/$O
		r14_wait "R20 all-A" 40 >/dev/null; r9 "R20 all-A +40 s: wan_rx=$(rxw) dhcp=$(dhcpn) leases=$(wc -l < /tmp/dhcp.leases 2>/dev/null)"
	fi
	r9 "R20 write errors: $WERR"
	checkpoint r20
	r9 "run 20 end: elapsed $(el) s"
	checkpoint final
	sync; logger -t n4auto "rebooting"; reboot; sleep 60; reboot -f
}

# ---- RUN 21 (N4_PLAN=r21, 2026-12-02): loopback tag test without moving cables. For wan (RTL8221B PCS loopback,
# MMD 3.0 bit 14) and lan1/lan2 (internal PHY BMCR bit 14): send broadcast (ARP) and unicast (static neighbour) frames
# out of the port, count what comes back IN on that DSA port (tcpdump -Q in = tagged + accepted) versus untagged
# frames dropped on eth0 (dmesg "non-realtek"). Volatile PHY registers only.
ethrx() { cat /sys/class/net/eth0/statistics/rx_packets; }
lbtest() {   # lbtest <port> <net prefix> <phy read cmd> <phy write cmd prefix>: one loopback experiment
	P=$1; N=$2; O=r21_loop.txt
	$IPT link set $P nomaster 2>/dev/null; $IPT addr add $N.1/24 dev $P 2>/dev/null; $IPT link set $P up
	$IPT neigh replace $N.3 lladdr 02:00:5e:21:00:03 dev $P 2>/dev/null
	for kind in bcast ucast; do
		[ $kind = bcast ] && T=$N.2 || T=$N.3
		u0=$(untg); e0=$(ethrx)
		( timeout 14 tcpdump -i $P -Q in -nn -e -c 40 > /tmp/r21_${P}_${kind}.cap 2>/tmp/r21_err.txt ) &
		TP=$!; sleep 2
		timeout 10 ping -c 6 -W 1 -I $P $T > /dev/null 2>&1
		wait $TP
		n=$(grep -c ' > ' /tmp/r21_${P}_${kind}.cap)
		u1=$(untg); e1=$(ethrx)
		{ echo "### $P loopback $kind (ping $T): tagged frames back on $P = $n, untagged on eth0 +$((u1 - u0)), eth0 rx +$((e1 - e0))"
		  maskmac < /tmp/r21_${P}_${kind}.cap | head -6; head -2 /tmp/r21_err.txt; } >> $D/$O
		r9 "R21 $P loopback $kind: tagged back=$n untagged=+$((u1 - u0)) eth0_rx=+$((e1 - e0))"
	done
	$IPT addr del $N.1/24 dev $P 2>/dev/null
}
run21_main() {
	log "run 21 start (elapsed $(el) s)"; r9 "run 21 start: elapsed $(el) s"
	WB=90000.mdio-1; WA=6; LB=90000.mdio-1:1d:user_mii
	# WAN: PCS loopback in the RTL8221B
	V=$(mdio $WB mmd $WA:3 raw 0 2>/dev/null | grep -oE '0x[0-9a-fA-F]+' | head -1)
	if [ -n "$V" ]; then
		mdio $WB mmd $WA:3 raw 0 $(printf '0x%04x' $(( V | 0x4000 ))) >/dev/null 2>&1; sleep 3
		r9 "R21 wan PCS ctrl $V -> $(mdio $WB mmd $WA:3 raw 0 2>/dev/null | grep -oE '0x[0-9a-fA-F]+' | head -1) carrier=$(cat /sys/class/net/wan/carrier)"
		lbtest wan 10.99.7
		mdio $WB mmd $WA:3 raw 0 $V >/dev/null 2>&1
	else r9 "R21 wan PCS ctrl not readable - skipped"; fi
	# LAN: internal PHY loopback
	for p in 1:lan1 0:lan2; do
		a=${p%%:*}; n=${p#*:}
		V=$(mdio $LB phy $a raw 0 2>/dev/null | grep -oE '0x[0-9a-fA-F]+' | head -1)
		[ -n "$V" ] || { r9 "R21 $n BMCR not readable - skipped"; continue; }
		mdio $LB phy $a raw 0 $(printf '0x%04x' $(( V | 0x4000 ))) >/dev/null 2>&1; sleep 6
		r9 "R21 $n BMCR $V loopback, carrier=$(cat /sys/class/net/$n/carrier)"
		lbtest $n 10.99.$((20 + a))
		mdio $LB phy $a raw 0 $V >/dev/null 2>&1
	done
	checkpoint r21
	r9 "run 21 end: elapsed $(el) s"
	checkpoint final
	sync; logger -t n4auto "rebooting"; reboot; sleep 60; reboot -f
}

# ---- RUN 22 (N4_PLAN=r22, 2026-12-02): DTS SWAP TEST - CPU = port 7 (ext 1, SerDes 1), wan RTL8221B = port 6 (ext 0).
run22_main() {
	log "run 22 start (elapsed $(el) s)"; r9 "run 22 start: elapsed $(el) s"
	O=r22_wan.txt
	{ echo "### dmesg switch / wan"; dmesg | grep -iE 'rtl8365|wan|8221|non-realtek' | head -40
	  echo "### ethtool wan"; ethtool wan 2>&1 | grep -E 'Speed|Duplex|Link detected|Link partner adv' 
	  echo "### links"; for n in wan lan1 lan2 eth0; do echo "$n carrier=$(cat /sys/class/net/$n/carrier 2>/dev/null)"; done; } >> $D/$O 2>&1
	r9 "R22 boot: untagged so far=$(untg) wan carrier=$(cat /sys/class/net/wan/carrier) $(ethtool wan 2>/dev/null | grep -E 'Speed' | tr -d '\t')"
	u0=$(untg); ( timeout 30 tcpdump -i wan -Q in -nn -e -c 60 > /tmp/r22_in.cap 2>/dev/null ) ; u1=$(untg)
	n=$(grep -c ' > ' /tmp/r22_in.cap); { echo "### frames IN on wan in 30 s: $n (untagged on eth0 +$((u1 - u0)))"; maskmac < /tmp/r22_in.cap | head -12; } >> $D/$O
	r9 "R22 wan IN 30 s: tagged+accepted=$n untagged=+$((u1 - u0)) types: $(awk '{for(i=1;i<=NF;i++) if($i=="ethertype"){print $(i+1); break}}' /tmp/r22_in.cap | sort | uniq -c | tr '\n' ' ')"
	# answer the ASUS's gateway ARP (it still holds 192.168.100.73 from stock)
	$IPT addr add 192.168.100.1/24 dev br-lan 2>/dev/null
	timeout 12 ping -c 6 -W 1 192.168.100.73 > /tmp/r22_ping.txt 2>&1; sleep 3
	{ echo "### ping 192.168.100.73 (ASUS WAN IP)"; cat /tmp/r22_ping.txt; echo "### neighbour"; $IPT neigh show 192.168.100.73 | maskmac; } >> $D/$O
	r9 "R22 ASUS 192.168.100.73: ping $(grep -oE '[0-9]+ packets received' /tmp/r22_ping.txt) neigh=$($IPT neigh show 192.168.100.73 | awk '{print $NF}')"
	r14_wait "R22 dhcp" 150 >/dev/null
	r9 "R22 DHCP from ASUS: discover=$(dhcpn) leases=$(wc -l < /tmp/dhcp.leases 2>/dev/null) untagged total=$(untg)"
	logread | grep -E 'dnsmasq-dhcp' | grep -v n4auto | maskmac | tail -10 >> $D/$O
	# LAN loopback must now come back TAGGED on lan1
	LB=90000.mdio-1:1d:user_mii; V=$(mdio $LB phy 1 raw 0 2>/dev/null | grep -oE '0x[0-9a-fA-F]+' | head -1)
	if [ -n "$V" ]; then mdio $LB phy 1 raw 0 $(printf '0x%04x' $(( V | 0x4000 ))) >/dev/null 2>&1; sleep 6; lbtest lan1 10.99.21; mdio $LB phy 1 raw 0 $V >/dev/null 2>&1; fi
	checkpoint r22
	r9 "run 22 end: elapsed $(el) s"
	checkpoint final
	sync; logger -t n4auto "rebooting"; reboot; sleep 60; reboot -f
}

# ---- RUN 24 (N4_PLAN=r24, 2026-12-02): headerless CPU port (patch 956 + DT realtek,headerless-cpu-port, eth0 in br-lan).
run24_main() {
	log "run 24 start (elapsed $(el) s)"; r9 "run 24 start: elapsed $(el) s"
	O=r24_wan.txt
	{ echo "### dmesg"; dmesg | grep -iE 'headerless|rtl8365|wan|8221|non-realtek|br-lan' | head -40
	  echo "### bridge"; ls /sys/class/net/br-lan/brif 2>&1; echo "### links"; for n in eth0 wan lan1 lan2; do echo "$n oper=$(cat /sys/class/net/$n/operstate) carrier=$(cat /sys/class/net/$n/carrier 2>/dev/null)"; done
	  ethtool wan 2>&1 | grep -E 'Speed|Link detected'; } >> $D/$O 2>&1
	r9 "R24 boot: headerless=$(dmesg | grep -c 'headerless CPU port') br-lan members=$(ls /sys/class/net/br-lan/brif | tr '\n' ' ') wan $(ethtool wan 2>/dev/null | grep Speed | tr -d '\t') untagged=$(untg)"
	$IPT addr add 192.168.100.1/24 dev br-lan 2>/dev/null
	e0=$(ethrx); timeout 12 ping -c 6 -W 1 192.168.100.73 > /tmp/r24_ping.txt 2>&1; sleep 3; e1=$(ethrx)
	{ echo "### ping 192.168.100.73 (ASUS WAN IP)"; cat /tmp/r24_ping.txt; echo "### neighbour"; $IPT neigh show 192.168.100.73 | maskmac; } >> $D/$O
	r9 "R24 ASUS 192.168.100.73: ping $(grep -oE '[0-9]+ packets received' /tmp/r24_ping.txt) neigh=$($IPT neigh show 192.168.100.73 | awk '{print $NF}') eth0_rx=+$((e1 - e0))"
	r14_wait "R24 dhcp" 150 >/dev/null
	r9 "R24 DHCP from ASUS: discover=$(dhcpn) leases=$(wc -l < /tmp/dhcp.leases 2>/dev/null) neigh .73=$($IPT neigh show 192.168.100.73 | awk '{print $NF}')"
	{ echo "### dnsmasq"; logread | grep -E 'dnsmasq-dhcp' | grep -v n4auto | maskmac | tail -10; echo "### leases (masked)"; maskmac < /tmp/dhcp.leases 2>/dev/null; } >> $D/$O
	# LAN1 loopback: frames should now come back on eth0 (ARP request seen twice = ours + looped copy)
	LB=90000.mdio-1:1d:user_mii; V=$(mdio $LB phy 1 raw 0 2>/dev/null | grep -oE '0x[0-9a-fA-F]+' | head -1)
	if [ -n "$V" ]; then
		mdio $LB phy 1 raw 0 $(printf '0x%04x' $(( V | 0x4000 ))) >/dev/null 2>&1; sleep 6
		e0=$(ethrx); timeout 10 ping -c 5 -W 1 -I br-lan 192.168.100.250 >/dev/null 2>&1; e1=$(ethrx)
		r9 "R24 lan1 loopback: eth0 rx +$((e1 - e0)) (ARP requests looped back), untagged msgs $(untg)"
		mdio $LB phy 1 raw 0 $V >/dev/null 2>&1
	fi
	checkpoint r24
	r9 "run 24 end: elapsed $(el) s"
	checkpoint final
	sync; logger -t n4auto "rebooting"; reboot; sleep 60; reboot -f
}

# ---- RUN 25 (N4_PLAN=r25, 2026-12-02): T14 same-session speed A/B. Stock is measured right before and right after this
# run with notes/tools/stock_speed4.sh (same 4 x 10 MB HTTPS method); here: OpenWrt 3 x speed4 + per-core CPU + signal.
run25_main() {
	log "run 25 start (elapsed $(el) s)"; r9 "run 25 start: elapsed $(el) s"
	if run9_wwan; then
		r9 "R25 cell: $(mmcli -m any --signal-get 2>/dev/null | grep -iE 'rsrp|sinr' | tr -s ' ' | tr '\n' ' ' | cut -c1-120)"
		speed4 "openwrt 1"; speed4 "openwrt 2"; speed4 "openwrt 3"
	else r9 "R25: modem data not up - no speed test"; fi
	checkpoint r25
	r9 "run 25 end: elapsed $(el) s"
	checkpoint final
	sync; logger -t n4auto "rebooting"; reboot; sleep 60; reboot -f
}

# ---- RUN 26 (N4_PLAN=r26, 2026-12-02): T14 tool check - same 4 x 10 MB HTTPS with uclient-fetch (ustream-ssl),
# curl (libcurl mbedTLS) and wget-ssl (OpenSSL, like stock's curl+OpenSSL), interleaved, 2 rounds.
speedx() {   # speedx <label> <command prefix that writes the body to stdout>
	a=$(upt); p0=$(pcore); P=""
	for k in 1 2 3 4; do ( timeout 60 $2 https://proof.ovh.net/files/10Mb.dat 2>/dev/null | wc -c > /tmp/r26.$k ) & P="$P $!"; done
	wait $P; b=$(upt); p1=$(pcore)
	n=0; for k in 1 2 3 4; do n=$((n + $(cat /tmp/r26.$k 2>/dev/null || echo 0))); rm -f /tmp/r26.$k; done
	r9 "R26 $1: $(echo "$p0 $p1" | awk -v a="$a" -v b="$b" -v n="$n" '{ d=b-a;
		printf "bytes=%d secs=%.2f mbit_s=%.1f cpu0=%.0f%% cpu1=%.0f%%", n, d, (d>0?n*8/d/1e6:0), 100*($5-$1)/($6-$2), 100*($7-$3)/($8-$4) }')"
	sleep 3
}
run26_main() {
	log "run 26 start (elapsed $(el) s)"; r9 "run 26 start: elapsed $(el) s"
	r9 "R26 tools: curl=$(command -v curl) wget=$(readlink -f "$(command -v wget)") $(wget --version 2>/dev/null | head -1 | cut -c1-40)"
	if run9_wwan; then
		for round in 1 2; do
			speedx "uclient $round" "uclient-fetch -4 -q -O -"
			speedx "curl-mbedtls $round" "curl -4 -s -o -"
			speedx "wget-openssl $round" "wget -4 -q -O -"
		done
	else r9 "R26: modem data not up - no speed test"; fi
	checkpoint r26
	r9 "run 26 end: elapsed $(el) s"
	checkpoint final
	sync; logger -t n4auto "rebooting"; reboot; sleep 60; reboot -f
}

# ---- RUN 27 (N4_PLAN=r27, 2026-12-02): T14 - wwan0 RX drops (dress rehearsal: 17273/760409 = 2.3 %, clients 66-72 vs stock
# 265-410 Mbit/s). mhi_wwan_mbim delivers datagrams with netif_rx() -> per-CPU backlog (netdev_max_backlog 1000) overflows on
# NTB bursts. Measure drops (wwan0 rx_dropped + softnet_stat col 2) and speed: default, then backlog 10000 + budget 600.
sndrop() { s=0; while read a b c; do s=$((s + 0x$b)); done < /proc/net/softnet_stat; echo $s; }
drops() { echo "wwan0_rx_dropped=$(cat /sys/class/net/wwan0/statistics/rx_dropped) wwan0_rx_pkts=$(cat /sys/class/net/wwan0/statistics/rx_packets) softnet_dropped=$(sndrop)"; }
speed8() {   # 8 parallel streams to push the link harder (router-local)
	a=$(upt); P=""; d0=$(cat /sys/class/net/wwan0/statistics/rx_dropped); r0=$(cat /sys/class/net/wwan0/statistics/rx_packets)
	for k in 1 2 3 4 5 6 7 8; do ( timeout 60 curl -4 -s -o - https://proof.ovh.net/files/10Mb.dat 2>/dev/null | wc -c > /tmp/r27.$k ) & P="$P $!"; done
	wait $P; b=$(upt)
	n=0; for k in 1 2 3 4 5 6 7 8; do n=$((n + $(cat /tmp/r27.$k 2>/dev/null || echo 0))); rm -f /tmp/r27.$k; done
	d1=$(cat /sys/class/net/wwan0/statistics/rx_dropped); r1=$(cat /sys/class/net/wwan0/statistics/rx_packets)
	r9 "R27 $1: $(awk -v a="$a" -v b="$b" -v n="$n" 'BEGIN{d=b-a; printf "bytes=%d secs=%.2f mbit_s=%.1f", n, d, (d>0?n*8/d/1e6:0)}') rx_pkts=+$((r1 - r0)) rx_dropped=+$((d1 - d0))"
	sleep 3
}
run27_main() {
	log "run 27 start (elapsed $(el) s)"; r9 "run 27 start: elapsed $(el) s"
	r9 "R27 sysctl before: backlog=$(sysctl -n net.core.netdev_max_backlog) budget=$(sysctl -n net.core.netdev_budget) budget_usecs=$(sysctl -n net.core.netdev_budget_usecs) rps=$(cat /sys/class/net/wwan0/queues/rx-0/rps_cpus 2>/dev/null) | $(drops)"
	if run9_wwan; then
		speed4 "default 4x"; speed8 "default 8x a"; speed8 "default 8x b"
		r9 "R27 after default: $(drops)"
		sysctl -w net.core.netdev_max_backlog=10000 net.core.netdev_budget=600 net.core.netdev_budget_usecs=8000 >/dev/null 2>&1
		r9 "R27 tuned: backlog=$(sysctl -n net.core.netdev_max_backlog) budget=$(sysctl -n net.core.netdev_budget)"
		speed4 "tuned 4x"; speed8 "tuned 8x a"; speed8 "tuned 8x b"
		r9 "R27 after tuned: $(drops)"
		echo 0 > /sys/class/net/wwan0/queues/rx-0/rps_cpus 2>/dev/null
		speed8 "tuned, RPS off 8x"
		echo 3 > /sys/class/net/wwan0/queues/rx-0/rps_cpus 2>/dev/null
		speed8 "tuned, RPS both cores 8x"
		r9 "R27 end: $(drops) | softnet_stat: $(cat /proc/net/softnet_stat | awk '{print $1, $2, $3}' | tr '\n' ';')"
	else r9 "R27: modem data not up - no test"; fi
	checkpoint r27
	r9 "run 27 end: elapsed $(el) s"
	checkpoint final
	sync; logger -t n4auto "rebooting"; reboot; sleep 60; reboot -f
}

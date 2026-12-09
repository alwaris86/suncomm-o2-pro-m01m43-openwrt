#!/bin/sh
# n4auto.sh - N4-auto: runs ONCE inside the OpenWrt RAM-test image "ramtest2" (never on stock, never flashed).
#
# What it does (plain English)
#   1. Starts a hard guard: whatever happens, the board reboots after 20 minutes (-> U-Boot -> stock).
#   2. Waits 150 s so the modem and Wi-Fi can settle.
#   3. Runs the read-only checks (p7_ramtest_checks.sh parts + extras) into /tmp/n4/.
#   4. Packs /tmp/n4 as n4.tar.gz and writes it - with a 128-byte text header - into the UBI volume
#      "testlog" of the SPARE NAND slot (mtd named "rootfs" at offset 0x80000). Nothing else is written:
#      never the "kernel" volume, never another mtd. If any guard fails: nothing is written.
#   5. Reboots (-> rb_armed=done -> bootipq -> stock firmware).
#
# testlog volume format ("N4LOG v1"), read back on stock by notes/tools/n4_read_testlog.sh:
#   bytes 0..127   ASCII header line, space-padded to 127 chars + "\n":
#                  "N4LOG v1 len=<payload bytes, decimal> sha256=<64 hex of payload>"
#   bytes 128..    payload = gzip'd tar of /tmp/n4 (len bytes)
#   rest           whatever was in the volume before (zeros when freshly made) - ignore
#   (64 bytes, as first proposed, cannot hold the 64-hex sha256 plus the length; 128 is the smallest round size.)
#
# RUN 6 additions (design note: docs/N4_RUN6_PLAN.md). Optional file /etc/n4/n4auto.conf in the image: plain
# N4_*=value lines only (N4_RESETTEST=1, N4_TS_KEEP=300, N4_SETTLE, N4_NAND, N4_DL_URL1/2); optional
# /etc/n4/tailscaled.state enables the Tailscale window. Nothing else changes without those files.
# Timeline (seconds after script start; "typ" = expected, "max" = declared limit used by the budget check):
#     0  start, hard guard (1200 s), boot checkpoint, E8 button log armed           typ   15
#    15  settle                                                                     fixed 150
#   165  p7 parts x7 (+ checkpoint each)                                            typ  100  max 7 x 180 (unbudgeted, as run 5)
#  ~270  extras: iw info/survey/scan/station per interface, crypto, system         typ  100  max 130/interface + 150
#  ~370  checkpoint extras
#  ~385  E6 modem: wait for MM <=90, info+signal ~40, simple-connect <=95 (+65 ipv4 retry),
#        manual ip config + RA 8, ping/ping6 2x20, records ~60, download <=60 (+60 https fallback),
#        fw4 reload + TTL check <=60                                                typ  170  max ~550, gated in pieces
#  ~555  Tailscale start (only with 5G data + /etc/n4/tailscaled.state)            typ   20  max  120
#  ~575  E9 thermal + CPU load (+ download loop) 60 s                              typ   70  max   75
#  ~645  E7 Wi-Fi: records, 5 GHz ch 128 HE80 AP, CAC poll <=90, DFS records/survey  typ  150  max  200
#  ~795  Tailscale window: wait until N4_TS_KEEP (300) s after "up", capped by budget  -> ~855
#  ~855  disconnect (+ checkpoint)                                                  typ   20  max   60
#  ~875  E3b reset GPIO test (only N4_RESETTEST=1)                                  typ   40  max   70
#  ~915  final checkpoint + reboot                                                  typ   30  reserve 90
# Budget rule: a run-6 step starts only if elapsed + its max + 90 s reserve <= N4_LIMIT (1100 s); otherwise it is
# skipped and logged in run6_summary.txt. The 1200 s hard guard is unchanged and still ends every run.

# ---- 1. hard guard: always end within 20 minutes (ignore HUP/INT/TERM so a service stop cannot cancel it)
T0=$(cut -d. -f1 /proc/uptime)
( trap '' HUP INT TERM; sleep 1200; sync; reboot -f ) </dev/null >/dev/null 2>&1 &
GUARD=$!
# run 6: optional settings file (only N4_*=simple-value lines are taken; a broken file cannot stop the script)
[ -f /etc/n4/n4auto.conf ] && eval "$(grep -E '^N4_[A-Z0-9_]+=[A-Za-z0-9_.:/-]*$' /etc/n4/n4auto.conf)"
N4_LIMIT=${N4_LIMIT:-1100}; N4_RESERVE=${N4_RESERVE:-90}
N4_RESETTEST=${N4_RESETTEST:-0}; N4_TS_KEEP=${N4_TS_KEEP:-300}

D=/tmp/n4
SETTLE=${N4_SETTLE:-150}
CHECKS=/usr/share/n4/p7_ramtest_checks.sh
SPARE_OFFSET=524288      # 0x80000 = physical start of the spare slot (stock mtd16 "rootfs_1")
SPARE_SIZE=65011712      # 0x3e00000
HDR=128
mkdir -p $D
log() { echo "$(cut -d' ' -f1 /proc/uptime) $*" >> $D/n4auto.log; logger -t n4auto "$*"; }
W=/tmp/n4_write.log
wlog() { echo "$*" >> $W; logger -t n4auto "$*"; }
log "N4-auto start; hard guard pid $GUARD (reboot -f in 1200 s); settle ${SETTLE} s"

write_testlog() {
	[ "$(wc -c < /tmp/n4_testlog.bin)" -eq $((LEN + HDR)) ] || { wlog "SKIP: header size wrong"; return 1; }
	for x in ubiattach ubidetach ubiupdatevol sha256sum; do
		command -v $x >/dev/null 2>&1 || { wlog "SKIP: tool missing: $x"; return 1; }
	done
	# exactly one writable mtd in the whole system, and it must be the spare slot
	N=""; NW=0
	for m in /sys/class/mtd/mtd*; do
		b=${m##*/}
		case "$b" in mtd[0-9]|mtd[0-9][0-9]) ;; *) continue ;; esac
		fl=$(cat $m/flags 2>/dev/null)
		[ $(( fl & 0x400 )) -ne 0 ] || continue          # MTD_WRITEABLE
		NW=$((NW + 1))
		[ "$(cat $m/name)" = "rootfs" ] && [ "$(cat $m/offset 2>/dev/null)" = "$SPARE_OFFSET" ] \
			&& [ "$(cat $m/size)" = "$SPARE_SIZE" ] && N=${b#mtd}
	done
	[ "$NW" = 1 ] || wlog "WARN: $NW writable mtd devices (expected 1); target still pinned by name+offset+size"
	[ -n "$N" ] || { wlog "SKIP: the writable mtd is not rootfs@$SPARE_OFFSET size $SPARE_SIZE"; return 1; }
	[ -e /sys/class/ubi/ubi1 ] && { wlog "SKIP: ubi1 already exists"; return 1; }
	for d in /sys/class/ubi/ubi[0-9]*; do
		[ -f "$d/mtd_num" ] && [ "$(cat $d/mtd_num)" = "$N" ] && { wlog "SKIP: mtd$N already attached"; return 1; }
	done
	wlog "guards ok: mtd$N = rootfs @ $SPARE_OFFSET, the only writable mtd"
	ubiattach -m "$N" -d 1 >> $W 2>&1 || { wlog "SKIP: ubiattach -m $N failed"; return 1; }
	sleep 2
	[ "$(cat /sys/class/ubi/ubi1/mtd_num 2>/dev/null)" = "$N" ] || { wlog "STOP: ubi1 not on mtd$N"; return 2; }
	V=""; K=""
	for v in /sys/class/ubi/ubi1/ubi1_*; do
		[ -f "$v/name" ] || continue
		case "$(cat $v/name)" in testlog) V=${v##*/ubi1_} ;; kernel) K=${v##*/ubi1_} ;; esac
	done
	[ -n "$V" ] && [ -n "$K" ] && [ "$V" != "$K" ] || { wlog "STOP: volumes testlog='$V' kernel='$K' not as expected"; return 2; }
	[ "$(cat /sys/class/ubi/ubi1/ubi1_$V/type)" = dynamic ] || { wlog "STOP: testlog is not dynamic"; return 2; }
	VSZ=$(( $(cat /sys/class/ubi/ubi1/ubi1_$V/reserved_ebs) * $(cat /sys/class/ubi/ubi1/ubi1_$V/usable_eb_size) ))
	[ "$TOT" -le "$VSZ" ] || { wlog "STOP: archive $TOT B > volume $VSZ B"; return 2; }
	i=0; while [ ! -c /dev/ubi1_$V ] && [ $i -lt 10 ]; do sleep 1; i=$((i + 1)); done
	[ -c /dev/ubi1_$V ] || { wlog "STOP: /dev/ubi1_$V missing"; return 2; }
	wlog "writing $TOT B into ubi1_$V (testlog, $VSZ B); kernel volume ubi1_$K untouched"
	ubiupdatevol /dev/ubi1_$V /tmp/n4_testlog.bin >> $W 2>&1 || { wlog "ubiupdatevol failed"; return 2; }
	sync
	RB=$(head -c "$TOT" /dev/ubi1_$V | sha256sum | cut -d' ' -f1)
	EX=$(sha256sum /tmp/n4_testlog.bin | cut -d' ' -f1)
	[ "$RB" = "$EX" ] && wlog "read-back OK ($RB)" || wlog "read-back MISMATCH ($RB != $EX)"
	return 0
}

# ---- 4. pack + write = one CHECKPOINT (called many times, so a crash or skip still leaves evidence)
pack() {
	for f in $D/*; do
		[ -f "$f" ] || continue
		sz=$(wc -c < "$f")
		if [ "$sz" -gt 1048576 ]; then tail -c 1048576 "$f" > "$f.tail" && mv "$f.tail" "$f"; fi
	done
	cp -f $W $D/n4_write.log 2>/dev/null
	rm -f /tmp/n4.tar.gz /tmp/n4_testlog.bin
	tar -czf /tmp/n4.tar.gz -C /tmp n4
	LEN=$(wc -c < /tmp/n4.tar.gz)
	SHA=$(sha256sum /tmp/n4.tar.gz | cut -d' ' -f1)
	printf '%-127s
' "N4LOG v1 len=$LEN sha256=$SHA" > /tmp/n4_testlog.bin
	cat /tmp/n4.tar.gz >> /tmp/n4_testlog.bin
	TOT=$(wc -c < /tmp/n4_testlog.bin)
}
checkpoint() {
	log "CHECKPOINT $1"
	echo "$1 $(cut -d' ' -f1 /proc/uptime)" >> $D/checkpoints.txt
	dmesg > $D/dmesg_now.txt 2>&1; logread > $D/logread_now.txt 2>&1
	# run 4: NAND attempt disabled (run 3 proved: OpenWrt reads stock-written NAND with ECC errors -74 and
	# "both volume tables are corrupted"; ubiattach takes ~90 s and floods dmesg). NOR summary only.
	if [ "${N4_NAND:-1}" = 1 ]; then   # run 5: ECC 8 proven -> NAND store back on (also proves stock can read OpenWrt-written NAND)
		pack
		write_testlog; RC=$?
		if [ -e /sys/class/ubi/ubi1 ]; then ubidetach -d 1 >> $W 2>&1; sleep 1; fi
		wlog "checkpoint $1: write_testlog rc=$RC; ubi1 $( [ -e /sys/class/ubi/ubi1 ] && echo STILL attached || echo detached )"
	fi
	[ "${N4_NOR:-1}" = 1 ] && nor_summary "$1"   # run 11: N4_NOR=0 keeps the env block in APPSBLENV valid for the fw_setenv test
}

# ---- run 3: fallback result store = NOR 0:APPSBLENV (64 KiB; U-Boot ignores it afterwards: bad CRC -> defaults -> stock).
# Format: 128-byte ASCII header "N4NOR v1 stage=<s> len=<n> sha256=<hex>" (space-padded, ends "\n") + gzip text, zero-padded.
NOR_NAME="0:APPSBLENV"; NOR_SIZE=65536; NOR_OFFSET=1966080
nor_summary() {
	S=/tmp/n4_nor.txt
	{
		echo "N4 stage $1 uptime $(cut -d' ' -f1 /proc/uptime) kernel $(uname -r)"
		echo "--- checkpoints"; cat $D/checkpoints.txt 2>/dev/null
		echo "--- run 6 summary"; cat $D/run6_summary.txt 2>/dev/null
		echo "--- buttons (E8)"; tail -40 $D/buttons.txt 2>/dev/null
		echo "--- /proc/mtd"; cat /proc/mtd
		echo "--- mtd sysfs"
		for m in /sys/class/mtd/mtd*; do [ -f $m/name ] && echo "${m##*/} $(cat $m/name) off=$(cat $m/offset 2>/dev/null) size=$(cat $m/size) flags=$(cat $m/flags) type=$(cat $m/type)"; done
		echo "--- NAND read probe (run 4)"; cat $D/nand_probe.txt 2>/dev/null
		echo "--- ubi"; ls /sys/class/ubi 2>&1
		echo "--- write log"; tail -40 $W 2>/dev/null
		echo "--- n4auto.log"; tail -60 $D/n4auto.log 2>/dev/null
		echo "--- ip -br link / addr"; ip -br link 2>&1; ip -br addr 2>&1
		echo "--- ls /sys/class/net"; ls /sys/class/net 2>&1
		# run 6 results (modem/net/wifi/thermal/reset) before the long dmesg parts: the size cut works from the end
		for f in e6_modem e6_net e6_download e6_bearer_kv ts e9_thermal e7_wifi e3b_reset; do
			[ -f $D/$f.txt ] && { echo "--- $f (first 12 KB)"; head -c 12288 $D/$f.txt; echo; }
		done
		DM=/tmp/n4_dmesg.txt; dmesg | grep -v -E 'ubi_io_read|ubi_attach|ubi1 (warning|error): ubi_io_read' > $DM
		echo "--- dmesg: NAND / SPI / ECC (head)"; grep -iE 'nand|qpic|snand|spi|ecc|mtd' $DM | head -60
		echo "--- dmesg: switch / ethernet"; grep -iE 'rtl|realtek|8365|8367|dsa|switch|mdio|phy|eth|gmac|uniphy|sgmii|ppe|edma|nss' $DM | head -120
		echo "--- dmesg: modem"; grep -iE 'mhi|wwan|mbim|quectel|17cb|pci' $DM | head -60
		echo "--- dmesg: wifi"; grep -iE 'ath11k|cnss|qcn|q6|remoteproc|wcss|board|cal' $DM | head -60
		echo "--- dmesg: watchdog / thermal / gpio / led / key"; grep -iE 'wdt|watchdog|thermal|tsens|gpio|led|keys' $DM | head -40
		echo "--- dmesg: errors / warnings"; grep -iE 'error|fail|oops|bug|warn|unable|timeout|-[0-9]+$' $DM | head -120
		echo "--- p7 checks so far"; for f in $D/p7_*.txt; do [ -f "$f" ] && { echo "=== ${f##*/}"; cat "$f"; }; done
		echo "--- dmesg: full (last part)"; tail -400 $DM
	} > $S 2>&1
	gzip -9 -c $S > /tmp/n4_nor.gz
	# keep it inside 64 KiB - 128 B: cut the text from the end until it fits (most important parts are first)
	c=$(wc -c < $S)
	while [ "$(wc -c < /tmp/n4_nor.gz)" -gt 65000 ] && [ "$c" -gt 4000 ]; do
		c=$((c * 3 / 4)); head -c $c $S > $S.small; gzip -9 -c $S.small > /tmp/n4_nor.gz
	done
	NL=$(wc -c < /tmp/n4_nor.gz); NS=$(sha256sum /tmp/n4_nor.gz | cut -d' ' -f1)
	[ "$NL" -le 65000 ] || { wlog "NOR: summary too big ($NL)"; return 1; }
	printf '%-127s\n' "N4NOR v1 stage=$1 len=$NL sha256=$NS" > /tmp/n4_nor.bin
	cat /tmp/n4_nor.gz >> /tmp/n4_nor.bin
	head -c $((NOR_SIZE - NL - 128)) /dev/zero >> /tmp/n4_nor.bin
	[ "$(wc -c < /tmp/n4_nor.bin)" = "$NOR_SIZE" ] || { wlog "NOR: image size wrong"; return 1; }
	NN=""
	for m in /sys/class/mtd/mtd*; do
		b=${m##*/}; case "$b" in mtd[0-9]|mtd[0-9][0-9]) ;; *) continue ;; esac
		[ "$(cat $m/name)" = "$NOR_NAME" ] && [ "$(cat $m/size)" = "$NOR_SIZE" ] && [ "$(cat $m/offset 2>/dev/null)" = "$NOR_OFFSET" ] && NN=${b#mtd}
	done
	[ -n "$NN" ] || { wlog "NOR: $NOR_NAME @ $NOR_OFFSET size $NOR_SIZE not found"; return 1; }
	fl=$(cat /sys/class/mtd/mtd$NN/flags); [ $(( fl & 0x400 )) -ne 0 ] || { wlog "NOR: mtd$NN not writable"; return 1; }
	mtd -q write /tmp/n4_nor.bin /dev/mtd$NN >> $W 2>&1 || wlog "NOR: mtd write rc=$?"
	RB=$(head -c $NOR_SIZE /dev/mtd$NN | sha256sum | cut -d' ' -f1); EX=$(sha256sum /tmp/n4_nor.bin | cut -d' ' -f1)
	[ "$RB" = "$EX" ] && wlog "NOR: stage $1 written to mtd$NN, read-back OK" || wlog "NOR: stage $1 read-back MISMATCH"
}


# ---- run 4: READ-ONLY NAND probe of the spare slot (mtd named "rootfs" @ 0x80000). For PEBs 0,1,2,50,231 it records the
# md5 of bytes 2048..131071 (VID header + data; the EC header at 0..2047 differs because ubiformat keeps erase counters).
# The PC compares them with recon/ramtest2/nand/ramtest2.ubi -> proves whether OpenWrt reads stock-written NAND correctly.
nand_probe() {
	P=$D/nand_probe.txt; : > $P
	for m in /sys/class/mtd/mtd*; do
		b=${m##*/}; case "$b" in mtd[0-9]|mtd[0-9][0-9]) ;; *) continue ;; esac
		[ "$(cat $m/name)" = rootfs ] && [ "$(cat $m/offset 2>/dev/null)" = "$SPARE_OFFSET" ] && N=${b#mtd}
	done
	[ -n "$N" ] || { echo "probe: spare mtd not found" >> $P; return; }
	M=/sys/class/mtd/mtd$N
	echo "mtd$N ecc_strength=$(cat $M/ecc_strength 2>&1) ecc_step_size=$(cat $M/ecc_step_size 2>&1) oobsize=$(cat $M/oobsize 2>&1) writesize=$(cat $M/writesize 2>&1) subpagesize=$(cat $M/subpagesize 2>&1)" >> $P
	echo "before: ecc_failures=$(cat $M/ecc_failures 2>&1) corrected_bits=$(cat $M/corrected_bits 2>&1) bad_blocks=$(cat $M/bad_blocks 2>&1)" >> $P
	for p in 0 1 2 50 231; do
		h=$(dd if=/dev/mtd$N bs=131072 skip=$p count=1 2>/tmp/dd.err | tail -c 129024 | md5sum | cut -d' ' -f1)
		echo "peb $p md5_2048_end=$h dd_err=$(tr '\n' ' ' < /tmp/dd.err)" >> $P
	done
	echo "after: ecc_failures=$(cat $M/ecc_failures 2>&1) corrected_bits=$(cat $M/corrected_bits 2>&1)" >> $P
}

# =====================================================================================================================
# ---- RUN 6 additions (E6/E6b/E11/E11b/E10 5G data, optional Tailscale window, E9 thermal+load, E7/E7b/E7c 5 GHz DFS,
#      E3b switch reset GPIO marker test, E8 button log). Rules for every step:
#      - time-limited with `timeout`, results in $D/<name>.txt, one-line results in $D/run6_summary.txt
#      - a checkpoint after the step (a crash later still leaves its evidence in NAND testlog + NOR summary)
#      - starts only if the time budget allows it (have <max seconds>), else it is skipped and logged
#      - never `wait` without a pid list: the hard-guard subshell is a background job of this shell
#      - read-only for the modem's settings: no --set-allowed-modes, no --set-current-bands, no AT writes
# =====================================================================================================================
r6() { echo "$(cut -d' ' -f1 /proc/uptime) $*" >> $D/run6_summary.txt; logger -t n4auto "r6: $*"; }
el() { echo $(( $(cut -d. -f1 /proc/uptime) - T0 )); }
have() {   # have <max seconds of the step> <name>: 0 = enough time left before N4_LIMIT (reserve kept for the final checkpoint)
	[ $(( $(el) + $1 + N4_RESERVE )) -le "$N4_LIMIT" ] && return 0
	log "BUDGET: skip $2 (needs $1 s, elapsed $(el) s, limit $N4_LIMIT s)"; r6 "SKIPPED (time budget): $2"; return 1
}
# IMEI / own number / ICCID / IMSI never leave the router unmasked (CLAUDE.md rule 6)
mask() { sed -E -e 's/((equipment id|equipment-identifier|imei|imsi|iccid|own-numbers[^ ]*|own)[[:space:]]*:[[:space:]]*).*/\1<masked>/' -e 's/[0-9]{14,20}/<masked-number>/g' \
	-e 's/("(key|auth_secret|password|sae_password)"[[:space:]]*:[[:space:]]*)"[^"]*"/\1"<masked>"/g'; }   # + JSON keys, e.g. in `wifi status`
tm() {     # like t(), but output masked; returns the command's rc
	secs=$1; out=$2; shift 2; echo "### $*" >> $D/$out
	timeout "$secs" "$@" > /tmp/n4_tm.out 2>&1; rc=$?
	mask < /tmp/n4_tm.out >> $D/$out; echo "### rc=$rc" >> $D/$out; return $rc
}
kv() {     # kv <key> <file of `mmcli -K` output>: value, "--" -> empty (IPv6 colons are safe: split at the first ": ")
	awk -v k="$1" 'index($0, k) == 1 { r = substr($0, length(k) + 1); if (r ~ /^ *:/) { sub(/^ *: ?/, "", r); if (r == "--") r = ""; print r; exit } }' "$2"
}
upt() { cut -d' ' -f1 /proc/uptime; }

# ---- E8 button log: installed at boot (before settle) so the owner can press buttons during the whole run
buttons_install() {
	B=$D/buttons.txt
	mkdir -p /tmp/n4_rcbutton_orig /etc/rc.button /etc/hotplug.d/button
	for b in reset wps BTN_0; do
		[ -f /etc/rc.button/$b ] && [ ! -f /tmp/n4_rcbutton_orig/$b ] && cp -p /etc/rc.button/$b /tmp/n4_rcbutton_orig/$b
	done
	# reset + wps: LOG ONLY. The stock OpenWrt reset script reboots on a short press and factory-resets after 5 s.
	for b in reset wps; do
		{
			echo '#!/bin/sh'
			echo '# N4 run 6 (RAM-test image only): log the button, nothing else (no reboot, no factory reset, no WPS).'
			echo "echo \"\$(cut -d' ' -f1 /proc/uptime) rc.button $b action=\$ACTION seen=\$SEEN\" >> $B"
			echo "logger -t n4button \"$b \$ACTION seen=\$SEEN\""
			echo 'exit 0'
		} > /etc/rc.button/$b
		chmod 755 /etc/rc.button/$b
	done
	# BTN_0 (LIGHT): log, then the original script (toggles the logo light = visible feedback)
	{
		echo '#!/bin/sh'
		echo "echo \"\$(cut -d' ' -f1 /proc/uptime) rc.button BTN_0 action=\$ACTION seen=\$SEEN\" >> $B"
		echo "logger -t n4button \"BTN_0 \$ACTION seen=\$SEEN\""
		echo '[ -x /tmp/n4_rcbutton_orig/BTN_0 ] && exec /tmp/n4_rcbutton_orig/BTN_0'
		echo 'exit 0'
	} > /etc/rc.button/BTN_0
	chmod 755 /etc/rc.button/BTN_0
	# any other button name (hotplug-call path; hotplug.d files are SOURCED -> no exit in this file)
	echo "echo \"\$(cut -d' ' -f1 /proc/uptime) hotplug button=\$BUTTON action=\$ACTION seen=\$SEEN\" >> $B" > /etc/hotplug.d/button/00-n4log
	echo "$(upt) button log armed (reset/wps = log only, BTN_0 = log + original light toggle)" >> $B
	{ echo "--- input devices"; cat /proc/bus/input/devices; echo "--- rc.button"; ls -l /etc/rc.button; } >> $D/e8_buttons_setup.txt 2>&1
}

# ---- E6 / E6b / E11 / E11b / E10: 5G data session by hand (ModemManager simple-connect + manual ip config)
# Method (minimal; no netifd proto involved, so nothing can call --set-allowed-modes):
#   mmcli simple-connect -> bearer -K data (interface, IPv4/IPv6 address/prefix, DNS, MTU) -> `ip addr add` +
#   `ip route replace default dev <netdev>` (raw-IP point-to-point link: no gateway/ARP needed) -> accept_ra=2 so a
#   carrier RA can add a /64 -> resolv.conf temporarily = bearer DNS -> tests -> everything undone in run6_modem_down.
#   (MBIM bearers report method "static"; a "dhcp" method would show up as an empty address in run6_summary.)
MODEM_OK=0; NET_OK=0; IF=""; RS=""; TSPID=""; TS_UP=0; TS_UNTIL=0; DL_URL=""
DL_URL1=${N4_DL_URL1:-http://speedtest.tele2.net/10MB.zip}    # plain HTTP: no certificate/clock dependency
DL_URL2=${N4_DL_URL2:-https://proof.ovh.net/files/10Mb.dat}  # HTTPS fallback (ca-bundle + libustream-mbedtls in the image)
dl() {     # dl <url> <seconds> <outfile>: timed download into nothing, records bytes + seconds + Mbit/s
	a=$(upt); n=$(timeout "$2" uclient-fetch -4 -q -O - "$1" 2>/tmp/n4_dl.err | wc -c); b=$(upt)
	res=$(awk -v a="$a" -v b="$b" -v n="$n" 'BEGIN { d = b - a; printf "bytes=%d secs=%.2f mbit_s=%.1f", n, d, (d > 0 ? n * 8 / d / 1e6 : 0) }')
	echo "download $1 $res err=$(head -c 300 /tmp/n4_dl.err | tr '\n' ' ')" >> $D/$3
	echo "$res"
}
run6_modem() {
	O=e6_modem.txt; NF=e6_net.txt
	have 170 "E6 modem detect" || return
	log "E6 start"
	# run 6: PCIe state before anything (modem power GPIO 27 + PCIe link). If the modem (17cb:0308) is missing,
	# try a late re-scan / controller rebind = what a normal flash boot will need (stock U-Boot drives GPIO 27 low).
	{ echo "### gpio27 / pcie before"; cat /sys/kernel/debug/gpio 2>/dev/null | grep -iE 'gpio-?27|modem' ; ls /sys/bus/pci/devices; cat /sys/bus/pci/devices/*/vendor /sys/bus/pci/devices/*/device 2>/dev/null | tr '\n' ' '; echo; } >> $D/$O 2>&1
	if ! grep -qs 0x0308 /sys/bus/pci/devices/*/device; then
		echo "### modem not on PCIe -> rescan" >> $D/$O
		echo 1 > /sys/bus/pci/rescan 2>>$D/$O; sleep 3
		if ! grep -qs 0x0308 /sys/bus/pci/devices/*/device && [ -e /sys/bus/platform/drivers/qcom-pcie/80000000.pcie ]; then
			echo "### rebind qcom-pcie 80000000.pcie" >> $D/$O
			echo 80000000.pcie > /sys/bus/platform/drivers/qcom-pcie/unbind 2>>$D/$O; sleep 2
			echo 80000000.pcie > /sys/bus/platform/drivers/qcom-pcie/bind 2>>$D/$O; sleep 5
		fi
		{ echo "### after retry"; ls /sys/bus/pci/devices; cat /sys/bus/pci/devices/*/device 2>/dev/null | tr '\n' ' '; echo; dmesg | grep -iE 'qcom-pcie|mhi|17cb' | tail -15; } >> $D/$O 2>&1
	fi
	i=0; while [ $i -lt 90 ]; do mmcli -L 2>/dev/null | grep -q '/Modem/' && break; sleep 5; i=$((i + 5)); done
	tm 15 $O mmcli -L
	NM=$(mmcli -L 2>/dev/null | grep -c '/Modem/')
	r6 "E6b: ModemManager lists $NM modem object(s) (waited ${i} s)"
	tm 10 $O sh -c 'ls -la /dev/wwan* 2>&1; ls /sys/class/wwan 2>&1; dmesg | grep -iE "mhi|wwan|mbim" | tail -30'
	if [ "$NM" -lt 1 ]; then
		r6 "E6: no modem in ModemManager -> data test skipped"
		tm 10 $O sh -c 'logread | grep -iE "modemmanager|mm " | tail -60'
		checkpoint e6_modem; return
	fi
	tm 20 $O mmcli -m any
	tm 15 $O mmcli -m any --signal-setup=5
	sleep 6
	tm 15 $O mmcli -m any --signal-get
	tm 5 $O sh -c 'uci -q show network | grep -E "proto=.(modemmanager|mbim|qmi)" || echo "no netifd modem interface configured (good: manual test)"'
	have 200 "E6 connect + tests" || { checkpoint e6_modem; return; }
	tm 95 $O mmcli -m any --simple-connect="apn=yes,ip-type=ipv4v6"; rc=$?
	if [ $rc -ne 0 ]; then
		r6 "E6: simple-connect apn=yes ipv4v6 rc=$rc -> retry ipv4 only"
		tm 65 $O mmcli -m any --simple-connect="apn=yes,ip-type=ipv4"; rc=$?
	fi
	r6 "E6: simple-connect rc=$rc"
	tm 15 $O mmcli -m any --signal-get
	timeout 15 mmcli -m any -K > /tmp/n4_m.kv 2>&1
	BP=""
	for k in 1 2 3 4; do
		p=$(kv "modem.generic.bearers.value[$k]" /tmp/n4_m.kv); [ -n "$p" ] || continue
		timeout 15 mmcli -b "$p" -K > /tmp/n4_b.kv 2>&1
		[ "$(kv bearer.status.connected /tmp/n4_b.kv)" = yes ] && { BP=$p; break; }
	done
	if [ -z "$BP" ]; then r6 "E6: no connected bearer"; checkpoint e6_modem; return; fi
	MODEM_OK=1
	tm 15 $O mmcli -b "$BP"
	mask < /tmp/n4_b.kv > $D/e6_bearer_kv.txt
	IF=$(kv bearer.status.interface /tmp/n4_b.kv)
	M4=$(kv bearer.ipv4-config.method /tmp/n4_b.kv); A4=$(kv bearer.ipv4-config.address /tmp/n4_b.kv)
	P4=$(kv bearer.ipv4-config.prefix /tmp/n4_b.kv); MTU=$(kv bearer.ipv4-config.mtu /tmp/n4_b.kv)
	D1=$(kv "bearer.ipv4-config.dns.value[1]" /tmp/n4_b.kv); D2=$(kv "bearer.ipv4-config.dns.value[2]" /tmp/n4_b.kv)
	M6=$(kv bearer.ipv6-config.method /tmp/n4_b.kv); A6=$(kv bearer.ipv6-config.address /tmp/n4_b.kv)
	P6=$(kv bearer.ipv6-config.prefix /tmp/n4_b.kv); G6=$(kv bearer.ipv6-config.gateway /tmp/n4_b.kv)
	[ -n "$MTU" ] || MTU=$(kv bearer.ipv6-config.mtu /tmp/n4_b.kv)
	case "$IF" in wwan*) TTLM=yes ;; *) TTLM=NO ;; esac
	r6 "E11b: modem data netdev = '$IF' (TTL rule oifname \"wwan*\" matches: $TTLM)"
	r6 "E6: bearer ipv4 method=$M4 addr=$A4/$P4 mtu=$MTU dns=$D1 $D2 | ipv6 method=$M6 addr=$A6/$P6 gw=$G6"
	if [ -z "$IF" ] || [ ! -d "/sys/class/net/$IF" ]; then r6 "E6: netdev '$IF' missing"; checkpoint e6_modem; return; fi
	{
		echo "### manual netdev config of $IF"
		echo 2 > /proc/sys/net/ipv6/conf/$IF/accept_ra
		echo 0 > /proc/sys/net/ipv6/conf/$IF/disable_ipv6
		[ -n "$MTU" ] && ip link set "$IF" mtu "$MTU"
		ip link set "$IF" up
		ip -4 addr flush dev "$IF"
		[ -n "$A4" ] && ip addr add "$A4/${P4:-32}" dev "$IF"
		[ -n "$A4" ] && ip route replace default dev "$IF" metric 5
		[ -n "$A6" ] && ip -6 addr add "$A6/${P6:-64}" dev "$IF"
		ip -6 route replace default dev "$IF" metric 5
		RS=$(readlink -f /etc/resolv.conf); cp -p "$RS" /tmp/n4_resolv.bak
		{ for d in $D1 $D2; do echo "nameserver $d"; done; echo "nameserver 1.1.1.1"; } > "$RS"
		echo "resolv.conf ($RS) temporarily = bearer DNS + 1.1.1.1"
	} >> $D/$NF 2>&1
	sleep 8    # room for a carrier router advertisement (IPv6 /64)
	tm 20 $NF ping -c 3 -W 3 1.1.1.1 && NET_OK=1
	r6 "E6: ping 1.1.1.1 over $IF: $( [ $NET_OK = 1 ] && echo OK || echo FAIL)"
	tm 20 $NF sh -c 'ping6 -c 3 -W 3 2606:4700:4700::1111 2>/dev/null || ping -6 -c 3 -W 3 2606:4700:4700::1111'
	r6 "E11: ping6 2606:4700:4700::1111: $( [ $rc = 0 ] && echo OK || echo "FAIL rc=$rc")"
	tm 10 $NF nslookup speedtest.tele2.net
	tm 10 $NF ip -4 addr show dev "$IF"
	tm 10 $NF ip route
	tm 10 $NF ip -6 addr
	tm 10 $NF ip -6 route
	tm 5 $NF cat /proc/net/if_inet6
	r6 "E11: $IF IPv6 global addrs: $(ip -6 addr show dev "$IF" scope global 2>/dev/null | awk '/inet6/{printf "%s ", $2}')| routes on $IF: $(ip -6 route 2>/dev/null | grep "dev $IF" | grep -v '^fe80' | awk '{printf "%s; ", $1}')"
	tm 5 $NF sh -c 'for n in /sys/class/net/*; do echo "${n##*/} type=$(cat $n/type) driver=$(basename "$(readlink -f $n/device/driver 2>/dev/null)" 2>/dev/null)"; done'
	if [ "$NET_OK" = 1 ] && have 70 "E10 download"; then
		# run 7: run 6 got http "Operation not permitted" and https "SSL verify error" (clock 1970).
		# -> set the clock first, record the firewall + routing state, then try IPv4 http, then https.
		{ echo "### date before: $(date)"; timeout 20 ntpd -q -n -p 162.159.200.1 -p 216.239.35.0 2>&1; echo "### date after: $(date)";
		  echo "### ip -4 route"; ip -4 route; echo "### ip -6 route"; ip -6 route | head -20;
		  echo "### nft output/forward chains"; nft list chain inet fw4 output 2>&1 | head -40; nft list ruleset 2>&1 | grep -n -iE "reject|drop" | head -40; } >> $D/e6_download.txt 2>&1
		res=$(dl "$DL_URL1" 60 e6_download.txt); DL_URL=$DL_URL1
		case "$res" in "bytes="[0-9]" "*|"bytes="[0-9][0-9]" "*|"bytes="[0-9][0-9][0-9]" "*)
			if have 70 "E10 download https fallback"; then res=$(dl "$DL_URL2" 60 e6_download.txt); DL_URL=$DL_URL2; fi ;;
		esac
		r6 "E10: download $DL_URL $res"
		# run 8: 4 parallel streams (single stream gave 25 Mbit/s in run 7; stock baseline 185-240 Mbit/s multi-stream)
		if have 80 "E10m multi-stream"; then
			a=$(upt)
			# run 8c bug: a bare `wait` also waited for the 1200 s hard-guard job -> script stuck until the guard reboot.
			# Wait only for the 4 download PIDs.
			MSP=""
			for k in 1 2 3 4; do ( timeout 45 uclient-fetch -4 -q -O - "$DL_URL2" 2>/dev/null | wc -c > /tmp/n4_ms.$k ) & MSP="$MSP $!"; done
			wait $MSP; b=$(upt)
			n=0; for k in 1 2 3 4; do n=$((n + $(cat /tmp/n4_ms.$k 2>/dev/null || echo 0))); rm -f /tmp/n4_ms.$k; done
			res=$(awk -v a="$a" -v b="$b" -v n="$n" 'BEGIN { d = b - a; printf "streams=4 bytes=%d secs=%.2f mbit_s=%.1f", n, d, (d > 0 ? n * 8 / d / 1e6 : 0) }')
			echo "multi-stream $DL_URL2 $res" >> $D/e6_download.txt
			r6 "E10m: $res (CPU idle during test: $(awk '{print $1}' /proc/loadavg) load)"
		fi
		# run 8e: HTTP EPERM diagnosis v2 (run 8d: output policy accept, Tailscale ip rules fwmark 0x80000 + table 52 present)
		{ echo "### http EPERM probe v2"; timeout 10 uclient-fetch -4 -O /dev/null "$DL_URL1" 2>&1 | tail -2
		  echo "### http by IP (1.1.1.1:80)"; timeout 10 uclient-fetch -4 -O /dev/null http://1.1.1.1/ 2>&1 | tail -2
		  echo "### http to port 8080 (portquiz.net)"; timeout 10 uclient-fetch -4 -O /dev/null http://portquiz.net:8080/ 2>&1 | tail -2
		  echo "### ip route get 1.1.1.1 / mark 0x80000"; ip route get 1.1.1.1; ip route get 1.1.1.1 mark 0x80000 2>&1
		  echo "### tailscaled running?"; pidof tailscaled || echo no
		  echo "### ip rule"; ip rule
		  echo "### env proxies"; env | grep -i proxy || echo none
		  echo "### tailscale stop, then retry"; /etc/init.d/tailscale stop 2>&1; sleep 3; pidof tailscaled || echo stopped
		  ip rule; timeout 10 uclient-fetch -4 -O /dev/null "$DL_URL1" 2>&1 | tail -2
		  echo "### retry with fw4 stopped (restored right after)"; fw4 -q stop 2>&1; timeout 10 uclient-fetch -4 -O /dev/null "$DL_URL1" 2>&1 | tail -2; fw4 -q start 2>&1; echo fw4 restarted
		} >> $D/e6_download.txt 2>&1
		tm 20 nft_full.txt nft list ruleset
	fi
	if have 50 "E11b fw4 reload"; then
		tm 40 $NF fw4 reload
		tm 10 $NF sh -c 'ls -l /etc/nftables.d/; nft list ruleset | grep -A3 suncomm_ttl'
		tm 10 $NF nft list chain inet fw4 suncomm_ttl
		r6 "E11b: suncomm_ttl chain loaded: $(nft list chain inet fw4 suncomm_ttl >/dev/null 2>&1 && echo yes || echo NO); netdev $IF matches wwan*: $TTLM"
	fi
	log "E6 done (net ok=$NET_OK)"
	checkpoint e6_modem
}

# ---- optional live access: Tailscale (userspace) over the 5G link, only if the coordinator put a state file in the image.
# Never `tailscale logout` (it would invalidate the node key that the stock firmware also uses).
run6_ts_start() {
	O=ts.txt
	[ "$NET_OK" = 1 ] || { r6 "TS: skipped (no 5G data)"; return; }
	[ -f /etc/n4/tailscaled.state ] || { r6 "TS: skipped (no /etc/n4/tailscaled.state in the image)"; return; }
	command -v tailscaled >/dev/null 2>&1 && command -v tailscale >/dev/null 2>&1 || { r6 "TS: skipped (binaries missing)"; return; }
	have 120 "Tailscale start" || return
	tm 20 $O /etc/init.d/tailscale stop      # the image's own tailscaled (kernel tun, not logged in) must not compete
	tailscaled --state=/etc/n4/tailscaled.state --socket=/var/run/n4ts.sock --tun=userspace-networking --port=0 \
		> /tmp/n4_tailscaled.log 2>&1 </dev/null &
	TSPID=$!
	sleep 3
	tm 75 $O tailscale --socket=/var/run/n4ts.sock up --reset --accept-dns=false --hostname=suncomm-o2-ramtest --timeout=60s; rc=$?
	TSIP=$(timeout 10 tailscale --socket=/var/run/n4ts.sock ip -4 2>/dev/null | head -1)
	tm 15 $O tailscale --socket=/var/run/n4ts.sock status --self=true --peers=false
	[ $rc = 0 ] && [ -n "$TSIP" ] && TS_UP=1
	TS_UNTIL=$(( $(el) + N4_TS_KEEP ))
	r6 "TS: up rc=$rc ip=$TSIP pid=$TSPID; window until elapsed ${TS_UNTIL} s (ssh root@$TSIP or suncomm-o2-ramtest)"
	checkpoint ts_up
}
run6_ts_wait() {   # hold the window open (thermal + Wi-Fi already ran inside it); capped so disconnect/reset/final still fit
	[ "$TS_UP" = 1 ] || return
	END=$TS_UNTIL; CAP=$(( N4_LIMIT - N4_RESERVE - 60 ))
	[ "$N4_RESETTEST" = 1 ] && CAP=$(( CAP - 70 ))
	[ "$END" -gt "$CAP" ] && END=$CAP
	log "TS window: waiting until elapsed $END s (now $(el) s)"
	while [ "$(el)" -lt "$END" ]; do sleep 5; done
	tm 10 ts.txt tailscale --socket=/var/run/n4ts.sock status --self=true --peers=false
	r6 "TS: window closed at elapsed $(el) s"
}

# ---- E9 / E10: temperatures + CPU frequency every 5 s for 60 s under 2 busy loops (+ download loop if 5G is up)
run6_thermal() {
	O=e9_thermal.txt
	have 75 "E9 thermal+load" || return
	log "E9 start"
	{
		echo "--- cpufreq before"
		for c in /sys/devices/system/cpu/cpufreq/policy*; do echo "${c##*/} gov=$(cat $c/scaling_governor 2>&1) cur=$(cat $c/scaling_cur_freq 2>&1) min=$(cat $c/scaling_min_freq 2>&1) max=$(cat $c/scaling_max_freq 2>&1) avail=$(cat $c/scaling_available_frequencies 2>&1)"; cat $c/stats/time_in_state 2>/dev/null; done
		echo "--- trip points"
		for z in /sys/class/thermal/thermal_zone*; do echo "${z##*/} $(cat $z/type) policy=$(cat $z/policy 2>/dev/null) trips: $(cat $z/trip_point_*_temp 2>/dev/null | tr '\n' ' ')"; done
		echo "--- /proc/stat before"; grep '^cpu' /proc/stat
	} >> $D/$O 2>&1
	timeout 60 sh -c 'while :; do :; done' </dev/null >/dev/null 2>&1 & L1=$!
	timeout 60 sh -c 'while :; do :; done' </dev/null >/dev/null 2>&1 & L2=$!
	L3=""; RX0=""
	if [ "$NET_OK" = 1 ] && [ -n "$DL_URL" ]; then
		RX0=$(cat /sys/class/net/$IF/statistics/rx_bytes)
		timeout 60 sh -c "while :; do uclient-fetch -q -O /dev/null '$DL_URL' || sleep 1; done" </dev/null >/dev/null 2>&1 & L3=$!
	fi
	MAXT=0; i=0
	while [ $i -le 60 ]; do
		line="t=$i"
		for z in /sys/class/thermal/thermal_zone*; do
			v=$(cat $z/temp 2>/dev/null); line="$line $(cat $z/type 2>/dev/null)=$v"
			[ -n "$v" ] && [ "$v" -gt "$MAXT" ] 2>/dev/null && MAXT=$v
		done
		line="$line freq=$(cat /sys/devices/system/cpu/cpu*/cpufreq/scaling_cur_freq 2>/dev/null | tr '\n' ',') load=$(cut -d' ' -f1-3 /proc/loadavg)"
		echo "$line" >> $D/$O
		sleep 5; i=$((i + 5))
	done
	wait $L1 $L2 $L3 2>/dev/null     # explicit pids only (a bare `wait` would wait for the 1200 s guard)
	RATE=""
	if [ -n "$RX0" ]; then
		RX1=$(cat /sys/class/net/$IF/statistics/rx_bytes)
		RATE=$(awk -v a="$RX0" -v b="$RX1" 'BEGIN { printf "%.1f", (b - a) * 8 / 65 / 1e6 }')
	fi
	{ echo "--- /proc/stat after"; grep '^cpu' /proc/stat; echo "--- time_in_state after"; cat /sys/devices/system/cpu/cpufreq/policy*/stats/time_in_state 2>/dev/null; } >> $D/$O 2>&1
	r6 "E9: max zone temp under 60 s load = $MAXT milli-C; cpu0 freq now $(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq 2>/dev/null); E10 download loop on $IF avg ${RATE:-n/a} Mbit/s"
	checkpoint e9_thermal
}

# ---- E7 / E7b / E7c: radios, then the 5 GHz radio on ch 128 HE80 (DFS) as WPA2 AP with the SAME test key as the
#      2.4 GHz test AP from 99-ramtest (never an open AP; the key is read from uci and never written to a result file)
run6_wifi() {
	O=e7_wifi.txt
	have 200 "E7 Wi-Fi 5 GHz DFS" || return
	log "E7 start"
	tm 10 $O iw dev
	tm 10 $O iwinfo
	tm 10 $O ubus call iwinfo devices
	tm 15 $O wifi status
	tm 5 $O sh -c "uci -q show wireless | sed 's/\.key=.*/.key=<masked>/'"
	R5=""; R2=""
	for r in $(uci -q show wireless | sed -n "s/^wireless\.\([^.=]*\)=wifi-device$/\1/p"); do
		case "$(uci -q get wireless.$r.band)" in 5g) R5=$r ;; 2g) R2=$r ;; esac
	done
	if [ -z "$R5" ]; then r6 "E7: no 5 GHz radio in /etc/config/wireless (QCN6122 not detected?)"; checkpoint e7_wifi; return; fi
	WKEY=$(uci -q get wireless.default_$R2.key)
	if [ -z "$WKEY" ]; then r6 "E7b: no test key on the 2.4 GHz AP -> 5 GHz AP NOT configured (open AP not allowed)"; checkpoint e7_wifi; return; fi
	uci set wireless.$R5.disabled='0'; uci set wireless.$R5.country='MY'
	uci set wireless.$R5.channel='128'; uci set wireless.$R5.htmode='HE80'
	IF5C=default_$R5
	uci -q get wireless.$IF5C >/dev/null || { uci set wireless.$IF5C=wifi-iface; uci set wireless.$IF5C.device=$R5; }
	uci set wireless.$IF5C.mode='ap'; uci set wireless.$IF5C.network='lan'; uci set wireless.$IF5C.ssid='Suncomm-TEST5'
	uci set wireless.$IF5C.encryption='psk2'; uci set wireless.$IF5C.key="$WKEY"; uci set wireless.$IF5C.disabled='0'
	# run 8/8b: with the 2.4 GHz AP up the board reset silently after ~1-2 min -> 2.4 GHz AP only in the final soak (run8_soak24)
	WKEY=""
	uci commit wireless
	tm 40 $O wifi reload
	IF5=""; S5=""; F5=""; i=0
	while [ $i -le 90 ]; do
		for h in $(ubus list 'hostapd.*' 2>/dev/null); do
			js=$(timeout 5 ubus call "$h" get_status 2>/dev/null)
			fq=$(echo "$js" | jsonfilter -e '@.freq' 2>/dev/null); st=$(echo "$js" | jsonfilter -e '@.status' 2>/dev/null)
			[ -n "$fq" ] && [ "$fq" -ge 5000 ] 2>/dev/null && { IF5=${h#hostapd.}; S5=$st; F5=$fq; }
		done
		echo "cac-poll t=$i if5=$IF5 freq=$F5 status=$S5" >> $D/$O
		[ "$S5" = ENABLED ] && break
		sleep 5; i=$((i + 5))
	done
	r6 "E7b: 5 GHz AP '$IF5' freq=$F5 status=$S5 after ${i} s (ch 128 HE80; CAC 60 s expected)"
	tm 10 $O sh -c "logread | grep -iE 'DFS|CAC|radar' | tail -40"
	tm 10 $O sh -c "dmesg | grep -iE 'ath11k|dfs|radar|cac' | tail -40"
	if [ -n "$IF5" ]; then
		tm 10 $O iw dev "$IF5" info
		tm 10 $O ubus call "hostapd.$IF5" get_status
		tm 10 $O ubus call iwinfo info "{\"device\":\"$IF5\"}"
		PHY5=$(iw dev "$IF5" info 2>/dev/null | awk '/wiphy/{print "phy"$2}')
		[ -n "$PHY5" ] && tm 15 $O iw phy "$PHY5" channels     # per-channel DFS state + CAC time
		tm 30 $O iw dev "$IF5" survey dump
	fi
	# run 8: 2.4 GHz AP state + tx power of both APs (T10: regulatory limit MY) + MAC prefix only
	IF2=""; S2=""
	for h in $(ubus list 'hostapd.*' 2>/dev/null); do
		js=$(timeout 5 ubus call "$h" get_status 2>/dev/null)
		fq=$(echo "$js" | jsonfilter -e '@.freq' 2>/dev/null)
		[ -n "$fq" ] && [ "$fq" -lt 3000 ] 2>/dev/null && { IF2=${h#hostapd.}; S2=$(echo "$js" | jsonfilter -e '@.status' 2>/dev/null); }
	done
	r6 "E7c: 2.4 GHz AP '$IF2' status=$S2"
	for ifn in $IF2 $IF5; do
		txp=$(iw dev "$ifn" info 2>/dev/null | awk '/txpower/{print $2" "$3}')
		mac=$(cat /sys/class/net/$ifn/address 2>/dev/null | cut -c1-8)
		r6 "E7d: $ifn txpower=$txp mac_prefix=$mac"
	done
	tm 10 $O iw reg get
	tm 10 $O iw dev
	tm 15 $O wifi status
	r6 "E7: interfaces now: $(iw dev 2>/dev/null | awk '/Interface/{printf "%s ", $2}')"
	checkpoint e7_wifi
}

# ---- undo the manual 5G config, stop Tailscale (no logout), disconnect
run6_modem_down() {
	[ "$MODEM_OK" = 1 ] || return
	if [ -n "$TSPID" ]; then kill "$TSPID" 2>/dev/null; sleep 2; tail -80 /tmp/n4_tailscaled.log > $D/ts_daemon_tail.txt 2>&1; r6 "TS: tailscaled stopped (no logout)"; fi
	{
		[ -n "$RS" ] && [ -f /tmp/n4_resolv.bak ] && cp -p /tmp/n4_resolv.bak "$RS"
		ip route del default dev "$IF"
		ip -6 route del default dev "$IF"
		ip addr flush dev "$IF"; ip link set "$IF" down
	} >> $D/e6_net.txt 2>&1
	tm 40 e6_modem.txt mmcli -m any --simple-disconnect; rc=$?
	r6 "E6: simple-disconnect rc=$rc"
	checkpoint e6_down
}

# ---- E3b (OPTIONAL, N4_RESETTEST=1): which GPIO resets the RTL8367S switch (33 or 39)?
# Runs LAST (after every switch/LAN/WAN check is recorded) because it unbinds the switch driver and may reset the chip.
# Access path = the Realtek MDIO indirect protocol used by realtek-mdio (rtl8365mb) and the vendor driver on the switch's
# MDIO address 0x1d: START(29)=0xFFFF before each step; CTRL0(31)=0x000E; ADDR(23)=reg; then READ: CTRL1(21)=0x0001,
# DATA_READ(25) / WRITE: DATA_WRITE(24)=val, CTRL1(21)=0x0003.
# Gate: chip id via the driver's own probe sequence (0x13C2=0x0249, read 0x1300, 0x13C2=0) must read 0x6642, else no
# writes and no pulses. Markers:
#   (a) read-only: registers the driver programmed (family D, patch 946): MAC_FORCE(6)=0x12C6, MAC_FORCE_EN(6)=0x12CE,
#       MAC_FORCE_EN(7)=0x12CF, SDS0_MISC=0x1D11 -> a chip reset returns them to power-on defaults.
#   (b) written: MAC_FORCE(2)=0x12C2 := 0x0046, only if MAC_FORCE_EN(2)=0x12CA reads 0. Port 2 has no socket and a force
#       value without its force-enable is inert; a reset clears it to 0. Restored afterwards if it was not cleared.
# GPIO pulse: line must read HIGH first (else no pulse), output-high (no glitch), low ~50 ms, high, direction restored.
run6_resettest() {
	O=e3b_reset.txt
	[ "$N4_RESETTEST" = 1 ] || { r6 "E3b: skipped (N4_RESETTEST=0; set it in /etc/n4/n4auto.conf to run)"; return; }
	have 70 "E3b reset test" || return
	command -v mdio >/dev/null 2>&1 || { r6 "E3b: mdio tool missing"; return; }
	log "E3b start"
	SWA=0x1d
	[ -e /sys/kernel/debug/gpio ] || mount -t debugfs none /sys/kernel/debug 2>/dev/null
	tm 10 $O cat /sys/kernel/debug/gpio
	tm 10 $O ip -br link
	tm 10 $O sh -c 'mdio 2>&1; mdio -h 2>&1 | head -30'
	DEV=$(ls -d /sys/bus/mdio_bus/devices/*:1d 2>/dev/null | head -1)
	echo "switch device: ${DEV:-none}" >> $D/$O
	if [ -n "$DEV" ] && [ -e "$DEV/driver" ]; then
		DRV=$(readlink -f "$DEV/driver")
		echo "unbinding ${DEV##*/} from $DRV (the driver must not use the bus during the test)" >> $D/$O
		echo "${DEV##*/}" > "$DRV/unbind" 2>> $D/$O
		sleep 2
	fi
	mw() { timeout 5 mdio "$BUS" phy $SWA raw "$1" "$2" >/dev/null 2>&1; }
	mr() { timeout 5 mdio "$BUS" phy $SWA raw "$1" 2>/dev/null | awk '{ for (i = 1; i <= NF; i++) if ($i ~ /^0x[0-9a-fA-F]+$/) v = $i } END { print tolower(v) }'; }
	swrd() { mw 29 0xffff && mw 31 0x000e && mw 29 0xffff && mw 23 "$1" && mw 29 0xffff && mw 21 0x0001 && mw 29 0xffff && mr 25; }
	swwr() { mw 29 0xffff && mw 31 0x000e && mw 29 0xffff && mw 23 "$1" && mw 29 0xffff && mw 24 "$2" && mw 29 0xffff && mw 21 0x0003; }
	chipid() { swwr 0x13c2 0x0249; v=$(swrd 0x1300); swwr 0x13c2 0x0000; echo "$v"; }
	BUS=""
	for b in $(mdio 2>/dev/null | awk '{ sub(/^!/, "", $1); print $1 }'); do
		case "$b" in *mdio*) ;; *) continue ;; esac
		BUS=$b; id=$(chipid); echo "bus $b addr $SWA chip id read: '$id'" >> $D/$O
		[ "$id" = 0x6642 ] && break; BUS=""
	done
	if [ -z "$BUS" ]; then r6 "E3b: chip id 0x6642 not readable via mdio-tools -> no writes, no pulses (see $O)"; checkpoint e3b_reset; return; fi
	snap() { echo "$1: id=$(chipid) F6=$(swrd 0x12c6) FE6=$(swrd 0x12ce) FE7=$(swrd 0x12cf) SDS0=$(swrd 0x1d11) F2=$(swrd 0x12c2) FE2=$(swrd 0x12ca)" >> $D/$O; }
	snap "before"
	F2ORIG=$(swrd 0x12c2); WMARK=0
	setmark() {
		WMARK=0
		[ "$(swrd 0x12ca)" = 0x0000 ] || { echo "FE2 not 0 -> no written marker" >> $D/$O; return; }
		swwr 0x12c2 0x0046; [ "$(swrd 0x12c2)" = 0x0046 ] && WMARK=1
		echo "written marker 0x12C2=0x0046 read-back ok=$WMARK" >> $D/$O
	}
	GB=""
	for c in /sys/class/gpio/gpiochip*; do
		[ -f "$c/label" ] || continue
		case "$(cat $c/label)" in *1000000.pinctrl*|*pinctrl*|*tlmm*) [ "$(cat $c/ngpio)" -ge 47 ] && { GB=$(cat $c/base); break; } ;; esac
	done
	echo "gpio chips: $(for c in /sys/class/gpio/gpiochip*; do printf '%s:%s:%s:%s ' "${c##*/}" "$(cat $c/label 2>/dev/null)" "$(cat $c/base 2>/dev/null)" "$(cat $c/ngpio 2>/dev/null)"; done) tlmm base=$GB" >> $D/$O
	if [ -z "$GB" ] || [ ! -w /sys/class/gpio/export ]; then r6 "E3b: legacy GPIO sysfs not available (base='$GB') -> no pulses"; snap "end"; checkpoint e3b_reset; return; fi
	pulse() {
		g=$1; n=$((GB + g)); P=/sys/class/gpio/gpio$n
		[ -d $P ] || echo $n > /sys/class/gpio/export 2>> $D/$O || { echo "gpio $g ($n): export failed (claimed?)" >> $D/$O; return 1; }
		d0=$(cat $P/direction); v0=$(cat $P/value)
		echo "gpio $g ($n) before: dir=$d0 value=$v0" >> $D/$O
		if [ "$v0" != 1 ]; then echo "gpio $g reads low -> no pulse" >> $D/$O; echo $n > /sys/class/gpio/unexport; return 1; fi
		echo high > $P/direction; echo 0 > $P/value
		sleep 0.05 2>/dev/null || usleep 50000 2>/dev/null || sleep 1
		echo 1 > $P/value
		[ "$d0" = in ] && echo in > $P/direction
		echo "gpio $g after: dir=$(cat $P/direction) value=$(cat $P/value) (pulsed low at $(upt))" >> $D/$O
		echo $n > /sys/class/gpio/unexport
		return 0
	}
	RES=""
	for g in 33 39; do
		setmark
		snap "gpio $g pre"
		if pulse $g; then
			sleep 1; snap "gpio $g +1s"; sleep 2; snap "gpio $g +3s"
			if [ "$WMARK" = 1 ] && [ "$(swrd 0x12c2)" != 0x0046 ]; then RES="$RES gpio$g=CLEARED(switch-reset)"; else RES="$RES gpio$g=kept(wmark=$WMARK)"; fi
		else
			RES="$RES gpio$g=no-pulse"
		fi
		[ "$g" = 39 ] && tm 20 $O mdio "$BUS"     # WAN PHY still present / ID after the GPIO 39 pulse
	done
	[ "$(swrd 0x12c2)" = 0x0046 ] && swwr 0x12c2 "${F2ORIG:-0x0000}"
	snap "end"
	tm 10 $O sh -c 'dmesg | tail -30'
	r6 "E3b: marker test on bus $BUS:$RES (read-only markers before/after in $O)"
	checkpoint e3b_reset
}

nand_probe
buttons_install
checkpoint boot

# ---- 2. settle
# run 8b: flight recorder. Run 8 rebooted by itself during the settle wait (last saved state = "boot" at 34 s),
# so save dmesg + logread to the NAND testlog every N4_FLIGHT s (NAND only, no NOR write) to catch the last
# seconds before any unexpected reset.
flight_snap() {   # flight_snap <tag>: one line + dmesg/logread, saved to the NAND testlog (no NOR write)
	echo "flight $1 $(cut -d' ' -f1 /proc/uptime) load $(cut -d' ' -f1-3 /proc/loadavg) memfree_kb $(awk '/MemAvailable/{print $2}' /proc/meminfo) ap24=$([ -d /sys/class/net/phy0-ap0 ] && echo up || echo down)" >> $D/flight.txt
	dmesg > $D/dmesg_now.txt 2>&1; logread > $D/logread_now.txt 2>&1
	if [ "${N4_NAND:-1}" = 1 ]; then
		pack; write_testlog >/dev/null 2>&1
		[ -e /sys/class/ubi/ubi1 ] && { ubidetach -d 1 >> $W 2>&1; sleep 1; }
	fi
}
FLIGHT=${N4_FLIGHT:-10}; FT=0
while [ "$FT" -lt "$SETTLE" ]; do
	sleep "$FLIGHT"; FT=$((FT + FLIGHT))
	flight_snap "settle+$FT"
	if [ "$FT" = "${N4_24AT:-60}" ]; then   # run 8e: 2.4 GHz AP ~1.5 min after boot (8/8b: at boot -> reset; 8d: at 567 s -> OK)
		for r in $(uci -q show wireless | sed -n "s/^wireless\.\([^.=]*\)=wifi-device$/\1/p"); do
			[ "$(uci -q get wireless.$r.band)" = 2g ] && { uci set wireless.$r.disabled='0'; uci set wireless.default_$r.disabled='0'; }
		done
		uci commit wireless; timeout 40 wifi reload >/dev/null 2>&1
		log "E7f: 2.4 GHz AP enabled during settle (uptime $(cut -d' ' -f1 /proc/uptime))"
		echo "E7f-on $(cut -d' ' -f1 /proc/uptime)" >> $D/flight.txt
	fi
done
log "settle done"
checkpoint settled

# ---- 3. checks (each one time-limited so a stuck tool cannot block the rest)
t() { secs=$1; out=$2; shift 2; echo "### $*" >> $D/$out; timeout "$secs" "$@" >> $D/$out 2>&1; echo "### rc=$?" >> $D/$out; }
for p in base switch wan modem wifi leds thermal; do
	log "p7 part $p start"
	timeout 180 sh $CHECKS $p > $D/p7_$p.txt 2>&1
	log "p7 part $p rc=$?"
	checkpoint "p7_$p"
done

# extras: Wi-Fi survey/scan on every radio interface (the test AP radio included)
for i in $(iw dev 2>/dev/null | awk '/Interface/{print $2}'); do
	t 20 wifi_extra.txt iw dev "$i" info
	t 30 wifi_extra.txt iw dev "$i" survey dump
	t 60 wifi_extra.txt iw dev "$i" scan ap-force
	t 20 wifi_extra.txt iw dev "$i" station dump
done
t 20 wifi_extra.txt iw phy
t 20 wifi_extra.txt iw reg get
if command -v openssl >/dev/null 2>&1; then
	t 60 crypto.txt openssl speed -seconds 2 aes-256-gcm
else
	echo "openssl not in image (openssl-util not selected)" > $D/crypto.txt
fi
t 20 crypto.txt cat /proc/crypto
t 10 system.txt cat /proc/interrupts
t 10 system.txt ubus call system board
t 10 system.txt ubus call system info
t 10 system.txt cat /proc/cmdline
t 10 system.txt cat /proc/cpuinfo
t 10 system.txt cat /proc/meminfo
t 10 system.txt cat /proc/mtd
t 10 system.txt lsmod
t 10 system.txt ps w
t 10 system.txt ip addr
t 10 system.txt ip route
t 10 system.txt sh -c 'cat /sys/module/qcom_scm/parameters/download_mode'
t 10 watchdog.txt sh -c 'for f in /sys/class/watchdog/watchdog*/*; do [ -f "$f" ] && echo "$f: $(cat "$f" 2>&1)"; done'
t 10 watchdog.txt sh -c 'dmesg | grep -iE "wdt|watchdog"'
t 20 dmesg_full.txt dmesg
t 20 logread_full.txt logread
checkpoint extras

# ---- run 9 plan (N4_PLAN=r9 in /etc/n4/n4auto.conf): own sequence + reboot (notes/tools/n4auto/run9.inc.sh)
case "${N4_PLAN:-}" in r9|r10|r11|r12|r13|r14|r15|r16|r17|r18|r19|r20|r21|r22|r24|r25|r26|r27) [ -f /usr/share/n4/run9.inc.sh ] && { . /usr/share/n4/run9.inc.sh; run${N4_PLAN#r}_main; } ;; esac

# ---- run 6 sequence (order = value; the Tailscale window spans thermal + Wi-Fi, so it costs little extra time)
log "run 6 start (elapsed $(el) s, limit $N4_LIMIT s, resettest=$N4_RESETTEST)"
r6 "run 6 start: elapsed $(el) s; resettest=$N4_RESETTEST; ts state file: $( [ -f /etc/n4/tailscaled.state ] && echo present || echo absent)"
run6_modem
run6_ts_start
run6_thermal
run6_wifi
run6_ts_wait
run6_modem_down
run6_resettest
r6 "run 6 end: elapsed $(el) s"
log "checks done"
checkpoint final

# ---- run 8c: 2.4 GHz AP soak LAST (runs 8/8b reset silently ~1-2 min after the 2.4 GHz AP came up at boot).
# Everything above is already saved; if the board resets here, flight.txt shows how long the AP lived.
run8_soak24() {
	have 260 "E7e 2.4 GHz soak" || return
	R2=""
	for r in $(uci -q show wireless | sed -n "s/^wireless\.\([^.=]*\)=wifi-device$/\1/p"); do
		[ "$(uci -q get wireless.$r.band)" = 2g ] && R2=$r
	done
	[ -n "$R2" ] || { r6 "E7e: no 2.4 GHz radio"; return; }
	uci set wireless.$R2.disabled='0'; uci set wireless.default_$R2.disabled='0'; uci commit wireless
	tm 40 e7e_soak.txt wifi reload
	r6 "E7e: 2.4 GHz AP enabled for a ${N4_SOAK:-180} s soak (uptime $(cut -d' ' -f1 /proc/uptime))"
	flight_snap "soak+0"
	ST=0
	while [ "$ST" -lt "${N4_SOAK:-180}" ]; do
		sleep 10; ST=$((ST + 10))
		if [ "$ST" = 40 ]; then
			for h in $(ubus list 'hostapd.*' 2>/dev/null); do
				js=$(timeout 5 ubus call "$h" get_status 2>/dev/null)
				fq=$(echo "$js" | jsonfilter -e '@.freq' 2>/dev/null); st=$(echo "$js" | jsonfilter -e '@.status' 2>/dev/null)
				ifn=${h#hostapd.}
				r6 "E7c/E7d: $ifn freq=$fq status=$st txpower=$(iw dev "$ifn" info 2>/dev/null | awk '/txpower/{print $2" "$3}') mac_prefix=$(cut -c1-8 /sys/class/net/$ifn/address 2>/dev/null)"
			done
			tm 10 e7e_soak.txt iw reg get
			tm 10 e7e_soak.txt iw dev
		fi
		flight_snap "soak+$ST"
	done
	r6 "E7e: 2.4 GHz AP soak survived ${ST} s"
	checkpoint e7e_soak
}
run8_soak24

# ---- 6. back to stock
sync
logger -t n4auto "rebooting"
reboot
sleep 60
reboot -f

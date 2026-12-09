#!/bin/bash
# One automatic freeze-hunt round (owner 2026-12-06: "test by yourself, restart, connect, test, fix ... without my permission").
# Same guarded spare-slot method as dress rehearsals DR4-DR11d (CLAUDE.md rule 5 exception + memory feedback-auto-test-loop):
#   stock checks -> guarded ubiformat mtd16 -> kernel read-back -> env_install_v2 (guarded) -> reboot
#   -> wait for OpenWrt + data -> load test from THIS PC (real Wi-Fi client) -> suncomm-switch stock
#   -> on stock: copy the black box (rootfs_data), APPSBLENV zeros (guarded), memwatch.
# Runs entirely on this PC; keeps going while the router's internet (and the PC's) is down.
#
#   bash notes/tools/auto_round.sh <name> <images dir> [load minutes] [upload streams]
#   e.g. bash notes/tools/auto_round.sh dr12 recon/openwrt_build_main/images_planb 12
#   PHONE=1 bash notes/tools/auto_round.sh <name> <images> 60   -> no PC load test; owner tests with her phone,
#        round goes back to stock when recon/<name>/done is created (or after 60 min)
#   MATRIX="A B C D" bash notes/tools/auto_round.sh <name> <images_nss> 3 2   -> Plan C settings matrix (suncomm-tune), 3 min each
#   OCWAIT=1 bash notes/tools/auto_round.sh <name> <images_nss_oc> 40   -> overclock ladder image: watch only, router returns to stock itself
# Output: recon/<name>/round.txt (step log), loadtest/, rootfs_data.ubifs.gz, ex/ (extracted black box)
set -u
cd /f/p-suncomm
NAME=$1; IMG=$2; MIN=${3:-12}; UP=${4:-0}   # UP = upload streams
OUT=recon/$NAME; mkdir -p $OUT; R=$OUT/round.txt
export MSYS_NO_PATHCONV=1
LOGW=recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md
say() { echo "$(date +%T) $*" | tee -a $R; }
stock() { ( unset SUNCOMM_PASS; SUNCOMM_VIA=auto python suncomm_run.py "$@" ); }
owrt()  { SUNCOMM_PASS=admin SUNCOMM_VIA=lan python suncomm_run.py "$@"; }
which_fw() {   # prints stock / openwrt / none
	k=$(stock --timeout 15 "uname -r" 2>/dev/null | tr -d '\r' | tail -1)
	[ "$k" = 4.4.60 ] && { echo stock; return; }
	k=$(owrt --timeout 15 "uname -r" 2>/dev/null | tr -d '\r' | tail -1)
	case "$k" in 6.*) echo openwrt;; *) echo none;; esac
}

F=$(ls $IMG/*factory.ubi); S=$(ls $IMG/*sysupgrade.bin)
M=$(md5sum < $F | cut -c1-32)
KS=$(tar -xOf $S --wildcards '*/kernel' | wc -c)
KH=$(tar -xOf $S --wildcards '*/kernel' | sha256sum | cut -c1-16)
say "=== round $NAME: image $F md5 $M kernel $KS bytes sha16 $KH, load $MIN min"

# RESUME=1: install already done (e.g. a stopped round); go straight to step 3. Always run a COPY of this script
# (cp to recon/<name>/): bash reads scripts while running, so editing the original mid-round is unsafe (2026-12-06).
if [ -z "${RESUME:-}" ]; then
# ---- 1. stock preflight ------------------------------------------------------------------------
P=$(stock "uname -r; cat /sys/class/ubi/ubi0/mtd_num; md5sum /dev/mtd10ro | cut -c1-8; ls /sys/class/ubi | grep -c ubi1" | tr -d '\r' | tr '\n' ' ')
say "preflight: $P"
[ "$P" = "4.4.60 17 fcd6bcb5 0 " ] || { say "PREFLIGHT FAILED - stop (nothing written)"; exit 1; }

# ---- 2. guarded install into the spare slot -----------------------------------------------------
python notes/tools/router_put.py "$F" /tmp/final.ubi >/dev/null || { say "UPLOAD FAILED - stop"; exit 1; }
W=$(stock --allow-write --timeout 400 "[ \"\$(uname -r)\" = 4.4.60 ] && [ \"\$(cat /sys/class/mtd/mtd16/name)\" = rootfs_1 ] && [ \"\$(cat /sys/class/mtd/mtd16/offset)\" = 524288 ] && [ \"\$(cat /sys/class/mtd/mtd16/bad_blocks)\" = 0 ] && [ \"\$(cat /sys/class/ubi/ubi0/mtd_num)\" = 17 ] && [ ! -e /sys/class/ubi/ubi1 ] && [ \"\$(md5sum < /tmp/final.ubi | cut -d' ' -f1)\" = $M ] && { ubiformat /dev/mtd16 -y -f /tmp/final.ubi >/tmp/ubif.log 2>&1; echo rc=\$?; } || echo 'GUARD FAILED - nothing written'" | tr -d '\r' | tail -1)
say "ubiformat: $W"
K=$(stock --allow-write --timeout 200 "ubiattach -m 16 -d 1 >/dev/null 2>&1; head -c $KS /dev/ubi1_0 | sha256sum | cut -c1-16; ubidetach -d 1 2>/dev/null; rm -f /tmp/final.ubi /tmp/ubif.log; true" | tr -d '\r' | tail -1)
say "kernel read-back $K (build $KH)"
[ "$W" = rc=0 ] && [ "$K" = "$KH" ] || { say "INSTALL CHECK FAILED - env not armed, router stays on stock"; exit 1; }
python notes/tools/router_put.py recon/uboot_env/env_install_v2.bin /tmp/envi.bin >/dev/null
E=$(stock --allow-write "[ \"\$(cat /sys/class/mtd/mtd10/name)\" = '0:APPSBLENV' ] && [ \"\$(cat /sys/class/mtd/mtd10/size)\" = 65536 ] && [ \"\$(md5sum < /tmp/envi.bin | cut -d' ' -f1)\" = 7fdf75893e85cb8dba9a99e3e75e5f79 ] && { mtd write /tmp/envi.bin /dev/mtd10 >/dev/null 2>&1; echo rc=\$?; } || echo 'GUARD FAILED'; echo readback=\$(md5sum /dev/mtd10ro | cut -c1-8); rm -f /tmp/envi.bin; sync; (sleep 30; reboot) >/dev/null 2>&1 & echo reboot-in-30s" | tr -d '\r' | tr '\n' ' ')
say "env: $E"
case "$E" in *"rc=0 readback=7fdf7589 reboot-in-30s"*) ;; *) say "ENV WRITE CHECK FAILED - see above"; exit 1;; esac
printf -- '- %s %s (auto loop): factory.ubi md5 %s… guarded ubiformat mtd16; kernel read-back %s; env_install_v2 written; reboot +30 s\n' "$(date +%T)" "$NAME" "${M:0:8}" "$K" >> $LOGW

fi   # RESUME

# ---- 3. wait for OpenWrt and data ----------------------------------------------------------------
sleep 45; FW=none; t=0   # shorter waits (owner 2026-12-06: less waiting): poll every 5 s
while [ $t -lt 600 ]; do FW=$(which_fw); [ $FW != none ] && break; sleep 5; t=$((t + 5)); done
say "firmware after reboot: $FW"
if [ $FW = openwrt ]; then
	t=0; D=no
	while [ $t -lt 600 ]; do
		D=$(owrt --timeout 20 "ping -c1 -W3 1.1.1.1 >/dev/null 2>&1 && echo yes || echo no" 2>/dev/null | tr -d '\r' | tail -1)
		[ "$D" = yes ] && break; [ "$(which_fw)" = stock ] && { FW=stock; break; }; sleep 5; t=$((t + 5))
	done
	say "OpenWrt data: $D (after ~${t}s of waiting)"
	if [ "$D" = yes ]; then
		owrt "uptime; cat /tmp/suncomm-diag.lastok 2>/dev/null; ip -br link | grep -E 'qmapmux|wwan|mhi'" 2>&1 | sed 's/^/   /' >> $R
		# OWRT_EXTRA: extra read-only checks on OpenWrt (e.g. NSS status), saved before and after the load test
		[ -n "${OWRT_EXTRA:-}" ] && owrt --timeout 60 "$OWRT_EXTRA" > $OUT/extra_before.txt 2>&1
		[ -n "${PHONE:-}${OCWAIT:-}" ] || sleep 30   # let 2.4 GHz late start (130 s) pass (not needed for the phone on 5 GHz)
		# ---- 4. load test from this PC ----------------------------------------------------------------
		if [ -n "${OCWAIT:-}" ]; then
			# OCWAIT=1 (2026-12-07): overclock ladder image - the router tests itself and returns to stock at the end;
			# only watch (live copy of /overlay/diag/octest.txt), never interrupt; give up after MIN minutes
			say "OVERCLOCK TEST running on the router (max $MIN min): watching only"
			t=0; miss=0
			while [ $t -lt $((MIN * 60)) ]; do
				sleep 30; t=$((t + 30))
				owrt --timeout 20 "cat /overlay/diag/octest.txt" > $OUT/octest_live.tmp 2>/dev/null && [ -s $OUT/octest_live.tmp ] && { mv $OUT/octest_live.tmp $OUT/octest_live.txt; miss=0; } || miss=$((miss + 1))
				[ $miss -ge 6 ] && [ "$(which_fw)" != openwrt ] && break   # 3 min without OpenWrt: it went back to stock (or hung)
			done
			say "overclock watch ended after ~$((t / 60)) min; last lines: $(tail -2 $OUT/octest_live.txt 2>/dev/null | tr -d '' | tr '
' '|')"
		elif [ -n "${PHONE:-}" ]; then
			# PHONE=1: the owner tests with her phone; wait until $OUT/done exists (or MIN minutes)
			say "PHONE TEST window open (max $MIN min): waiting for $OUT/done"
			t=0; while [ ! -e $OUT/done ] && [ $t -lt $((MIN * 60)) ]; do sleep 10; t=$((t + 10)); [ "$(which_fw)" = openwrt ] || break; done
			say "phone test window closed after ~$((t / 60)) min"
		elif [ -n "${MATRIX:-}" ]; then
			# MATRIX="A B C D": Plan C settings matrix (suncomm-tune on the NSS image): per profile a MIN-minute PC load test,
			# a 10 s core/NSS sample in the middle of it; stops early if the router left OpenWrt
			for p in $MATRIX; do
				[ "$(which_fw)" = openwrt ] || { say "matrix: router left OpenWrt before profile $p"; break; }
				# E = A (NSS only) with the CPU fixed at 1296 MHz (owner 2026-12-07); set at runtime, no rebuild
				case $p in
					E) owrt "suncomm-tune A >/dev/null; for g in /sys/devices/system/cpu/cpu[0-9]*/cpufreq/scaling_governor; do echo performance > \$g; done; echo E > /tmp/suncomm-tune.profile; suncomm-tune show" ;;
					*) owrt "suncomm-tune $p" ;;
				esac 2>&1 | tail -1 | sed "s/^/   profile $p: /" >> $R
				python notes/tools/pc_loadtest.py --minutes $MIN --streams 8 --up $UP --out $OUT/loadtest_$p &
				LT=$!; sleep $((MIN * 30))
				owrt --timeout 40 "suncomm-tune sample 10; suncomm-tune show; echo temp \$(cat /sys/class/thermal/thermal_zone*/temp | tr '\n' ' ')" > $OUT/matrix_$p.txt 2>&1
				wait $LT
				say "matrix $p: $(head -1 $OUT/matrix_$p.txt | tr -d '\r') | $(grep -E '^temp' $OUT/matrix_$p.txt | tr -d '\r') freq $(grep -o 'freq=[0-9]*' $OUT/matrix_$p.txt) | PC: $(grep SUMMARY $OUT/loadtest_$p/events.txt | cut -c10-80)"
			done
		else
		say "load test start ($MIN min, 8 download + $UP upload streams)"
		python notes/tools/pc_loadtest.py --minutes $MIN --streams 8 --up $UP --out $OUT/loadtest
		sed 's/^/   /' $OUT/loadtest/events.txt >> $R
		fi
		sleep 20; FW=$(which_fw); say "firmware after load test: $FW"
		if [ $FW = openwrt ]; then
			[ -n "${OWRT_EXTRA:-}" ] && owrt --timeout 60 "$OWRT_EXTRA" > $OUT/extra_after.txt 2>&1
			owrt "suncomm-diag snap end_of_round >/dev/null 2>&1; cat /etc/suncomm-diag/boot_*/RESULT 2>/dev/null | tail -1" 2>&1 | sed 's/^/   /' >> $R
		fi
	fi
fi

# ---- 5. back to stock ------------------------------------------------------------------------------
if [ $FW = openwrt ]; then
	owrt --allow-write "suncomm-switch stock" 2>&1 | tail -2 | sed 's/^/   /' >> $R
	sleep 30; t=0; while [ $t -lt 600 ]; do FW=$(which_fw); [ $FW = stock ] && break; sleep 5; t=$((t + 5)); done
fi
# the black box may have sent the router to stock during the test: wait for it
t=0; while [ "$FW" != stock ] && [ $t -lt 900 ]; do sleep 20; t=$((t + 20)); FW=$(which_fw); done
say "firmware for clean-up: $FW"
[ "$FW" = stock ] || { say "ROUTER NOT BACK ON STOCK - needs a look (env still install block; 3 failed starts bring stock back)"; exit 2; }

# ---- 6. evidence + clean-up on stock ------------------------------------------------------------
stock "fw_printenv fb_fell fb_count 2>&1 | tr '\n' ' '" | sed 's/^/   /' >> $R
stock --allow-write --timeout 600 --out $OUT/rootfs_data.ubifs.gz "ubiattach -m 16 -d 1 >/dev/null 2>&1; gzip -c /dev/ubi1_2; ubidetach -d 1 >/dev/null 2>&1" >/dev/null 2>&1
gzip -t $OUT/rootfs_data.ubifs.gz 2>/dev/null && say "black box copied ($(wc -c < $OUT/rootfs_data.ubifs.gz) bytes)" || say "black box copy FAILED"
python notes/tools/router_put.py recon/uboot_env/env_original.bin /tmp/envz.bin >/dev/null
Z=$(stock --allow-write "[ \"\$(uname -r)\" = 4.4.60 ] && [ \"\$(cat /sys/class/mtd/mtd10/name)\" = '0:APPSBLENV' ] && [ \"\$(cat /sys/class/mtd/mtd10/size)\" = 65536 ] && [ \"\$(md5sum < /tmp/envz.bin | cut -d' ' -f1 | cut -c1-8)\" = fcd6bcb5 ] && { mtd write /tmp/envz.bin /dev/mtd10 >/dev/null 2>&1; echo rc=\$?; } || echo 'GUARD FAILED'; echo readback=\$(md5sum /dev/mtd10ro | cut -c1-8); rm -f /tmp/envz.bin" | tr -d '\r' | tr '\n' ' ')
say "zeros env: $Z"
python notes/tools/router_put.py notes/tools/memwatch.sh /tmp/memwatch.sh >/dev/null && stock "ps w | grep -q '[m]emwatch' || start-stop-daemon -S -b -x /bin/sh -- /tmp/memwatch.sh; sleep 2; ps w | grep -c '[m]emwatch'" >/dev/null
( cd $OUT && gunzip -kf rootfs_data.ubifs.gz && docker run --rm -v "F:/p-suncomm/$OUT:/d" suncomm-tools-pro sh -c 'ubireader_extract_files -k -o /d/ex /d/rootfs_data.ubifs >/dev/null 2>&1' )
B=$(ls -d $OUT/ex/diag/boot_* 2>/dev/null | sort -t_ -k2 -n | tail -1)
[ -n "$B" ] && { say "black box $B:"; sed 's/^/   /' $B/RESULT >> $R; grep -v snapshot $B/events.txt | sed 's/^/   /' >> $R; }
printf -- '- %s %s result: see recon/%s/round.txt; cleanup zeros (%s)\n' "$(date +%T)" "$NAME" "$NAME" "$Z" >> $LOGW
say "=== round $NAME done"

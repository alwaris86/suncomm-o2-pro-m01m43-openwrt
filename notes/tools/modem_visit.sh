#!/bin/bash
# Modem steps M2-M4 (private/modem/STATUS.md): visit Suncomm, do the modem work step by step, come back.
# Owner approved M2-M4 on 2026-12-10 ("yes, go ahead with M2 to M4"). Router writes = only the proven loop steps:
#   go:   OpenWrt suncomm-switch stock (fw_setenv fb_fell yes + read-back, reboot) -> wait for Suncomm
#   back: Suncomm guarded mtd write of env_install_v2 (md5 7fdf7589) to 0:APPSBLENV, read-back, reboot -> wait for OpenWrt
# Same steps as notes/tools/modem_m0b_visit.sh. Usage: bash notes/tools/modem_visit.sh go|back
cd "$(dirname "$0")/../.."
export MSYS_NO_PATHCONV=1
OUT=recon/modem_r01a06; mkdir -p $OUT; R=$OUT/m2m4_visit.log
LOGW=recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md
say() { echo "$(date +%T) $*" | tee -a $R; }
stock() { ( unset SUNCOMM_PASS; SUNCOMM_VIA=ts python suncomm_run.py "$@" ); }
owrt()  { SUNCOMM_PASS=admin SUNCOMM_VIA=ts python suncomm_run.py "$@"; }
kern() { "$@" --timeout 15 "uname -r" 2>/dev/null | tr -d '\r' | tail -1; }
waitfor() {   # $1 = stock|openwrt, $2 = max seconds
	t=0; while [ $t -lt $2 ]; do sleep 10; t=$((t + 10))
		if [ "$1" = stock ]; then [ "$(kern stock)" = 4.4.60 ] && return 0
		else case "$(kern owrt)" in 6.*) return 0;; esac; fi
	done; return 1; }

case "$1" in
go)
	say "=== M2-M4 visit: go to Suncomm"
	S=$(owrt "/usr/sbin/suncomm-switch status | head -1" | tr -d '\r' | tail -1)
	[ "$S" = next=openwrt ] || { say "STOP: OpenWrt switch status is '$S' (nothing changed)"; exit 1; }
	O=$(owrt --allow-write "/usr/sbin/suncomm-switch stock" | tr -d '\r')
	say "switch: $(echo $O)"
	case "$O" in *"OK: next start = Suncomm"*) ;; *) say "STOP: switch failed (router stays on OpenWrt)"; exit 1;; esac
	printf -- '- %s M2-M4 visit: OpenWrt suncomm-switch stock (fb_fell=yes), reboot\n' "$(date '+%F %T')" >> $LOGW
	sleep 40
	waitfor stock 420 || { say "Suncomm did not answer within 7 min - check manually"; exit 1; }
	say "Suncomm up: $(stock 'uptime' | tr -d '\r' | tail -1)"
	;;
back)
	say "=== M2-M4 visit: back to OpenWrt"
	( unset SUNCOMM_PASS; SUNCOMM_VIA=ts python notes/tools/router_put.py recon/uboot_env/env_install_v2.bin /tmp/envi.bin >/dev/null ) || { say "STOP: upload failed - router stays on Suncomm"; exit 1; }
	E=$(stock --allow-write "[ \"\$(uname -r)\" = 4.4.60 ] && [ \"\$(cat /sys/class/mtd/mtd10/name)\" = '0:APPSBLENV' ] && [ \"\$(cat /sys/class/mtd/mtd10/size)\" = 65536 ] && [ \"\$(md5sum < /tmp/envi.bin | cut -d' ' -f1)\" = 7fdf75893e85cb8dba9a99e3e75e5f79 ] && { mtd write /tmp/envi.bin /dev/mtd10 >/dev/null 2>&1; echo rc=\$?; } || echo 'GUARD FAILED'; echo readback=\$(md5sum /dev/mtd10ro | cut -c1-8); rm -f /tmp/envi.bin; sync; (sleep 30; reboot) </dev/null >/dev/null 2>&1 & echo reboot-in-30s" | tr -d '\r' | tr '\n' ' ')
	say "env: $E"
	case "$E" in *"rc=0 readback=7fdf7589 reboot-in-30s"*) ;; *) say "STOP: env write check failed - router stays on Suncomm"; exit 1;; esac
	printf -- '- %s M2-M4 visit: Suncomm guarded env_install_v2 write (readback 7fdf7589), reboot +30 s\n' "$(date '+%F %T')" >> $LOGW
	sleep 60
	waitfor openwrt 480 || { say "OpenWrt did not answer within 8 min - check manually"; exit 1; }
	say "OpenWrt up: $(owrt '/usr/sbin/suncomm-switch status | head -1; uptime' | tr -d '\r' | tr '\n' ' ')"
	D=$(owrt --timeout 30 "ping -c 3 -W 3 1.1.1.1 >/dev/null && echo data-ok || echo no-data" | tr -d '\r' | tail -1)
	say "OpenWrt 5G data: $D"
	;;
*) echo "usage: $0 go|back"; exit 1;;
esac

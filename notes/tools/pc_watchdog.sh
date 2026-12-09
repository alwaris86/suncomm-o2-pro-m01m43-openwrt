#!/bin/bash
# PC-side quick watchdog for owner phone tests (owner 2026-12-06 22:3x: "if it freezes for 1 minute, go back to Suncomm").
# Every 5 s: is the router on OpenWrt and can it reach the internet? After LIMIT s without data -> suncomm-switch stock.
# Stops when recon/<name>/done exists or after the switch. Uses only the approved loop command suncomm-switch stock.
#   bash notes/tools/pc_watchdog.sh <name> [limit seconds, default 60]
cd /f/p-suncomm; NAME=$1; LIMIT=${2:-60}; L=recon/$NAME/watchdog.txt; bad=0
owrt() { SUNCOMM_PASS=admin SUNCOMM_VIA=lan python suncomm_run.py "$@"; }
echo "$(date +%T) watchdog start, limit $LIMIT s" >> $L
while [ ! -e recon/$NAME/done ]; do
	r=$(owrt --timeout 8 "ping -c1 -W2 1.1.1.1 >/dev/null 2>&1 && echo ok || ping -c1 -W2 8.8.8.8 >/dev/null 2>&1 && echo ok || echo fail" 2>/dev/null | tr -d '\r' | tail -1)
	if [ "$r" = ok ]; then [ $bad -gt 0 ] && echo "$(date +%T) data back after ${bad} s" >> $L; bad=0
	elif [ "$r" = fail ]; then bad=$((bad + 5)); [ $bad = 5 ] && echo "$(date +%T) no data" >> $L
	fi   # empty answer = router not reachable (restarting / on stock): do not count
	if [ $bad -ge $LIMIT ]; then
		echo "$(date +%T) no data for $bad s -> suncomm-switch stock" >> $L
		owrt --allow-write "suncomm-diag snap watchdog >/dev/null 2>&1; suncomm-switch stock" >> $L 2>&1
		touch recon/$NAME/done; break
	fi
	sleep 5
done
echo "$(date +%T) watchdog end" >> $L

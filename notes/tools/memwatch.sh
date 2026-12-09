#!/bin/sh
# RAM-only memory logger for the stock router (Tailscale stability check). Runs from /tmp, logs to /tmp.
# Start: start-stop-daemon -S -b -x /bin/sh -- /tmp/memwatch.sh   (plain "&" dies with the SSH session)   Stop: kill $(cat /tmp/memwatch.pid)
echo $$ > /tmp/memwatch.pid
L=/tmp/memwatch.log
while true; do
	p=$(pidof tailscaled)
	a=$(awk '/MemAvailable/{print $2}' /proc/meminfo)
	r=$( [ -n "$p" ] && awk '/VmRSS/{print $2}' /proc/$p/status)
	echo "$(date +%m-%d_%H:%M) up=$(cut -d. -f1 /proc/uptime)s avail=${a}kB ts_rss=${r:-DOWN}kB" >> $L
	[ "$(wc -l < $L)" -gt 2000 ] && sed -i 1,500d $L
	sleep 600
done

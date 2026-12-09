#!/bin/sh
# Stock-side twin of OpenWrt run E10m: 4 parallel HTTPS 10 MB downloads from the router itself, Mbit/s + CPU busy %.
# Needs the RAM toolbox 2 (curl + CA bundle): sh notes/tools/router_toolbox_install.sh. Read-only for the router.
A=/tmp/alpine2; CURL="/tmp/tools/arun2 $A/usr/bin/curl --cacert $A/etc/ssl/certs/ca-certificates.crt"
URL=${1:-https://proof.ovh.net/files/10Mb.dat}
cpu() { awk '/^cpu /{print $2+$3+$4+$6+$7+$8, $2+$3+$4+$5+$6+$7+$8}' /proc/stat; }
pc() { awk '/^cpu[01] /{printf "%d %d ", $2+$3+$4+$6+$7+$8, $2+$3+$4+$5+$6+$7+$8}' /proc/stat; }
for run in 1 2; do
	a=$(cut -d' ' -f1 /proc/uptime); c0=$(cpu); p0=$(pc); P=""
	for k in 1 2 3 4; do ( $CURL -s -4 -o /dev/null -w '%{size_download}' --max-time 60 "$URL" > /tmp/s4.$k 2>/dev/null ) & P="$P $!"; done
	wait $P
	b=$(cut -d' ' -f1 /proc/uptime); c1=$(cpu); p1=$(pc)
	n=0; for k in 1 2 3 4; do n=$((n + $(cat /tmp/s4.$k 2>/dev/null || echo 0))); rm -f /tmp/s4.$k; done
	echo "$c0 $c1 $p0 $p1" | awk -v a="$a" -v b="$b" -v n="$n" -v r="$run" '{ db=$3-$1; dt=$4-$2; d=b-a;
		printf "stock run %s: streams=4 bytes=%d secs=%.2f mbit_s=%.1f cpu_busy=%.0f%% cpu0=%.0f%% cpu1=%.0f%%\n", r, n, d, (d>0?n*8/d/1e6:0), (dt>0?100*db/dt:0), 100*($9-$5)/($10-$6), 100*($11-$7)/($12-$8) }'
	sleep 5
done
echo "cell: $(cat /tmp/n_cell 2>/dev/null)"; date

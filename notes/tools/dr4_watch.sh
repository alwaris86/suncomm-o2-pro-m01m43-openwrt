#!/bin/sh
# DR4 (T21) watcher, runs ON the OpenWrt router (test only, /tmp; gone after reboot).
# Every 2 s: per-CPU busy/softirq, wwan0 rx/tx bytes + drops, softnet drops -> /tmp/dr4/samples.txt
# Every 5 s: ping 1.1.1.1 via the 5G link; after 6 failures in a row (30 s):
#   save evidence to /overlay/dr4_freeze_N/ (dmesg, logread, ifstatus, mhi/interrupts, stats),
#   then restart the 5G interface (ifup $IFACE) so the PC gets internet back.
# Usage: sh /tmp/dr4_watch.sh <netifd-iface-name> &
IFACE=${1:-wwan}
DEV=wwan0
D=/tmp/dr4; mkdir -p $D
S=$D/samples.txt
fails=0; n=0; tick=0
cpu() { awk '/^cpu[01] /{print $1, $2+$3+$4+$6+$7+$8, $8, $2+$3+$4+$5+$6+$7+$8}' /proc/stat; }
rx() { cat /sys/class/net/$DEV/statistics/rx_bytes 2>/dev/null || echo 0; }
echo "start $(date +%T) iface=$IFACE" >> $S
pc=$(cpu); pr=$(rx)
while true; do
	sleep 2; tick=$((tick+1))
	nc=$(cpu); nr=$(rx)
	# per-CPU busy% and softirq% over the last 2 s
	line=$(printf '%s\n%s\n' "$pc" "$nc" | awk '{b[$1]=b[$1]" "$2; s[$1]=s[$1]" "$3; t[$1]=t[$1]" "$4}
		END{for(c in b){split(b[c],B," ");split(s[c],X," ");split(t[c],T," ");dt=T[2]-T[1]; if(dt<1)dt=1;
		printf "%s busy %d%% sirq %d%%  ", c, 100*(B[2]-B[1])/dt, 100*(X[2]-X[1])/dt}}')
	mbit=$(( (nr - pr) * 8 / 2 / 1000000 ))
	drop=$(cat /sys/class/net/$DEV/statistics/rx_dropped 2>/dev/null)
	sn=$(awk '{s+=0} {printf "%s ", $2} END{}' /proc/net/softnet_stat)
	echo "$(date +%T) rx ${mbit} Mbit/s drop $drop | $line| softnet_drop $sn" >> $S
	pc=$nc; pr=$nr
	[ $((tick % 3)) -eq 0 ] || continue
	if ping -c1 -W3 -I $DEV 1.1.1.1 >/dev/null 2>&1; then fails=0; continue; fi
	fails=$((fails+1))
	echo "$(date +%T) ping FAIL $fails" >> $S
	[ $fails -ge 6 ] || continue
	n=$((n+1)); F=/overlay/dr4_freeze_$n; mkdir -p $F
	echo "$(date +%T) FREEZE $n -> evidence $F, ifup $IFACE" >> $S
	dmesg > $F/dmesg.txt 2>&1
	logread > $F/logread.txt 2>&1
	ifstatus $IFACE > $F/ifstatus.txt 2>&1
	cat /proc/interrupts > $F/interrupts.txt
	cat /proc/net/softnet_stat > $F/softnet.txt
	ip -s link show $DEV > $F/link.txt 2>&1
	cat /sys/kernel/debug/mhi/*/states /sys/kernel/debug/mhi/*/channels /sys/kernel/debug/mhi/*/events > $F/mhi.txt 2>&1
	mmcli -m any > $F/mmcli.txt 2>&1
	cp $S $F/
	ifup $IFACE
	fails=0
	sleep 30
done

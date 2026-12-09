#!/bin/sh /etc/rc.common
# Suncomm O2 Pro STOCK firmware: Tailscale autostart (installed 2026-11-30 with the owner's approval).
# At each boot: download the official ARM build into RAM, VERIFY its sha256, start in userspace mode.
# Login/identity lives in /overlay/tailscaled.state (survives reboots). Undo:
#   /etc/init.d/tailscale disable; rm /etc/init.d/tailscale /overlay/tailscaled.state
START=99
STOP=10

TS_VER="1.104.7"
TS_URL="https://pkgs.tailscale.com/stable/tailscale_${TS_VER}_arm.tgz"
TS_SHA="1c753fef45d497491081db37552b7a2a42c7932292743bf6936cb1a42b6bceb0"
STATE="/overlay/tailscaled.state"
D="/tmp/ts"
LOG="/tmp/tailscale_boot.log"

run() {
	echo "$(date): start" >> $LOG
	# wait for the 5G WAN address (max 4 min)
	i=0
	while [ $i -lt 240 ]; do
		ifconfig rmnet_mhi0.1 2>/dev/null | grep -q 'inet addr' && break
		sleep 5; i=$((i+5))
	done
	# wait for a sane clock (TLS), max 2 min
	i=0
	while [ $i -lt 120 ] && [ "$(date +%Y)" -lt 2025 ]; do sleep 5; i=$((i+5)); done
	mkdir -p $D
	if [ ! -x $D/tailscaled ]; then
		ok=0
		for try in 1 2 3 4 5 6; do
			# -k: stock CA bundle is old; integrity is guaranteed by the sha256 check below
			curl -k -L --silent --max-time 300 "$TS_URL" -o /tmp/ts.tgz
			if [ "$(sha256sum /tmp/ts.tgz 2>/dev/null | cut -d' ' -f1)" = "$TS_SHA" ]; then ok=1; break; fi
			echo "$(date): download/verify failed (try $try)" >> $LOG
			rm -f /tmp/ts.tgz; sleep 30
		done
		[ $ok = 1 ] || { echo "$(date): giving up" >> $LOG; return 1; }
		tar -C /tmp -xzf /tmp/ts.tgz && rm -f /tmp/ts.tgz
		mv /tmp/tailscale_${TS_VER}_arm/tailscaled /tmp/tailscale_${TS_VER}_arm/tailscale $D/ && rm -rf /tmp/tailscale_${TS_VER}_arm
		chmod 755 $D/tailscaled $D/tailscale
		echo "$(date): binaries verified ($TS_VER)" >> $LOG
	fi
	# RAM safety (stock has panic_on_oom=1 -> out of memory = reboot): cap Go's heap
	GOMEMLIMIT=40MiB GOGC=50 $D/tailscaled --state=$STATE --socket=$D/tailscaled.sock \
		--tun=userspace-networking >>$D/tailscaled.log 2>&1 &
	sleep 10
	if [ -x $D/tailscale ]; then
		$D/tailscale --socket=$D/tailscaled.sock up --accept-dns=false --netfilter-mode=off \
			--advertise-routes=192.168.100.0/24 --hostname=suncomm-o2 --timeout=60s >>$LOG 2>&1
		echo "$(date): started: $($D/tailscale --socket=$D/tailscaled.sock ip -4 2>/dev/null)" >> $LOG
		# the CLI (~32 MB in RAM-disk /tmp) is not needed after 'up'; settings live in $STATE
		rm -f $D/tailscale
	else
		echo "$(date): restarted (settings from $STATE)" >> $LOG
	fi
	logger -t tailscale "started $TS_VER"
}

start() {
	( run ) </dev/null >/dev/null 2>&1 &
}

stop() {
	[ -x $D/tailscale ] && $D/tailscale --socket=$D/tailscaled.sock down 2>/dev/null
	killall tailscaled 2>/dev/null
	logger -t tailscale "stopped"
}

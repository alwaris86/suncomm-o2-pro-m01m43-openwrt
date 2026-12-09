#!/bin/sh
# signal-leds.sh - front-panel 5G / 4G lights for the Suncomm O2 Pro on OpenWrt (DRAFT, not installed anywhere)
#
#   5G light : blue = good 5G signal, orange(yellow) = weak 5G signal, off = no 5G cell
#   4G light : blue = internet works, orange = modem has signal but no internet, off = no modem
#   logo     : (optional, LOGO=1) blue = internet works, red = no internet  -- like stock
#
# Stock behaviour (decoded from stock /usr/sbin/ledeat, see notes/findings.md 2026-11-29 evening):
#   5G blue if NR RSRP >= -89 dBm, else orange.  4G light was driven by AT+CSQ and is blue whenever
#   CSQ > 1 (CSQ "99" = unknown also gives blue), so on a 5G-only lock it was simply always blue.
#
# Signal source, in this order:
#   1. ModemManager (mmcli) - in the final image ModemManager owns the modem, so we ask it.
#   2. Direct AT command on /dev/wwan0at0 - ONLY when ModemManager is not running (never both).
#
# Usage:  signal-leds.sh          (loop forever, for a procd service)
#         signal-leds.sh --once   (one reading, prints what it sees; good for testing)
# Settings can be overridden in /etc/signal-leds.conf (plain shell "NAME=value" lines).

INTERVAL=10          # seconds between modem readings
RSRP_GOOD=-105       # dBm. Default chosen 2026-11-29 for the owner's site (typical -101..-105 with SINR 17-21 = good link).
                     # Stock used -89 (light almost always orange here). Closer to 0 = stronger.
                     # Suggestion: -100 (used by the AlwayLink M01K43 OpenWrt port) if blue should mean "fine".
SINR_GOOD=10         # dB; blue needs RSRP >= RSRP_GOOD AND SINR >= SINR_GOOD. Empty = ignore SINR (stock).
INET_EVERY=3         # check internet every N readings (3 x 10 s = 30 s)
PING_HOSTS="1.1.1.1 8.8.8.8"
LOGO=0               # 1 = also drive the top 5G logo light (blue/red). 0 = leave it to the LIGHT button.
AT_PORT=/dev/wwan0at0

[ -r /etc/signal-leds.conf ] && . /etc/signal-leds.conf

ONCE=0; [ "$1" = "--once" ] && ONCE=1

# ---- LED names: built by Linux from our DTS (color:function[-enumerator]) ----
# DTS: 5G = blue/yellow function WAN enumerator 5 -> blue:wan-5 / yellow:wan-5
#      4G = enumerator 4 -> blue:wan-4 / yellow:wan-4 ; logo = blue:status / red:status
find_led() { # $1 = preferred name, $2 = glob fallback
	[ -d "/sys/class/leds/$1" ] && { echo "/sys/class/leds/$1"; return; }
	for l in /sys/class/leds/$2; do [ -d "$l" ] && { echo "$l"; return; }; done
}
L5B=$(find_led blue:wan-5 '*blue*wan*5*')
L5Y=$(find_led yellow:wan-5 '*yellow*wan*5*')
L4B=$(find_led blue:wan-4 '*blue*wan*4*')
L4Y=$(find_led yellow:wan-4 '*yellow*wan*4*')
LLB=$(find_led blue:status '*blue*status*')
LLR=$(find_led red:status '*red*status*')

led() { # $1 = led dir, $2 = 0|1 ; writes only on change (no flicker, no log spam)
	[ -n "$1" ] || return
	local want=0; [ "$2" = 1 ] && want=$(cat "$1/max_brightness" 2>/dev/null || echo 1)
	[ "$(cat "$1/brightness" 2>/dev/null)" = "$want" ] && return
	[ "$(cat "$1/trigger" 2>/dev/null | sed -n 's/.*\[\(.*\)\].*/\1/p')" = none ] || echo none > "$1/trigger"
	echo "$want" > "$1/brightness"
}

int() { # "-104.00" -> -104 ; "--" or empty -> empty
	case "$1" in ''|--|*[!0-9.+-]*) echo ;; *) echo "${1%%.*}" ;; esac
}

# ---- reading the modem ----
RSRP5= SINR5= RSRP4= HAVE_MODEM=0 SRC=none

read_mm() {
	command -v mmcli >/dev/null 2>&1 || return 1
	pidof ModemManager >/dev/null 2>&1 || return 1
	local out
	out=$(mmcli -m any --signal-get -K 2>/dev/null) || return 1
	HAVE_MODEM=1; SRC=mmcli
	RSRP5=$(int "$(echo "$out" | sed -n 's/^modem\.signal\.5g\.rsrp *: *//p')")
	SINR5=$(int "$(echo "$out" | sed -n 's/^modem\.signal\.5g\.snr *: *//p')")
	RSRP4=$(int "$(echo "$out" | sed -n 's/^modem\.signal\.lte\.rsrp *: *//p')")
	# Signal polling is off until someone enables it. The modemmanager proto does it when the wan
	# interface has "option signalrate 10"; otherwise do it here once. This only changes how often
	# ModemManager polls - it does not change anything in the modem.
	if [ -z "$RSRP5$RSRP4" ] && [ -z "$MM_SETUP_DONE" ]; then
		mmcli -m any --signal-setup="$INTERVAL" >/dev/null 2>&1; MM_SETUP_DONE=1
	fi
	return 0
}

read_at() { # read-only AT+QENG="servingcell"; only when ModemManager is NOT running
	pidof ModemManager >/dev/null 2>&1 && return 1
	[ -c "$AT_PORT" ] || return 1
	local line resp=
	exec 3<>"$AT_PORT" || return 1
	printf 'AT+QENG="servingcell"\r' >&3
	while read -r -t 2 line <&3; do
		resp="$resp
$line"
		case "$line" in OK*|ERROR*|+CME*) break ;; esac
	done
	exec 3>&-
	HAVE_MODEM=1; SRC=at
	# SA : +QENG: "servingcell",<state>,"NR5G-SA",<duplex>,MCC,MNC,cellID,PCID,TAC,ARFCN,band,bw,RSRP,RSRQ,SINR,...
	# NSA: +QENG: "NR5G-NSA",MCC,MNC,PCID,RSRP,SINR,RSRQ
	line=$(echo "$resp" | tr -d '"\r' | grep 'NR5G-SA' | head -1)
	if [ -n "$line" ]; then
		RSRP5=$(echo "$line" | cut -d, -f13); SINR5=$(echo "$line" | cut -d, -f15)
	else
		line=$(echo "$resp" | tr -d '"\r' | grep 'NR5G-NSA' | head -1)
		[ -n "$line" ] && { RSRP5=$(echo "$line" | cut -d, -f5); SINR5=$(echo "$line" | cut -d, -f6); }
	fi
	line=$(echo "$resp" | tr -d '"\r' | grep -E '(^|[ ,])LTE,' | head -1)
	# after "LTE,": is_tdd,MCC,MNC,cellID,PCID,earfcn,band,UL_bw,DL_bw,TAC,RSRP -> field 11
	[ -n "$line" ] && RSRP4=$(echo "$line" | sed 's/^.*LTE,//' | cut -d, -f11)
	RSRP5=$(int "$RSRP5"); SINR5=$(int "$SINR5"); RSRP4=$(int "$RSRP4")
	return 0
}

inet_up() {
	for h in $PING_HOSTS; do ping -c 1 -W 2 "$h" >/dev/null 2>&1 && return 0; done
	return 1
}

# ---- main loop ----
n=0; INET=0; LAST=
while :; do
	RSRP5= SINR5= RSRP4= HAVE_MODEM=0 SRC=none
	read_mm || read_at || true
	# a bogus value like -32768 means "idle / not measured" (stock logs "idle rsrp")
	[ -n "$RSRP5" ] && [ "$RSRP5" -lt -200 ] && RSRP5=
	if [ $((n % INET_EVERY)) -eq 0 ]; then inet_up && INET=1 || INET=0; fi
	n=$((n + 1))

	# 5G light
	if [ -z "$RSRP5" ]; then
		S5=off; led "$L5B" 0; led "$L5Y" 0
	elif [ "$RSRP5" -ge "$RSRP_GOOD" ] && { [ -z "$SINR_GOOD" ] || [ -z "$SINR5" ] || [ "$SINR5" -ge "$SINR_GOOD" ]; }; then
		S5=blue; led "$L5Y" 0; led "$L5B" 1
	else
		S5=orange; led "$L5B" 0; led "$L5Y" 1
	fi

	# 4G light = internet state (the owner's wish), orange = modem present but no internet
	if [ "$INET" = 1 ]; then S4=blue; led "$L4Y" 0; led "$L4B" 1
	elif [ "$HAVE_MODEM" = 1 ]; then S4=orange; led "$L4B" 0; led "$L4Y" 1
	else S4=off; led "$L4B" 0; led "$L4Y" 0
	fi

	# optional logo light; respects the LIGHT button if it leaves a flag file /tmp/logo_off
	if [ "$LOGO" = 1 ] && [ ! -e /tmp/logo_off ]; then
		if [ "$INET" = 1 ]; then led "$LLR" 0; led "$LLB" 1; else led "$LLB" 0; led "$LLR" 1; fi
	fi

	NOW="src=$SRC rsrp5=${RSRP5:--} sinr5=${SINR5:--} rsrp4=${RSRP4:--} inet=$INET -> 5G=$S5 4G=$S4"
	[ "$ONCE" = 1 ] && { echo "$NOW"; exit 0; }
	# log only when a light changes colour
	[ "${NOW##*-> }" != "${LAST##*-> }" ] && logger -t signal-leds "$NOW"
	LAST=$NOW
	sleep "$INTERVAL"
done

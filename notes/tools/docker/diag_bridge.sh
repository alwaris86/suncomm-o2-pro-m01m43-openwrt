#!/bin/sh
# DIAG bridge on the PC side. The router's BusyBox nc can only connect out, so:
#   router:  nc <PC-IP> 2500 < /dev/mhi_DIAG > /dev/mhi_DIAG
#   here:    socat accepts the router once on :2500, then listens once on :2501 for QCSuper.
# QCSuper retries until :2501 is open (a refused attempt does not use up socat's single accept).
# Usage: diag_bridge.sh info            -> QCSuper --info
#        diag_bridge.sh capture SECONDS -> QCSuper --pcap-dump for SECONDS (no IP traffic)
set -u
mode=${1:-info}; secs=${2:-600}
cd /opt/qcsuper
socat TCP-LISTEN:2500,reuseaddr TCP-LISTEN:2501,reuseaddr &
SP=$!
echo "$(date +%T) bridge waiting for router on :2500"
n=0
while [ $n -lt 120 ]; do
    if [ "$mode" = info ]; then
        out=$(/opt/qcsenv/bin/python qcsuper.py --tcp 127.0.0.1:2501 --info 2>&1)
    else
        f=/out/diag_$(date +%Y%m%d_%H%M%S).pcap
        out=$(timeout "$secs" /opt/qcsenv/bin/python qcsuper.py --tcp 127.0.0.1:2501 --pcap-dump "$f" --reassemble-sibs 2>&1)
    fi
    case "$out" in *"Could not communicate"*) n=$((n+1)); sleep 1 ;; *) break ;; esac
done
echo "$out" | tail -60
[ "$mode" = capture ] && ls -la /out/diag_*.pcap 2>/dev/null
kill $SP 2>/dev/null
echo "$(date +%T) bridge done"

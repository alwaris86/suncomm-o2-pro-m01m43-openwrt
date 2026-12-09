#!/bin/bash
# 5G NR RRC capture from the modem's DIAG port (read-only signalling log; QCSuper sets temporary log masks only).
# Router: BusyBox 1.36 (/tmp/tools/busybox) listens on :2500 and bridges ttyUSB0. PC: QCSuper in Docker.
# Usage (Git Bash, F:/p-suncomm): bash notes/tools/qcsuper_capture.sh <seconds> <name>
# Output: recon/extra-like file recon/router_tools/<name>.pcap (+ decode). Keep pcaps private (temporary IDs).
SEC=${1:-120}; NAME=${2:-diag_capture_$(date +%Y%m%d_%H%M)}
OUTDIR=F:/p-suncomm/recon/router_tools
python suncomm_run.py --timeout $((SEC+40)) "/tmp/tools/busybox stty -F /dev/ttyUSB0 raw -echo -echoe -echok -icanon -ixon -ixoff; /tmp/tools/busybox timeout $((SEC+30)) /tmp/tools/busybox nc -l -p 2500 -e sh -c 'cat /dev/ttyUSB0 & cat > /dev/ttyUSB0'; echo '[diag listener ended]'" > recon/router_tools/$NAME.router.log 2>&1 &
RP=$!
sleep 5
MSYS_NO_PATHCONV=1 timeout $((SEC+20)) docker run --rm --memory 512m --name qcsuper-cap -v "$OUTDIR:/out" suncomm-qcsuper \
  bash -c "timeout $SEC /opt/qcsenv/bin/python3 qcsuper.py --tcp 192.168.100.1:2500 --pcap-dump /out/$NAME.pcap --reassemble-sibs; ls -la /out/$NAME.pcap" > recon/router_tools/$NAME.pc.log 2>&1
wait $RP
cat recon/router_tools/$NAME.pc.log recon/router_tools/$NAME.router.log

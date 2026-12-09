#!/bin/bash
# K1/Q2: router CPU while forwarding. Router: /proc/stat sampler every 2 s for 70 s (read-only).
# PC: 2 x 25 MB Cloudflare downloads starting 10 s in. Run from Git Bash in F:/p-suncomm.
# Uses ~50 MB of mobile data.
OUT=${1:-recon/router_tools/research_D_cpu_rerun_$(date +%Y%m%d_%H%M).txt}
SAMPLER='prev=""; for i in $(seq 1 35); do set -- $(head -1 /proc/stat); t=$(( $2+$3+$4+$5+$6+$7+$8 )); idle=$5; sq=$8;
 rx=$(awk "/rmnet_mhi0.1:/{print int(\$2/1048576)}" /proc/net/dev);
 if [ -n "$prev" ]; then set -- $prev; dt=$((t-$1)); [ $dt -gt 0 ] && echo "$(date +%T) cpu_busy=$(( 100*(dt-(idle-$2))/dt ))% softirq=$(( 100*(sq-$3)/dt ))% rx_MB=$rx"; fi;
 prev="$t $idle $sq"; sleep 2; done'
python suncomm_run.py --timeout 120 --stream "$SAMPLER" > "$OUT" 2>&1 &
SP=$!
sleep 10
for n in 1 2; do
  curl -s -o /dev/null -w "download $n: %{speed_download} B/s %{time_total} s\n" --max-time 40 \
    "https://speed.cloudflare.com/__down?bytes=25000000" >> "$OUT.pc"
done
wait $SP
awk '{printf "%s %s %.1f Mbit/s %s s\n", $1, $2, $3*8/1e6, $5}' "$OUT.pc" >> "$OUT"
rm -f "$OUT.pc"
echo "saved $OUT"

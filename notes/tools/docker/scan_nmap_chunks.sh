#!/bin/sh
# Full TCP scan of all 65535 ports in 8 chunks, under the router's SYN-flood limit (25/s, burst 50).
# Each chunk writes its own file; finished chunks (containing "Nmap done") are skipped, so the scan
# can be resumed after a crash. Progress goes to /out/chunks/progress.log every 5 minutes.
T=192.168.100.1
mkdir -p /out/chunks
start=1
while [ $start -le 65535 ]; do
    end=$((start + 8191)); [ $end -gt 65535 ] && end=65535
    f=/out/chunks/tcp_${start}-${end}.txt
    if grep -q "Nmap done" "$f" 2>/dev/null; then
        echo "skip $start-$end (already done)"
    else
        echo "$(date +%T) start $start-$end" >> /out/chunks/progress.log
        nmap -sT -p ${start}-${end} --max-rate 18 --max-retries 1 -Pn --open \
             --stats-every 5m -oN "$f" $T >> /out/chunks/progress.log 2>&1
        echo "$(date +%T) end $start-$end: $(grep -c '/tcp' "$f") open" >> /out/chunks/progress.log
    fi
    start=$((end + 1))
done
grep -h '/tcp' /out/chunks/tcp_*.txt | sort -n -u > /out/tcp_all65535_open.txt
echo "done: $(ls /out/chunks/tcp_*.txt | wc -l) chunks, open ports: $(wc -l < /out/tcp_all65535_open.txt)"

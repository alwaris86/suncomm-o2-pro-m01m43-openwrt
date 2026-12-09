#!/bin/sh
# Full TCP scan (all 65535 ports) kept under the router's SYN-flood limit (25/s, burst 50).
# 18 probes/s leaves room for SSH logins. Takes about an hour.
nmap -sT -p- --max-rate 18 --max-retries 1 -Pn --open -oN /out/tcp_all65535.txt 192.168.100.1 >/dev/null 2>&1
echo done

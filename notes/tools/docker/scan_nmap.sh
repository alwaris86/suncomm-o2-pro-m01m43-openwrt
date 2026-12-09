#!/bin/sh
# Gentle Nmap scan of the router from the PC side.
# The router firewall limits new TCP connections to 25/s (burst 50); stay under it.
T=192.168.100.1
nmap -sT --top-ports 1000 --max-rate 15 -Pn --open -oN /out/tcp_top1000.txt $T >/dev/null 2>&1
nmap -sT -p 22,53,80,443,1883,2601,7547,8080,8883,9993,55555 --max-rate 10 -Pn -sV -oN /out/tcp_known.txt $T >/dev/null 2>&1
nmap -sU -p 53,67,69,123,546,547,1900,5353,9993,55555 --max-rate 10 -Pn -oN /out/udp_known.txt $T >/dev/null 2>&1
echo done

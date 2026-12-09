#!/bin/sh
# Decode a QCSuper pcap. QCSuper writes GSMTAP inside UDP; tshark may need "decode as".
F=${1:-/d/diag_capture_20261129.pcap}
port=$(tshark -r "$F" -T fields -e udp.dstport 2>/dev/null | sort | uniq -c | sort -rn | head -1 | awk '{print $2}')
echo "UDP port used: $port"
for p in gsmtap gsmtapv3; do
    echo "== decode as $p"
    tshark -r "$F" -d udp.port==$port,$p 2>&1 | head -6
done
echo "== protocol hierarchy (gsmtap)"
tshark -r "$F" -d udp.port==$port,gsmtap -q -z io,phs 2>/dev/null | sed -n 5,30p
echo "== message types (gsmtap)"
tshark -r "$F" -d udp.port==$port,gsmtap -T fields -e _ws.col.Protocol -e _ws.col.Info 2>/dev/null | sort | uniq -c | sort -rn | head -25
echo "== first bytes of 3 frames"
tshark -r "$F" -x -c 3 2>/dev/null | head -30

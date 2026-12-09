#!/bin/sh
# Build OpenWrt ipq-wifi board-2.bin files for the Suncomm O2 Pro from the stock BDFs, using the official
# qca-swiss-army-knife ath11k-bdencoder. First decode the GL-B3000 reference files to copy the name format.
# /bdf/stock_wifi_fw = stock wifi_fw volume (read-only); /bdf/ref = GL-B3000 board files; output /out
set -eu
git clone -q --depth 1 https://github.com/qca/qca-swiss-army-knife.git /tmp/qsak
ENC=/tmp/qsak/tools/scripts/ath11k/ath11k-bdencoder
echo "qca-swiss-army-knife $(cd /tmp/qsak && git log -1 --format='%h %cd')"
for f in board-glinet_gl-b3000.ipq5018 board-glinet_gl-b3000.qcn6122; do
    mkdir -p /tmp/ref/$f && cd /tmp/ref/$f && python3 $ENC -e /bdf/ref/$f >/dev/null 2>&1
    echo "== $f names:"; python3 -c "import json;[print('  ',n['names']) for n in json.load(open('board-2.json'))[0]['board']]" 2>/dev/null || ls
done
mkdir -p /tmp/o2 && cd /tmp/o2
cp /bdf/stock_wifi_fw/bdwlan.b24 ipq5018.bin
cp /bdf/stock_wifi_fw/qcn6122/bdwlan.b60 qcn6122.bin
cat > ipq5018.json <<'J'
[{"board": [{"names": ["bus=ahb,qmi-chip-id=0,qmi-board-id=255,variant=Suncomm-O2"], "data": "ipq5018.bin"}]}]
J
cat > qcn6122.json <<'J'
[{"board": [{"names": ["bus=ahb,qmi-chip-id=0,qmi-board-id=255,variant=Suncomm-O2"], "data": "qcn6122.bin"}]}]
J
python3 $ENC -c ipq5018.json -o /out/board-suncomm_o2.ipq5018
python3 $ENC -c qcn6122.json -o /out/board-suncomm_o2.qcn6122
for f in /out/board-suncomm_o2.ipq5018 /out/board-suncomm_o2.qcn6122; do
    echo "== check $f"; mkdir -p /tmp/chk && cd /tmp/chk && rm -f * && python3 $ENC -e $f >/dev/null && python3 -c "import json;d=json.load(open('board-2.json'));[print('  ',n['names'],n['data']) for n in d[0]['board']]"
    ls -la $f
done

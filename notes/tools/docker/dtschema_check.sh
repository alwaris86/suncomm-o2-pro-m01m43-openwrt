#!/bin/sh
# S1: validate our device tree against the official Linux v6.18 DT binding schemas (what `make dtbs_check` does).
# Input : /img/openwrt-...-initramfs-uImage.itb (build 5) -> DTB extracted with dumpimage
#         /ctl/control-gl-b3000.dtb (official board, compiled earlier) = control
# Output: /out/dtschema_*.txt
set -u
apt-get -qq update >/dev/null && apt-get -qq install -y --no-install-recommends git u-boot-tools ca-certificates python3-pip python3-dev build-essential swig >/dev/null 2>&1
pip install -q --break-system-packages dtschema 2>&1 | tail -3
cd /tmp
git clone -q --depth 1 --branch v6.18 --filter=blob:none --sparse https://github.com/torvalds/linux.git linux
(cd linux && git sparse-checkout set Documentation/devicetree/bindings include/dt-bindings)
echo "dtschema $(pip show dtschema 2>/dev/null | sed -n 's/^Version: //p')" > /out/dtschema_versions.txt

# extract the FDT from our FIT image
ITB=$(ls /img/*initramfs-uImage.itb | head -1)
dumpimage -l "$ITB" > /out/dtschema_itb_list.txt
IDX=$(awk '/^ Image [0-9]+/ {i=$2; gsub(/[()]/,"",i)} /Type: *Flat Device Tree/ {print i; exit}' /out/dtschema_itb_list.txt)
dumpimage -T flat_dt -p "${IDX:-1}" -o /tmp/suncomm-o2.dtb "$ITB" >/dev/null
ls -l /tmp/suncomm-o2.dtb >> /out/dtschema_versions.txt

dt-mk-schema -j linux/Documentation/devicetree/bindings > /tmp/processed.json 2>/out/dtschema_mkschema_err.txt
for f in /tmp/suncomm-o2.dtb /ctl/control-gl-b3000.dtb; do
	n=$(basename $f .dtb)
	dt-validate -s /tmp/processed.json "$f" > /out/dtschema_$n.txt 2>&1
	echo "$n: $(grep -c . /out/dtschema_$n.txt) lines" >> /out/dtschema_versions.txt
done
# messages that only OUR tree has (paths normalised)
sed 's#^[^:]*: ##' /out/dtschema_control-gl-b3000.txt | sort -u > /tmp/ctl.txt
sed 's#^[^:]*: ##' /out/dtschema_suncomm-o2.txt | sort -u > /tmp/our.txt
comm -23 /tmp/our.txt /tmp/ctl.txt > /out/dtschema_only_ours.txt
echo "only in ours: $(wc -l < /out/dtschema_only_ours.txt)" >> /out/dtschema_versions.txt
cat /out/dtschema_versions.txt

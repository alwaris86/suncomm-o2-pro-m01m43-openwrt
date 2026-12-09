#!/bin/sh
# Decompile every .dtb in /work with dtc and print model + machid of each.
cd /work
for f in dtb_*.dtb; do
    dtc -I dtb -O dts -o "${f%.dtb}.dts" "$f" 2>/dev/null
    model=$(grep -m1 'model = ' "${f%.dtb}.dts" | sed 's/.*model = //')
    mid=$(grep -m1 'machid = ' "${f%.dtb}.dts" | sed 's/.*machid = //')
    cfg=$(grep -m1 'config_name = ' "${f%.dtb}.dts" | sed 's/.*config_name = //')
    echo "$f | $model | machid $mid | $cfg"
done

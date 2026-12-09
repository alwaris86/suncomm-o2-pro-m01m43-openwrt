#!/bin/sh
# Compile our draft DTS against Linux v6.12 + OpenWrt 25.12 qualcommax overlays/patches.
# Control: the official GL-B3000 DTS must compile first. Logs go to /out.
set -u
OWRT=${OWRT:-openwrt-25.12}; KTAG=${KTAG:-v6.12}; KPATCH=${KPATCH:-patches-6.12}
W=/build; mkdir -p $W; cd $W
log() { echo "$*" | tee -a /out/build_dts.log; }
: > /out/build_dts.log

log "== sparse clone linux $KTAG"
git clone -q --depth 1 --branch $KTAG --filter=blob:none --sparse https://github.com/torvalds/linux.git linux 2>>/out/build_dts.log
cd linux && git sparse-checkout set arch/arm64/boot/dts/qcom include/dt-bindings include/uapi/linux scripts/dtc/include-prefixes arch/arm/boot/dts 2>>/out/build_dts.log && cd ..
log "== sparse clone $OWRT (qualcommax)"
git clone -q --depth 1 --branch $OWRT --filter=blob:none --sparse https://github.com/openwrt/openwrt.git openwrt 2>>/out/build_dts.log
cd openwrt && git sparse-checkout set target/linux/qualcommax 2>>/out/build_dts.log && cd ..
Q=openwrt/target/linux/qualcommax
log "openwrt commit: $(cd openwrt && git log -1 --format='%h %cd')"

log "== overlay OpenWrt files/ and dts/"
[ -d $Q/files ] && cp -a $Q/files/. linux/
mkdir -p linux/arch/arm64/boot/dts/qcom && cp -a $Q/dts/. linux/arch/arm64/boot/dts/qcom/ 2>/dev/null

log "== apply qualcommax $KPATCH (dts and dt-bindings parts only)"
ok=0; bad=0
for p in $(ls $Q/$KPATCH/*.patch 2>/dev/null); do
    if (cd linux && git apply --include='arch/arm64/boot/dts/*' --include='include/dt-bindings/*' "../$p" 2>/dev/null); then ok=$((ok+1))
    else bad=$((bad+1)); echo "  not applied: $(basename $p)" >> /out/build_dts.log; fi
done
log "patches applied: $ok, not applied (other files or conflict): $bad"

compile() {
    src=$1; name=$2
    cpp -nostdinc -I linux/include -I linux/arch/arm64/boot/dts/qcom -I linux/scripts/dtc/include-prefixes \
        -undef -D__DTS__ -x assembler-with-cpp "$src" -o /tmp/$name.pre 2>/out/$name.cpp.err
    rc1=$?
    dtc -I dts -O dtb -i linux/arch/arm64/boot/dts/qcom -o /out/$name.dtb /tmp/$name.pre 2>/out/$name.dtc.err
    rc2=$?
    log "$name: cpp exit $rc1, dtc exit $rc2, cpp msgs $(wc -l < /out/$name.cpp.err), dtc msgs $(wc -l < /out/$name.dtc.err)"
}
compile linux/arch/arm64/boot/dts/qcom/ipq5018-gl-b3000.dts control-gl-b3000
[ -f linux/arch/arm64/boot/dts/qcom/ipq5018-archer-ax55-v1.dts ] && compile linux/arch/arm64/boot/dts/qcom/ipq5018-archer-ax55-v1.dts control-ax55
cp /draft/ipq5018-suncomm-o2.dts linux/arch/arm64/boot/dts/qcom/
compile linux/arch/arm64/boot/dts/qcom/ipq5018-suncomm-o2.dts suncomm-o2
ls linux/arch/arm64/boot/dts/qcom/ | grep -E 'ipq5018' > /out/ipq5018_files.txt

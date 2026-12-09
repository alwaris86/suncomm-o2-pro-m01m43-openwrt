#!/bin/sh
# Survey every IPQ5018 board file in OpenWrt 25.12 for hardware like ours. Copies the files to /out.
cd /tmp
git clone -q --depth 1 --branch openwrt-25.12 --filter=blob:none --sparse https://github.com/openwrt/openwrt.git openwrt 2>/dev/null
cd openwrt && git sparse-checkout set target/linux/qualcommax 2>/dev/null
mkdir -p /out/boards
for f in $(find target/linux/qualcommax -name 'ipq5018*.dts*' | sort); do
    cp "$f" /out/boards/
    b=$(basename "$f")
    printf "%-34s nor=%s nand=%s realtek=%s qca8337=%s smem-part=%s qcn6122=%s mhi/modem=%s\n" "$b" \
        "$(grep -c 'jedec,spi-nor' "$f")" "$(grep -c 'spi-nand' "$f")" "$(grep -ciE 'rtl83|realtek' "$f")" \
        "$(grep -c 'qca8337' "$f")" "$(grep -c 'smem-part' "$f")" "$(grep -c 'qcn6122' "$f")" \
        "$(grep -ciE 'mhi|modem|wwan' "$f")"
done

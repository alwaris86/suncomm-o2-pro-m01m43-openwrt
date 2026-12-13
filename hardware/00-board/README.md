# 00 · Board (whole router)

**What it is:** the top of the device tree. It names the board, picks the console and the boot settings, and includes
the piece of every other part. Also the OpenWrt image definition (how the firmware file is packed).

| Setting | Value | Why |
|---|---|---|
| Model string | `Suncomm O2 Pro (M01M43)` | shown on the OpenWrt status page |
| Compatible | `suncomm,o2`, `qcom,ipq5018` | lets OpenWrt pick this board's scripts |
| Root file system | `root=/dev/ubiblock0_1` | the read-only OpenWrt system inside the UBI slot |
| Memory options | `swiotlb=1 coherent_pool=2M` | small DMA buffers; leaves RAM for apps (same as other IPQ5018 boards) |
| No `ethernet0` alias | on purpose | stock U-Boot would otherwise inject a fake MAC 00:11:22:33:44:55 |
| Stock "ws223" chip | not used | Suncomm anti-clone chip; only the stock kernel talks to it |

**Files**
- `dts/ipq5018-suncomm-o2.dts`: the board file; its `#include "*.dtsi"` lines pull in every part.
- `dts/variants/`: older full copies used by past test rounds (RAM test, install rehearsal, 1G fallback, 25.12 draft). Kept unchanged for history and re-tests.
- `openwrt/ipq50xx.mk*.snippet`: image definition (`Device/suncomm_o2`: FIT kernel + UBI, U-Boot config `config@mp03.5-c1`).
- `openwrt/platform.sh.snippet`: sysupgrade support (not yet rehearsed, see checklist F7).

**Change it:** device-tree changes for a single chip go in that chip's folder, not here. Only board-wide settings live here.

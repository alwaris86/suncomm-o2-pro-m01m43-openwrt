> **Moved 2026-12-10:** the build inputs that used to be here (patches-*, final-image/files, nss/files, *.snippet, *.config, *.dtsi) and `notes/dts/` are now sorted per hardware part in [`hardware/`](../../hardware/README.md). The documents in this folder stay here.

# OpenWrt port files for the Suncomm O2 Pro (M01M43) (prepared 2026-11-29; builds 1–5 + RAM-test done; not run on the router yet)

Target: OpenWrt **main** `qualcommax/ipq50xx` (Linux **6.18**). We moved from 25.12 because 25.12 (6.12) does not have the rtl8365mb SGMII/HSGMII backports, which exist only in main `backport-6.18`.
Models we copied from:
- TP-Link Archer AX55 v1: the 2500base-x uniphy link to the switch.
- TP-Link EX511 v2: sister board with IPQ5018 + QCN6122 + RTL8367S-VB on mdio1 addr 29. Copy in `upstream-fork-kuncy7/`.
- Yuncore AX830: the same NOR+NAND layout, the same `config@mp03.5-c1`, and QCN6122.
- XUNISON D50: the modem on pcie1.

| File here | Goes into the OpenWrt tree | Status |
|---|---|---|
| `../dts/ipq5018-suncomm-o2.dts` | `target/linux/qualcommax/dts/` | draft 3, 2500base-x, uniphy 50 MHz. Compiles: 0 errors, 3 warnings (lan1/lan2/wan version) |
| `../dts/ipq5018-suncomm-o2.fallback-1g-sgmii.dts` | same place, instead of the draft | fallback if 2.5G does not link (sgmii, 25 MHz) |
| `ipq50xx.mk.build1.snippet` | append to `target/linux/qualcommax/image/ipq50xx.mk` | used by the test build |
| `02_network.snippet` | first `case $board in` of `…/etc/board.d/02_network` | ready (`lan1 lan2 wan`) |
| `11-ath11k-caldata.snippet` | two case entries in `…/etc/hotplug.d/firmware/11-ath11k-caldata` | ready |
| `platform.sh.snippet` | case entry in `…/lib/upgrade/platform.sh` | ready |
| `patches-family-d/946,947` | `target/linux/generic/pending-6.18/950-…`, `951-…` | **required**: the switch is RTL8367S-VB (family D, 0x6642), which mainline does not support. Apply test on main: clean |
| `recon/bdf/out/board-suncomm_o2.*` | test build: `files/lib/firmware/ath11k/{IPQ5018,QCN6122}/hw1.0/board-2.bin`. Later: `package/firmware/ipq-wifi` | built (stock BDFs) |

The whole process is automated in `../tools/docker/openwrt_build.sh` (set `OWRT=main`; resumable). The patch test is `../tools/docker/test_familyd_patches.sh`.
Upstream reference copies: `upstream-main/`, `upstream-25.12/`, `upstream-fork-kuncy7/`.

Sources for the family-D patches: https://github.com/kuncy7/openwrt-nss-edma/pull/2 (merged in the fork, tested on EX511 v2 at 1G). The upstream draft is https://github.com/openwrt/openwrt/pull/25101 (not merged).

## Install path these files assume
1. UART: `tftpboot` + `bootm` the **initramfs** `.itb` (RAM only) and test everything (checklist section E).
2. From the initramfs, `sysupgrade` writes into the UBI of **"rootfs" @0x80000** (physical slot A; since 2026-11-30 it holds the RAM-test UBI — N3; 1.5.2 back after N5). Like the AX830, it removes the OEM volumes `ubi_rootfs`, `bt_fw` and `wifi_fw`.
3. Set primaryboot = 0 so U-Boot boots slot A. Stock 3.4.2 stays in slot B as the fallback. See `BOOTCONFIG_SWITCH.md`. On main, the helper is `set_bootconfig_primaryboot` in `lib/functions/bootconfig.sh`.

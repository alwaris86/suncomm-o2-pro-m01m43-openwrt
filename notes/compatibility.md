# Suncomm O2 Pro (M01M43) → OpenWrt: compatibility facts (2026-11-28)

Status key: **PROVEN** = confirmed from the router, the backup, or official source/images. **PARTIAL** = the main part is proven, one detail is open. **UNPROVEN** = no proof yet; the "how to prove" column says what would settle it.

Reference target: OpenWrt **25.12.6** `qualcommax/ipq50xx` (official images for GL-B3000; sha256 verified, saved in `recon/openwrt_25.12.6_glb3000/`).

| Part | Our router | OpenWrt side | Status | Evidence / how to prove |
|---|---|---|---|---|
| SoC | Qualcomm IPQ5018 | `qualcommax/ipq50xx` target, official images | **PROVEN** | 25.12.6 has ipq50xx images |
| Boot config name | U-Boot picks `config@mp03.5-c1` | GL-B3000 FIT default = `config@mp03.5-c1` | **PROVEN** | parsed official initramfs .itb |
| Kernel location | kernel in UBI volume `kernel` | GL-B3000 `KERNEL_IN_UBI := 1` | **PROVEN** | `ipq50xx.mk` |
| Secure boot | fuse off (`authenticate = 0`) | needs unsigned boot | **PROVEN** | /sys qfprom |
| **64-bit kernel boot** | stock kernel is **32-bit ARM** (load 0x41208000); U-Boot has "Jumping to AARCH64 kernel via monitor", "Jumping to AARCH64 TZT via monitor" and the image-architecture names `arm64` / `AArch64` | OpenWrt kernel is **ARM64** Linux 6.12.112 | **UNPROVEN** | UART: `tftpboot` + `bootm` the GL-B3000 initramfs from RAM (no flash write). **Main brick risk; do not flash before this.** |
| Kernel load / size | stock: lzma 2.8 MB → 9.8 MB at 0x41208000; FIT placed at 0x44000000 (`imgaddr`) | OpenWrt 25.12.6: gzip 5.3 MB → **13.3 MB** at 0x41000000 (initramfs: 21.9 MB). Public QSDK 11.5.5 `ipq5018.h`: `CONFIG_SYS_BOOTM_LEN 0x4000000` (**64 MB**), `SYS_LOAD_ADDR 0x44000000`, `TEXT_BASE 0x4A920000`, `FDT_HIGH 0x4A400000` — last three match our binary | **STRONG** (Suncomm changed bootdelay 5→1, so their config is not identical) | no overlap with 0x44000000 (proven by measuring). U-Boot unpack limit (CONFIG_SYS_BOOTM_LEN) is ≥ 9.8 MB but unknown; if too small the RAM test prints "Image too large" (harmless). 0x41000000 = start of usable RAM in stock iomem |
| Partition table (MIBIB) | version 4, 18 entries; NOR in 64 KB blocks (SBL1 … ledeinfo, ends 0x3b0000), NAND in 128 KB blocks: 0:TRAINING 0x0, **rootfs @0x80000**, **rootfs_1 @0x3e80000** | GL-B3000/D50 use `qcom,smem-part` (NAND-only boards) | **PROVEN** | `mtd1_0_MIBIB.bin` decoded. NOR 0x3b0000–0x400000 is in no partition |
| Partition method for our DTS | NOR + NAND both in one SMEM table | mainline `qcomsmempart.c` adds every entry to the one flash it is attached to (no per-chip filter) | **PROVEN → must use fixed-partitions** | `upstream/qcomsmempart.c` |
| Which slot for OpenWrt | MIBIB "rootfs" = physical slot A (0x80000; old 1.5.2; RAM-test images 2026-11-30 → 2026-12-01; 1.5.2 again after N5); active 3.4.2 is physical B with `primaryboot=1` | public QSDK 11.5.5 `cmd_bootqca.c`: NOR+NAND boards always pass `ubi.mtd=rootfs`, kernel read from offset `active_part × ROOTFS_SIZE`; `fdt_fixup.c` renames partitions only in nodes with compatible `qcom,msm-nand`, `qcom,qcom_nand`, `qcom,ebi2-nandc-bam-v1.5.0/v2.1.1`, `qcom,ipq8074-nand`, `spinand,mt29f`, `n25q128a11`, `s25fl256s1`. Our draft uses `jedec,spi-nor`, `qcom,ipq5018-snand`, `spi-nand` → **not renamed** | **PROVEN by source + DT check** (final check on UART boot) | install OpenWrt in A, set primaryboot=0 → U-Boot, `ubi.mtd=rootfs` and DT labels agree; stock 3.4.2 stays in B |
| Ethernet roles | LAN bridge = `eth1.1` (RTL ports 0–4) + `eth1.2` (RTL port 5) + WiFi; WAN = modem only; `eth0` (GMAC1 internal PHY) no link, unused | all Ethernet = LAN in `02_network` | **PROVEN** (config + live link) | number of physical sockets still to count (photo) |
| SPI NAND | GigaDevice GD5F1GQ5REYIG, ID c8 41, 128 MB, 2k page, 128k block | Linux `spinand` gigadevice "GD5F1GQ5RExxG", ID 0x41 | **PROVEN** | dmesg + `upstream/spinand_gigadevice.c` |
| SPI NOR | GD25LQ32, 4 MB | Linux spi-nor `gd25lq32` (c8 60 16) | **PROVEN** | dmesg + `upstream/spinor_gigadevice.c` |
| NAND layout | 2 slots × 62 MB UBI, 128k/2048 | GL-B3000 same block/page/NAND size | **PROVEN** | `ipq50xx.mk`, /proc/mtd |
| WiFi radios | IPQ5018 (2.4 GHz) + QCN6122 (5 GHz) | GL-B3000 uses `ath11k-firmware-ipq5018-qcn6122` | **PROVEN** (same chips) | ipq50xx.mk |
| WiFi calibration | ART @0x1000 and @0x4c000, same header `01000404…`, data ends at +0x1e526 in both | nvmem calibration cells `reg = <0x1000 0x20000>` style (D50) | **PROVEN** | both fit in 0x20000 cells; stock cnss loads 131072 = 0x20000 bytes; 0x4c000+0x20000 = 0x6c000 ≤ ART end 0x70000 |
| WiFi board data (BDF) | stock `bdwlan.b24` (IPQ5018), `qcn6122/bdwlan.b60` | needs an `ipq-wifi-suncomm_o2` board-2.bin | **PARTIAL** | stock BDF files available in unpacked rootfs; must be packaged |
| 5G modem | Quectel RM520N-GL, PCIe `17cb:0308` sub `17cb:5201`, fw R01A06 | mainline `mhi-pci-generic` + MBIM (as XUNISON D50) | **PARTIAL** | ID matches generic `PCI_DEVICE(QCOM,0x0308)` → sdx65 profile; works on D50-class boards; Quectel profile needs small ID patch |
| Modem also on USB | `2c7c:0801` USB2 (ttyUSB0-3) | `option` / qmi via USB | **PROVEN** (fallback path) | live USB list |
| Ethernet port 1 | GMAC1 → internal GE PHY @ MDIO 7 | ipq5018 GE PHY (used by GL-B3000) | **PROVEN** | stock DT + upstream DTS |
| **Ethernet switch** | Realtek, stock driver `rtl8367s_gsw` (swconfig name "RTL8367SC"), 7 ports, CPU=6, HSGMII 2.5G | mainline `rtl8365mb` DSA supports **RTL8367S = chip_id 0x6367 / ver 0x00A0** with SGMII/HSGMII on ext port 6 | **UNPROVEN** | need chip marking (PCB photo) **or** registers 0x1300/0x1301 (UART/U-Boot MDIO read). Not readable from stock Linux without writing. |
| Switch driver package | stock `rtl8367s_gsw` | official 25.12.6 kmods include `kmod-dsa-rtl8365mb` and `kmod-switch-rtl8367b` | **PROVEN** (packages exist) | kmods index |
| Switch reset | GPIO 39 | `reset-gpios` | **PROVEN** | stock DT |
| PCIe reset pins | stock DT: `pci@a0000000` perst GPIO **15** active-low (QCN6122), `pci@80000000` perst GPIO **18** active-low (modem) | mainline `pcie0` = @a0000000, `pcie1` = @80000000; D50 uses pcie0→15, pcie1→18 | **PROVEN** | `R/device_tree.dts` lines ~1287 and ~1721 |
| Modem data protocol | stock Quectel driver opens MHI channels QMI0 14/15, IP_CTRL 18/19, DUN 32/33, IP_HW0 100/101; state M0, EE AMSS | OpenWrt D50 path uses MBIM channels (mainline sdx65 profile) | **PARTIAL** | `R/extra/mhi_debugfs.txt`; MBIM on this firmware not testable until OpenWrt runs; QMI over USB is a fallback |
| LEDs | GPIO 24, 28, 30, 31, 40, 44, 45, 46 | gpio-leds | **PROVEN** | stock DT |
| Buttons | reset 38, wps 29, rfkill 23 | gpio-keys | **PROVEN** | stock DT |
| MAC address | `ledeinfo` offset 0x18, base/+1/+2 | nvmem mac-base | **PROVEN** | backup + live MACs |
| Install path | stock web/upgrade needs Suncomm RSA signature | must write UBI slot by hand (ubiformat) + flip BOOTCONFIG | **PROVEN** (method) | platform.sh, lede-check |
| Slot fallback on bad boot | unknown | — | **UNPROVEN** | UART boot log |
| U-Boot recovery trigger | `bootrecovery`: 192.168.2.1 ← TFTP `lede-firmware.bin` from 192.168.2.88 | — | **UNPROVEN** | UART, or reset-button TFTP watch test |
| Unknown chip "ws223" | GPIO 25/26 | — | **UNPROVEN** | PCB photo |

## What this means
- Most of the board is proven to match parts OpenWrt already supports.
- **Two items can brick or cripple the router and cannot be proven without the serial adapter (or a PCB photo):**
  1. whether this U-Boot boots a 64-bit kernel,
  2. which Realtek switch revision it is.
- The safe proof for (1) is a RAM-only boot over UART (nothing written). Until then, flashing would be a guess.

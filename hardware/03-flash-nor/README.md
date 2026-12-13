# 03 · Boot flash (SPI NOR) — GigaDevice GD25LQ32, 4 MB

**What it is:** a small chip with the boot chain (the programs that start the router before Linux), the Wi-Fi calibration
and the router's identity. **Most of it has no spare copy, so OpenWrt marks it read-only.**

| Partition | Address | Size | Content | OpenWrt |
|---|---|---|---|---|
| 0:SBL1 | 0x000000 | 192 KB | first boot loader | read-only |
| 0:MIBIB | 0x030000 | 64 KB | partition table | read-only |
| 0:BOOTCONFIG / BOOTCONFIG1 | 0x040000 / 0x050000 | 64 KB each | which slot starts (Suncomm's switch) | read-only |
| 0:QSEE / QSEE_1 | 0x060000 / 0x100000 | 640 KB each | secure world (TrustZone) | read-only |
| 0:DEVCFG / _1, 0:CDT / _1 | 0x1a0000–0x1d0000 | 64 KB each | device and DDR config | read-only |
| **0:APPSBLENV** | 0x1e0000 | 64 KB | **U-Boot settings** | **writable** (start-up setting + boot confirmation) |
| 0:APPSBL / APPSBL_1 | 0x1f0000 / 0x290000 | 640 KB each | U-Boot | read-only |
| **0:ART** | 0x330000 | 448 KB | **Wi-Fi calibration** (IPQ5018 @0x1000, QCN6122 @0x4c000) | read-only, irreplaceable |
| **ledeinfo** | 0x3a0000 | 64 KB | **identity**: base MAC at 0x18 (LAN = base, Wi-Fi +1/+2) | read-only, irreplaceable |

SPI speed 50 MHz, JEDEC ID c8 60 16. Layout = the MIBIB table = Yuncore AX830.

**Files:** `dts/flash-nor.dtsi`.

**Change it:** don't, except with a full backup and a very good reason. APPSBLENV is the only partition that may ever be writable.

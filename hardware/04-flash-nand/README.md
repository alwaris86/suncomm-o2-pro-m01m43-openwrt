# 04 · Firmware flash (SPI NAND) — GigaDevice GD5F1GQ5REYIG, 128 MB

**What it is:** the big flash chip with the **two firmware slots**: Suncomm in one, OpenWrt in the other.
Each slot is a UBI area (kernel, read-only system, settings).

| Setting | Value | Notes |
|---|---|---|
| Page / block | 2 KB / 128 KB, no sub-pages | UBI VID header offset 2048 |
| ECC | **BCH 8-bit per 512 bytes** (`nand-ecc-strength = <8>`) | must match what Suncomm wrote; with 4 every block failed (run 3); with 8, 0 errors (run 4) |
| Controller | QPIC (pins GPIO 4–9) | |
| 0:TRAINING | 0x0000000, 512 KB | read-only |
| **rootfs** (slot A) | 0x0080000, 62 MB | **OpenWrt** (writable) |
| **rootfs_1** (slot B) | 0x3e80000, 62 MB | **Suncomm 3.4.2**: marked read-only so OpenWrt can never touch it |

U-Boot does not rename these partitions, so OpenWrt lives at physical 0x80000.

**Files:** `dts/flash-nand.dtsi`.

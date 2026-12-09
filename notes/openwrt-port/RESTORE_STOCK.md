# Restoring the stock firmware — procedures (prepared 2026-11-29; to be confirmed on the UART day)

Material (all on the PC, copy to USB too): `recon/suncomm_recon_20261128_221106/mtd_backup/` (mtd0–17, verified),
`M01M43-3.4.2-241121-162157-sysupgrade.bin` (signed official), `recon/bootconfig/*.bin`.

**State 2026-12-01 10:30 (after N5):** stock 3.4.2 runs from slot B (mtd17, untouched); APPSBLENV = zeros (= backup); the spare slot A (physical 0x80000, stock name mtd16 "rootfs_1") holds **stock 1.5.2 again** (N5: 5/5 volumes = backup). Test runs rewrite slot A; run N5 again after them.

## Level 0 — undo the 2026-11-30 test state (stock running, no UART needed)
- APPSBLENV: guarded write of `recon/uboot_env/env_original.bin` to /dev/mtd10 (name 0:APPSBLENV, size 65536), read-back md5 fcd6bcb5….
- Spare slot: N5 — restore physical 0x80000 (stock name mtd16 "rootfs_1") from `mtd16_rootfs_1.bin` with `ubiformat -f`; verify by ubiattach + volume sha. Run only from stock Linux, never by the name "rootfs_1" from OpenWrt (there it means slot B).

## Level 1 — OpenWrt in slot A does not boot, slot B (stock 3.4.2) untouched
- U-Boot console (UART): switch the boot slot back to B. Options:
  - from U-Boot: rewrite BOOTCONFIG + BOOTCONFIG1 with `bootconfig_primaryboot1_original.bin` (`sf probe`, TFTP the file to RAM, `sf erase 0x40000 +0x10000`, `sf write <addr> 0x40000 0x10000`, same for 0x50000) — exact commands VERIFY on the UART day; (TFTP needs a cable: the PC has no Ethernet port → USB-Ethernet adapter, or Method 3 `mw.b` + `sf write` without TFTP.)
  - or from a RAM-booted OpenWrt initramfs: write the same file to `0:BOOTCONFIG` and `0:BOOTCONFIG1` (needs those partitions writable in the initramfs DT).
- Reboot → stock 3.4.2 from slot B.

## Level 2 — both NAND slots need restoring
- RAM-boot the OpenWrt initramfs (UART + TFTP), copy the backup slot images, then:
  `ubiformat /dev/mtdX -y -f mtd17_rootfs.bin` (slot B, 3.4.2) and `mtd16_rootfs_1.bin` (slot A, 1.5.2 — restored by N5 on 2026-12-01; needed again after any later test run) — raw slot images are UBI images, `ubiformat -f` keeps erase counters (as the AX830 restore instructions).
- Restore BOOTCONFIG to the original (primaryboot = 1).

## Level 3 — stock firmware runs but is damaged
- Stock web UI / `sysupgrade` with the **signed** `M01M43-3.4.2-…-sysupgrade.bin` (passes `lede-check`).

## Level 4 — U-Boot itself broken (NOR boot chain) — should never happen (boot code is never written; only APPSBLENV was, under guards)
- SPI NOR programmer (CH341A/CH347 + SOIC-8 clip), write `mtd0…mtd14` back at their offsets (4 MB image = concatenation of mtd0–14 + empty 0x3b0000–0x400000).
- Prepare the full 4 MB NOR image in advance: `recon/flash_images/nor_full_4MB.bin` (to build from the backup).

## Facts added 2026-11-29 (evening)
- **Never type `bootrecovery` in U-Boot.** It TFTPs `lede-firmware.bin` from 192.168.2.88 and **rewrites U-Boot (APPSBL) + UBI**. Disassembly shows that only the console command calls it, so no button or automatic path can trigger it. Holding Reset at power-on does NOT start a network recovery.
- U-Boot `bootipq` checks the secure-boot fuse through TrustZone (QFPROM_IS_AUTHENTICATE). Our fuse is 0, so U-Boot boots unsigned images. Level 1/2 work with our own images.
- **Level 1 without UART is impossible** if OpenWrt does not boot (C7 answered: U-Boot has no automatic slot fallback). So the UART adapter is required before the first flash.
- **TFTP from the PC:** use `notes/tools/tftp_ro_server.py` in Docker (tested; standard tftpd fails behind Docker Desktop). Steps are in `tools/uart_day.md` §2.
- **Second copy of the rescue material:** `%USERPROFILE%\Documents\suncomm_rescue_kit\` holds the RAM-test `.itb` (main + 1G fallback), the signed stock 3.4.2 image, both BOOTCONFIG files, this guide, `uart_day.md`, `BOOTCONFIG_SWITCH.md`, `tftp_ro_server.py` and `KIT_SHA256SUMS`. The mtd backup itself: the owner's copies (A3).
- The slot-switch file was verified 2026-11-29: OpenWrt's `set_bootconfig_primaryboot` gives a result byte-identical to `bootconfig_primaryboot0.bin`; only byte 0x80 changes.
- `recon/flash_images/nor_full_4MB.bin` exists (sha256 f6490584…), for Level 4.

## Recovery ladder summary
| Problem | Needs |
|---|---|
| bad OpenWrt boot | UART (switch slot) |
| both slots bad | UART + TFTP + initramfs |
| stock software damaged | stock web UI / signed image |
| bootloader damaged | SPI programmer |

# Boot-slot switch (primaryboot) — design, not executed (2026-11-29)

## Facts
- BOOTCONFIG (mtd2, NOR 0x40000) and BOOTCONFIG1 (mtd3, NOR 0x50000), 64 KiB each, **identical** today.
- Format = QSDK `qca_smem_bootconfig_info_t` (public `smem.h`): `magic_start 0xA3A2A1A0`, `age` (2), `numaltpart` (8), 16 × {name[16], primaryboot u32}, `magic_end 0xB3B2B1B0` @0x14C.
- Entry 5 = `rootfs`, primaryboot @ **0x80** = **1** (boots physical slot B @0x3e80000 = stock 3.4.2). 0 = slot A @0x80000 (**since 2026-11-30 N3: the RAM-test UBI image, not 1.5.2; 1.5.2 returns only after N5 restores `mtd16_rootfs_1.bin`**).
- SBL1 loads BOOTCONFIG into SMEM; U-Boot only reads `rootfs.primaryboot` from SMEM (`get_rootfs_active_partition`, public `smem.c`) — `age` is not used by U-Boot (SBL1's choice between the two copies is closed code → always write **both copies identically**, as the stock upgrade does).
- Prepared on the PC (nothing written): `recon/bootconfig/bootconfig_primaryboot0.bin` (only byte 0x80 changed; sha256 c0559da1…), original `bootconfig_primaryboot1_original.bin` (sha256 014482e3…).

## Method 1 — vendor way, from the running stock firmware (has /proc/boot_info)
```
echo 0 > /proc/boot_info/rootfs/primaryboot
cat /proc/boot_info/getbinary_bootconfig  > /tmp/bc0.bin
cat /proc/boot_info/getbinary_bootconfig1 > /tmp/bc1.bin
cmp /tmp/bc0.bin /tmp/bc1.bin            # must be identical; compare with prepared file (byte 0x80 = 0)
mtd write /tmp/bc0.bin 0:BOOTCONFIG       # then read back + md5
mtd write /tmp/bc1.bin 0:BOOTCONFIG1      # then read back + md5
```
## Method 2 — generic (OpenWrt or any Linux): write the prepared 64 KiB file to both partitions, verify read-back md5 after each. Needs the partitions writable in that kernel's DT.
OpenWrt main ships a helper for exactly this: `lib/functions/bootconfig.sh` → `set_bootconfig_primaryboot <file> rootfs 0` (edits the primaryboot of the named entry in a dumped copy; we then write it to both copies and check the read-back md5). Before use, compare its result byte-for-byte with our prepared `bootconfig_primaryboot0.bin`; only byte 0x80 may differ from the original.
## Method 3 — U-Boot console (UART): `sf probe; sf read …; mw.b …; sf erase/write …` on 0x40000 and 0x50000 — only with UART.

## Revert
Write `bootconfig_primaryboot1_original.bin` to both partitions (or `echo 1 > /proc/boot_info/rootfs/primaryboot` + Method 1).

## Rehearsal (recommended before OpenWrt; needs the owner present, ideally UART connected)
**Rehearsal DONE 2026-12-01 11:13–11:35 (C10 PASS):** 3.4.2 → 1.5.2 (slot A) → 3.4.2, unattended via a one-shot return script in 1.5.2 + U-Boot dead-man (not needed). Details and evidence: [C10_REHEARSAL_PLAN.md](C10_REHEARSAL_PLAN.md). Slot A pristine 1.5.2 again (N5).
1. From stock 3.4.2: Method 1 with 0 → reboot → router should boot **old stock 1.5.2 from slot A** (its own old settings/Wi-Fi in its rootfs_data!).
2. From 1.5.2: Method 1 with 1 → reboot → back to 3.4.2.
This proves the switch and the readback procedure with two known-good firmwares and costs no data. Risk: power loss during a 64 KiB NOR write (keep the second copy untouched until the first is verified).

## Order for the real install
1. N5 (restore slot A from backup), then the rehearsal (above) → leaves primaryboot = 0 (slot A selected, running 1.5.2) or switch back to 1.
2. UART: RAM-boot OpenWrt initramfs → sysupgrade into "rootfs" slot A (AX830 style, removes OEM volumes).
3. Make sure primaryboot = 0 → reboot → OpenWrt from flash; stock 3.4.2 remains in slot B.

## Checked 2026-11-29 against the backup and OpenWrt main's helper
- Our BOOTCONFIG has 8 entries: 0:QSEE, 0:DEVCFG, 0:CDT, 0:APPSBL, **0:HLOS = 0** (@0x6c), **rootfs = 1** (@0x80), 0:WIFIFW, 0:BTFW. The table ends with the end magic at 0x14C. The remaining 0x150–0xFFFF is all 0xFF.
- So the 336-byte copy that main's helpers use (`dd … bs=1 count=336`) holds the whole table. Writing those 336 bytes back with `mtd write` leaves the rest of the 64 KiB as 0xFF, the same as today.
- Main's `linksys_bootconfig_set_primaryboot` toggles both `0:HLOS` and `rootfs`. On our board, only `rootfs` matters: U-Boot reads only rootfs.primaryboot, and stock 3.4.2 left HLOS at 0 while rootfs = 1. We change **only byte 0x80**, exactly as our prepared `bootconfig_primaryboot0.bin` does. Our board does NOT use the linksys path (`platform.sh` entry = plain `nand_do_upgrade`).

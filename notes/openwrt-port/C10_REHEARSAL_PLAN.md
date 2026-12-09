# C10 — Slot-switch rehearsal (stock 3.4.2 → old stock 1.5.2 → back), prepared 2026-12-01

**Goal:** prove that changing the boot selector (BOOTCONFIG `rootfs.primaryboot`) works on this router, with two
known-good stock firmwares, before it is ever used for OpenWrt. The owner asked for it on 2026-12-01 ("verify, use safety
measures, backup plan, then proceed").

## Why it needs a special design
- PC reaches the router **only via Tailscale**; 1.5.2 has no Tailscale → no contact while 1.5.2 runs.
- 1.5.2's SSH password is unknown (differs from 3.4.2; T11) and its Wi-Fi is "5G_CPE" with another key → no login.
- → 1.5.2 must **return by itself**: a one-shot script in 1.5.2's settings area, plus a bootloader dead-man.

## Facts verified (2026-12-01)
| Fact | Evidence |
|---|---|
| BOOTCONFIG mtd2 @0x40000, BOOTCONFIG1 mtd3 @0x50000, 64 KiB, erase 4 KiB, writable (flags 0xc00), both md5 `1b279665…` | live sysfs + md5 |
| Prepared file differs from the original only at byte 0x80 (rootfs entry 1 → 0) | `recon/bootconfig/*.bin`, Python diff |
| Stock driver builds the same primaryboot-0 table except the age field (driver 3, flash 2) — we keep age 2, both copies identical | `c10_switch.sh check` PASS (live), dumps in `recon/bootconfig/live/` |
| 1.5.2 has bootconfig.ko (loaded at S10 kmodloader), `mtd`, md5sum, cmp … ; modem daemons start at S88/S99 | unsquashfs of the backup (`recon/slot_a_152/sq`) |
| 1.5.2 overlay `.fs_state` = 1, but its libfstools wipes the overlay only if `/tmp/overlay/sysupgrade.tgz` exists (none) → added files survive | disassembly of `mount_overlay` (1.5.2 and 3.4.2 identical logic) |
| Stock kernel takes over the hardware watchdog (procd pets `/dev/watchdog0`) → watchdog cannot force a return | live dmesg/sysfs |
| U-Boot has `sf` (read/erase/write), `cmp`, `test`, `saveenv`; no `itest` | strings of `mtd11_0_APPSBL.bin` |

## Tests passed (PC)
- `S11rehearse` (1.5.2 return script): **13/13** with Alpine BusyBox and **13/13 with 1.5.2's own BusyBox 1.30.1** (ARM chroot): normal return, write failure (still reboots), corrupt original (writes nothing), half-done state. `notes/tools/slot_rehearsal/test_s11.sh`
- U-Boot dead-man `rb_fix`: **8/8** in QEMU U-Boot (NOR simulated in RAM): fixes only copies still at 0, one copy per boot, rest of the 4 KiB unchanged, nothing written when already 1. `notes/tools/docker/uboot_rehearse_test.py`
- `env_rehearse.bin` (md5 `e3158d23…`) read back by libubootenv `fw_printenv`: CRC OK, exit 0.

## Run order (all on 3.4.2 via Tailscale, each step checked before the next)
1. **Prepare slot A** — `slotA_prepare.sh insert`: attach mtd16 as ubi1, mount 1.5.2's rootfs_data, add `/etc/init.d/rehearse`, `/etc/rc.d/S11rehearse`, `/etc/rehearsal/bootconfig_orig.bin`; verify; re-mount read-only; detach. (Spare slot only.)
2. **Switch** — `c10_switch.sh switch`: mtd2 := primaryboot 0, read-back md5 `158d0f21…`; only then mtd3, read-back. Any mismatch → that copy is rewritten with the original and it stops.
3. **Arm dead-man** — guarded `mtd write env_rehearse.bin /dev/mtd10`, `fw_printenv rb_armed` = yes.
4. **Reboot.** Expected: U-Boot saves `rb_armed=done` → bootipq → **1.5.2** → S11 script logs proof, writes the original BOOTCONFIG to both copies (read-back each), removes its start link, reboots → U-Boot `rb_fix` finds both copies = 1 → nothing written → **3.4.2**. About 3–5 min.
5. **After (3.4.2)**: both copies md5 `1b279665…`; `fw_printenv rb_fixed` (unset = the 1.5.2 script did it); APPSBLENV zeros (`fcd6bcb5…`); mtd0–15 = backup; proof via `slotA_prepare.sh proof`; then **N5** (slot A pristine again).

## Backup plan (what happens if …)
| Case | What returns the router to 3.4.2 |
|---|---|
| Script works (normal) | the 1.5.2 script itself (automatic) |
| Script writes but read-back fails | it still reboots → U-Boot `rb_fix` sets byte 0x80 back per copy (automatic) |
| Script hangs | its 10-minute guard reboots → `rb_fix` (automatic) |
| 1.5.2 crashes / reboots during start | next boot → `rb_fix` (automatic) |
| 1.5.2 runs but the script never starts (not expected; tested) | **someone switches the router off/on** → `rb_fix` (needs a person at home) |
| Abort before step 4 | `c10_switch.sh revert` + APPSBLENV zeros (from 3.4.2) |
| Power cut during a 64 KiB NOR write | one copy at a time; the other copy stays valid |
| Worst case (both copies broken, no boot) | UART adapter + U-Boot `sf` write of `bootconfig_primaryboot1_original.bin`, or SPI programmer with the NOR backup (rescue kit) |

Residual risk: **only the "script never starts" case needs a person** to power-cycle once. Modem: 1.5.2 returns at
S11, before its modem daemons (S88/S99) → the 5G-only setting is not touched.

## Result — 2026-12-01 11:13–11:35: C10 PASS (PROVEN-LIVE)
- 11:13 slot A prepared (INSERT PASS); 11:14 both BOOTCONFIG copies := primaryboot 0 (read-back `158d0f21…` each); dead-man armed (`e3158d23…`); reboot 11:14:55.
- **1.5.2 booted from slot A** (its proof: version 15.05.1, SMEM primaryboot 0, ubi0 on mtd16), and at 73.8 s wrote the original table to mtd2 then mtd3 (read-back `1b279665…` each), removed its start link and rebooted.
- **3.4.2 back at ~11:17** (reachable via Tailscale 11:22): primaryboot 1, ubi0 on mtd17, both copies original; `rb_fixed` not set → the U-Boot dead-man did not need to act.
- Cleanup: APPSBLENV zeros; **mtd0–15 md5 16/16 = backup**; N5 again (5/5 volumes = backup) → slot A pristine 1.5.2.
- Proven: the boot-slot switch works in both directions, from both firmwares, with the vendor table format; one-copy-at-a-time writes with read-back. Evidence: `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §C10, `nor_md5_after_c10.txt`.

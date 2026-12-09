# RAM-test image checks (PC only)

Date: 2026-11-30. Scope: the image that router step **N4** will boot:
`recon/openwrt_build_main/images_ramtest/openwrt-qualcommax-ipq50xx-suncomm_o2-initramfs-uImage.itb`
(29,398,704 B, sha256 `769b2f252657c3fdf7b436adbb29f73bebee7eb8756418d4b714a4fd93002138`, matches `SHA256SUMS`).

Why: the audit (`docs/AUDIT.md` rows S1 and S3) noted that the earlier dt-schema and QEMU kernel checks were run on the
**build-5** image, not on this RAM-test image. These checks close that gap. No router command was used.

Evidence classes as in `docs/AUDIT.md`: PROVEN-OFFLINE = shown on the PC (emulation, schema tools, file analysis).

## Summary

| Check | Result | Class | Evidence |
|---|---|---|---|
| R1 = S1 again: dt-schema on the RAM-test DTB | Same as build 5: 328 messages, 99 "only ours", **0 new messages** | PROVEN-OFFLINE | `recon/software_checks/s1_dtschema_ramtest/` |
| R2 = S3 again: RAM-test kernel boots in QEMU | Real printk records up to `Run /init as init process` and procd `init complete`; no panic/oops record | PROVEN-OFFLINE | `recon/software_checks/s3_kernel_ramtest/` |
| R3 RAM layout under stock U-Boot | No overlap; 11 MiB gap kernel→FIT, ~68 MiB gap FIT→DTB, unpacked kernel 27.3 MiB under BOOTM_LEN | PROVEN-OFFLINE (arithmetic on measured sizes; load addresses from stock env / S4) | numbers below |

## R1: dt-schema (S1 repeated)

- Tool: `notes/tools/docker/dtschema_check.sh` (dtschema 2026.9, Linux v6.18 bindings), docker `debian:bookworm-slim`, `--memory 1g`,
  `/img` = `images_ramtest`, `/ctl` = `recon/toolscan_dtc_main` (GL-B3000 control DTB).
- DTB extracted from the `.itb`: 27,072 B (build 5: 27,014 B). It contains the `read-only` and `heartbeat` strings (RAM-test changes).
- Result (`dtschema_versions.txt`): ours 328 lines, control 360, **only in ours 99** — identical to build 5.
- `diff s1_dtschema/dtschema_only_ours.txt s1_dtschema_ramtest/dtschema_only_ours.txt` → **no difference** (exit 0).
  The full normalised message list (`dtschema_suncomm-o2.txt`) is also identical.
- Meaning: the read-only partition flags and the heartbeat LED trigger add **no new schema message**. The 99 known
  messages keep their earlier explanation (`notes/software_checks.md`, S1: board name not in `qcom.yaml`; switch `mdio`
  child required by the driver; naming-style notes for keys/LEDs; PHY clocks; `nand-bus-width`).

## R2: kernel boot in QEMU (S3 repeated)

- Tool: `notes/tools/docker/kernel_boot_test.sh`, docker `debian:bookworm-slim`, `--memory 1500m`; qemu-system-aarch64 virt,
  cortex-a53 x2, 512 MB, QEMU's own DTB; guest RAM read after 150 s.
- Kernel = FIT part 0 of the RAM-test `.itb`: 29,370,236 B gzip → **38,430,728 B** arm64 Image, magic `ARMd`.
  `Linux version 6.18.64 … #0 SMP Sat Nov 28 22:16:41 2026`.
- Real printk records (`^<[0-7]>` lines of `s3_real_log.txt`, 20 lines):
  `<6>Booting Linux on physical CPU 0x0000000000 [0x410fd034]` · `<6>psci: PSCIv1.1 detected in firmware.` ·
  `<6>smp: Brought up 1 node, 2 CPUs` · `<6>Memory: 472668K/524288K available (9408K kernel code, … 24000K init …)` ·
  `<6>clocksource: Switched to clocksource arch_sys_counter` · `<6>Freeing unused kernel memory: 24000K` ·
  **`<6>[    2.809469] Run /init as init process`** · `<30>procd: - init complete -`.
- procd stages seen: `early`, `ubus`, `init`, `init complete` (same as the build-5 run).
- No panic: 0 `^<[0-7]>` records with `panic`, `Oops`, `Unable to handle`, `Internal error` or `Call trace`.
  The 6 "Oops" marker hits are the kernel's static format strings (`Oops - BRK`, `- BUG`, `- BTI` …), not log records (same as build 5).
- Proves: this exact kernel decompresses, runs SMP on two A53 cores, unpacks its initramfs and OpenWrt's procd completes init.
  Not proven (needs the board): IPQ5018 clocks/pinctrl/MSM serial, switch, modem, WiFi.

## R3: RAM layout margin under stock U-Boot

Inputs: FIT loaded at `0x44000000` (as `tftpboot 0x44000000` / NAND read in the plan), kernel load/entry `0x41000000`
(FIT property, measured with `notes/tools/fit_list.py`, crc32 + sha1 of both parts OK), `fdt_high = 0x4A400000`
(stock `bootipq`), `CONFIG_SYS_BOOTM_LEN = 64 MiB` (0x4000000). Sizes measured twice (Python gzip on the FIT part; and dumpimage `-p 0` + gunzip inside the S3 container) — both 38,430,728 B.

| Item | Start | End | Margin |
|---|---|---|---|
| Kernel Image (file, unpacked) | 0x41000000 | 0x434A6808 | — |
| Kernel incl. BSS (header `image_size` 38,797,312 B) | 0x41000000 | **0x43500000** | **11,534,336 B = 11.0 MiB** below FIT start 0x44000000 → no overlap |
| FIT (.itb, 29,398,704 B) | 0x44000000 | **0x45C096B0** | 75,393,360 B = **71.9 MiB** below 0x4A3F0000 |
| DTB (27,072 B) relocated below fdt_high | ≈0x4A3F6000 (same page as S4's `Loading Device Tree to 4a3f6000` for the 27,014 B build-5 DTB; estimate) | < 0x4A400000 | ≈68 MiB above FIT end |
| Unpacked kernel vs BOOTM_LEN | 38,430,728 B | 64 MiB = 67,108,864 B | 28,678,136 B = **27.3 MiB** spare (57 % used) |

- Kernel header `text_offset` = 0, so the kernel runs in place at 0x41000000 (2 MiB aligned).
- The kernel runs from the unpacked copy; the FIT copy at 0x44000000 is only read during unpacking, and the two ranges do not touch.
- Not covered: stock U-Boot 2016.01's own placement rules on the real board (32-bit QSDK build with AArch64 hand-over) —
  S4 used a v2023.01 U-Boot built like stock; N4 / UART log shows it directly.

## Files

- `recon/software_checks/s1_dtschema_ramtest/` (`run.txt`, `dtschema_versions.txt`, `dtschema_only_ours.txt`, `dtschema_suncomm-o2.txt`, control output, `dtschema_itb_list.txt`)
- `recon/software_checks/s3_kernel_ramtest/` (`run.txt`, `s3_result.txt`, `s3_real_log.txt`, `s3_kernel_log.txt`, `itb_list.txt`, `qemu_regs.txt`, `pmem_reply.txt`)
- Comparison runs: `recon/software_checks/s1_dtschema/`, `recon/software_checks/s3_kernel/`

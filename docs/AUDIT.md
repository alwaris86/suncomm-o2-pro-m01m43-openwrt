# Records audit — Suncomm O2 Pro (M01M43) → OpenWrt (2026-11-30, evening)

Auditor: Agent A (read-only). Nothing was run on the router, nothing was edited except this new file.
Scope: every file under `notes/` named in the task, `CLAUDE.md`, `README.md`, git history (`git log --stat`), and a spot-check of the evidence folders under `recon/`. No secrets are copied here; secret files are named by path only.

> **Update after review (2026-11-30, Agent D — see [REVIEW_NOTES.md](REVIEW_NOTES.md)):**
> - The raw router output of today's live steps now exists: `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md` (transcribed verbatim from the
>   session; local only, never in git). It covers S0, S7, S8, P1 (incl. sysfs + `/etc/fw_env.config`), P5, P6,
>   the flash check after P6 (summary only), J2, the spare-slot facts, N2 (full `fw_printenv` + 16× SAME list),
>   N3 (guards, `ubiformat`, `ubiattach`, volume sha256, dmesg detach) and the Tailscale RAM fix. Rows marked
>   "(quoted)" below for these steps now have a raw source; the per-row notes are updated.
> - The §4 corrections A–F were applied by the coordinator in the working tree (not yet committed).
> - `images_final_test/SHA256SUMS` now exists (written 15:49; all 3 files verify OK).
> - memwatch (TS-7): the log confirms it was **not** restarted after the N2 reboot (14:51).
> - New finding: the N3 time "15:01–15:07" in the notes is wrong (dmesg uptime + commit `f122499` 14:58 → ~14:56–14:58); see TIMELINE.md.

---

## 1. Summary for the owner (plain English)

- **The records are detailed and mostly trustworthy.** Almost every claim names a tool, a command and an output file, and the spot-check found the cited output files present in `recon/` (only shorthand names, no real gaps). The PC-side tests of today (QEMU 19/19, S1–S4, P2/P3, N1 and the 6/6 rehearsal) all have their result files.
- **Today's router writes are described well but not stored as raw output.** P5, P6, N2, N3, the 16-part NOR check and the image check on the router are written into `software_ramboot_plan.md` with the measured md5/sha values, but no raw output file exists in `recon/`. They are real measurements, but a reviewer can only see the quoted numbers. *(Update: a verbatim transcript now exists in `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md`.)*
- **Several documents still describe the router as it was yesterday.** The spare NAND slot (mtd16, physical 0x80000) now holds the RAM-test image, not the old stock 1.5.2. `REPORT.md`, `BOOTCONFIG_SWITCH.md`, `openwrt-port/README.md`, `versions.md`, `compatibility.md`, `RESTORE_STOCK.md` and `README.md` still say 1.5.2 is there, and `REPORT.md` and `README.md` still say "nothing flashed" and "the NOR was never written".
- **The approved NOR exception (mtd10 0:APPSBLENV, written several times today with your yes and restored to zeros each time) is recorded in one file only** (`software_ramboot_plan.md` line 63). `CLAUDE.md` rule 5, the checklist and the report still say "never write any NOR partition" with no exception.
- **The main running log `findings.md` stops at the QEMU 19/19 test.** S0–S9, P1–P8 and N1–N3 are only in `software_checks.md` and `software_ramboot_plan.md`.
- **Biggest gaps:**
  1. The N5 step (putting old stock 1.5.2 back in the spare slot) has an unclear method that disagrees with `RESTORE_STOCK.md`.
  2. The new Tailscale login exists only on the router. The PC backup is the old, logged-out identity.
  3. The documents disagree on the UART voltage (3.3 V only, or 1.8/3.3 V).
  4. The PC has no Ethernet port, so every recovery step that needs TFTP over a cable cannot be done today.
  5. The "netconsole" safety feature promised for the RAM-test image is not in the image.
  6. The 2.5G switch link, WAN socket, modem data path and 5 GHz Wi-Fi under OpenWrt are all still untested on the real router. N4 is the next test.

---

## 2. Counts per evidence class and top 10 risks

Counts over the 104 rows of the big table in §3 (one class per row: the class of the main claim; open sub-parts are named in the "gap" column):

| Class | Rows | Meaning |
|---|---|---|
| PROVEN-LIVE | 34 | measured on the real router; **10 of them only as values quoted in the notes, no raw output file** (at audit time; most now in the 2026-11-30 output log) |
| PROVEN-OFFLINE | 32 | backup analysis, emulation, build or rehearsal on the PC |
| INFERRED | 22 | disassembly, source code, sister boards — not observed |
| ASSUMED | 4 | stated without evidence (the owner's 2 backup copies, the current Tailscale identity backup, the "3.3 V console" source, the record of the approved NAND write) |
| OPEN | 12 | not done, or untested (plus many open sub-parts inside other rows, e.g. every OpenWrt-on-hardware test) |

### Top 10 risks and gaps
| # | Risk / gap | Why it matters | Where |
|---|---|---|---|
| 1 | **N5 restore method is not settled.** The plan uses `mtd write -` of the raw dump. `RESTORE_STOCK.md` uses `ubiformat -f`. The check "md5 = backup" only works for a raw byte copy. A raw write of all-0xFF pages to SPI-NAND with on-die ECC can leave pages that UBI later sees as "not erased" (INFERRED risk). | Wrong method = spare slot not cleanly restorable | `software_ramboot_plan.md` l.125, `RESTORE_STOCK.md` l.14 |
| 2 | **The name "rootfs_1" means two different physical slots.** In stock Linux, mtd16 "rootfs_1" = physical 0x80000 (slot A, now the test image). In our OpenWrt DTS, "rootfs_1" = 0x3e80000 (slot B, stock 3.4.2). A command written by name can hit the wrong slot. | Could erase the running stock 3.4.2 | `findings.md` l.1038 vs `software_ramboot_plan.md` l.104/125 |
| 3 | **There is no stock fallback in slot A until N5.** Documents still assume 1.5.2 is there. If primaryboot ever becomes 0 (BOOTCONFIG rehearsal, a vendor upgrade), U-Boot boots the RAM-test image from slot A, not stock. | The C10 rehearsal as written would not boot 1.5.2 | `BOOTCONFIG_SWITCH.md` l.6, 26–33 |
| 4 | **Records still say "nothing flashed / NOR never written".** | The owner's view of the router state would be wrong; this breaks "everything recorded" | `REPORT.md` l.9, 109; `README.md` l.12; `CLAUDE.md` l.31 |
| 5 | **N4 runs with no console and no netconsole.** If the WAN driver (953/954) and ath11k Wi-Fi both fail, the only sign is the 4G heartbeat LED. The ASUS on the WAN socket would also get a 192.168.1.x lease from the test image. | Little diagnosis on failure (the way back to stock is still safe) | `software_ramboot_plan.md` l.48–49, 131 |
| 6 | **Raw output of today's live write steps was not saved** (P5, P6, N2, N3, NOR 16/16, J2, S0, S7). *Update: closed by `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md` (transcript; full md5 list still not saved).* | The audit trail relied on quoted numbers only | §5 |
| 7 | **Tailscale identity backup is stale.** The old node was logged out on 2026-11-30, and the current state lives only in the router's `/overlay/tailscaled.state`. Checklist A6/H10 still say "captured". | Restoring the old backup will not bring back the current node | `PREFLASH_CHECKLIST.md` l.14, 107; `findings.md` l.1173 |
| 8 | **UART voltage: the documents disagree.** `hardware_to_buy.md` says to buy a 1.8/3.3 V adapter, measure, and use 1.8 V mode if TX idles at 1.8 V. `uart_day.md`, `uart_j45.md`, `CLAUDE.md` and `REPORT.md` say to use a 3.3 V adapter and stop at 1.8 V. | Wrong adapter voltage can damage a 1.8 V I/O bank | §4 items C1–C5 |
| 9 | **The PC has no Ethernet port.** The UART-day TFTP, RESTORE Level 1 (TFTP of the BOOTCONFIG file) and Level 2 all assume a cable. No USB-Ethernet adapter is on the shopping list. | The recovery ladder cannot be done right now | `software_ramboot_plan.md` l.96; `uart_day.md` §0/§2; `hardware_to_buy.md` |
| 10 | **The kernel that N4 will boot was not boot-tested in QEMU.** S3 used build 5; N4 uses `images_ramtest` (final-test config). Its unpacked size and RAM-overlap margin are not recorded, and `images_final_test/` has no SHA256SUMS. Also untested on hardware: family-D 2.5G HSGMII, WAN SerDes-1, MBIM over PCIe, QCN6122. | A first-boot failure would be harder to explain; the rule "sha256 recorded" (J1) is broken for one folder | `software_checks.md` l.33; `recon/openwrt_build_main/images_final_test/` |

---

## 3. Big table: claims, evidence class, gaps

`R` = `recon/suncomm_recon_20261128_221106`. "(quoted)" = the value is written in the notes, but no raw output file exists.

### 3a. Today's work (2026-11-30)
| Area/ID | Claim / status | Class | Evidence path | Gap / what would prove it | Suggested fix |
|---|---|---|---|---|---|
| TS-1 Tailscale tunnel | 1.96.2 → 1.104.7 in router RAM, node up, sha256 = official | PROVEN-LIVE | `recon/tunnel_20261130/up.txt`, `upgrade.txt`, `dl/expected.sha256` | — | — |
| TS-2 Autostart | `/etc/init.d/tailscale` + `/overlay/tailscaled.state` installed, boot download sha256 OK | PROVEN-LIVE | `recon/tunnel_20261130/autostart_install.txt` (SHA-MATCH, curl-exit 0) | This is a stock flash (overlay) change. It is not listed in any "current deviations from stock" register | Add a "router state register" (see §6) |
| TS-3 Survives reboots | Tailscale came back by itself after 3 reboots today (13:38, 14:10, 14:55) | PROVEN-LIVE | (quoted) `software_ramboot_plan.md` l.82, 88, 129 | `/tmp/tailscale_boot.log` is lost at each reboot; not in `findings.md` | Copy the boot log to `recon/` once (read-only); add one line to findings "Tailscale" |
| TS-4 RAM fix A+B | CLI deleted after `up`; `GOMEMLIMIT=40MiB GOGC=50`; /tmp/ts 67 → 36 MB; MemAvailable ~169 → ~200 MB | PROVEN-LIVE | `recon/tunnel_20261130/mem_check.txt`; script md5 1485820d… = `notes/tools/tailscale_init_stock.sh` (re-checked by audit) | Env of the tailscaled started by the init script after a reboot was not re-checked | Read-only: `cat /proc/$(pidof tailscaled)/environ \| tr '\0' '\n' \| grep GO` → save |
| TS-5 OOM settings | `vm.panic_on_oom=1`, `kernel.panic=3` | PROVEN-LIVE | `recon/tunnel_20261130/mem_check.txt` | — | — |
| TS-6 Cause of past auto-restarts | "likely" OOM → panic → reboot | INFERRED | none (a panic leaves no log; pstore off) | Needs a memory trace up to a restart | PC-side periodic copy of the memwatch log via Tailscale |
| TS-7 memwatch | logger every 10 min in router /tmp | OPEN → now: **not running** since the N2 reboot (INFERRED; log note) | `notes/tools/memwatch.sh`; findings l.1194; restarted after P6 (plan l.88), **no restart recorded after the N2 reboot (14:51)** | Status unknown; log lost at each reboot | Read-only check `cat /tmp/memwatch.pid; tail /tmp/memwatch.log`; restart (RAM only); pull the log to the PC |
| TS-8 Identity backup | A6/H10 "Tailscale identity captured" | ASSUMED | PC has only `R/live_config/tailscale_backup/` (old node, logged out 2026-11-30) | The current state is only on the router overlay | Copy `/overlay/tailscaled.state` to `recon/tunnel_20261130/` (private, read-only `--out`) and update A6/H10 |
| QEMU | First-boot script, fw4 TTL/HL include and signal-leds: 19/19 PASS | PROVEN-OFFLINE | `recon/qemu_openwrt_test/qemu_test_result.txt` (19 PASS / 0 FAIL, counted by audit) | Ran on the official armsr r38634, not our ipq50xx image → proves the scripts only | State the scope in findings |
| FB | First-boot template in an x86 OpenWrt container | PROVEN-OFFLINE | `recon/firstboot_test/result2.txt` | `wwan.device` unset in the container | Check on N4 / first boot |
| S0 | kexec/pstore not available on stock | PROVEN-LIVE | `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §S0; `software_checks.md` l.47; also `R/kernel_config.txt` (2026-11-28) | — | — |
| S1 | dt-schema: no functional error | PROVEN-OFFLINE | `recon/software_checks/s1_dtschema/` | Run on the build-5 DTB, not the RAM-test DTS (3 changes) | Re-run `dtschema_check.sh` on the `images_ramtest` DTB (PC) |
| S2 | Final-test rootfs boots in arm64 emulation; LAN = lan1 lan2 wan; LuCI OK | PROVEN-OFFLINE | `recon/software_checks/s2_rootfs/result.txt`; image sha 196e460b… = `images_final_test` sysupgrade (verified by audit) | No nftables/hardware in qemu-user | — |
| S3 | Build-5 kernel boots to `/init` in QEMU | PROVEN-OFFLINE | `recon/software_checks/s3_kernel/` | **Not the kernel N4 will run** (`images_ramtest` = final-test config) | Re-run `kernel_boot_test.sh` on `images_ramtest/…itb` (PC) |
| S4 | U-Boot bootm of our .itb with config@mp03.5-c1, 11/11 | PROVEN-OFFLINE | `recon/software_checks/s4_uboot/s4_result.txt` | Test U-Boot is v2023.01 arm64; stock is 32-bit QSDK 2016 with an AArch64 hand-over through TZ | N4 proves it |
| S5 | Emulate stock U-Boot | OPEN | — (skipped) | — | Not needed; N4 / UART show it |
| S6 | Switch reset marker test | OPEN | `software_checks.md` l.44 | Blocked on stock | RAM boot (E3b) |
| S7 | QMI port held by quectel-CM → not probed | PROVEN-LIVE | `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §S7; `software_checks.md` l.43 | fd scan now saved (log); MBIM over PCIe still OPEN | N4 E6 |
| S8 | WAN PHY ID 0x001cc849 on stock | PROVEN-LIVE | `recon/live_config_20261129/mdio_sysfs.txt` | SerDes-1 registers OPEN. Table row says ⏳, results say "✅ partly" | Fix the row (§4) |
| S9 | Spare-slot install without UART | OPEN | `software_checks.md` l.17 | Says "blocked by no-flash rule", but N3 has since written the spare slot (test image, approved) | Reword (§4) |
| P1 | mtd10 = 64 KiB, erase 4 KiB, writable; zeros md5 fcd6bcb5… | PROVEN-LIVE | `recon/live_config_20261129/proc_mtd.txt`; backup md5 = `recon/uboot_env/env_original.bin` = fcd6bcb5… (re-checked by audit) | now saved: `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §P1 | Save read-only |
| P2 | Env blocks built and read by libubootenv | PROVEN-OFFLINE | `recon/uboot_env/*.bin` (md5 9379211b, bad22a38, fcd6bcb5, 3f01667f, 52228b01 — verified by audit), `recon/software_checks/p3_env/p2_result.txt` | Plan l.67 still lists the superseded env_ramboot md5 ea955da1… | Fix text (§4) |
| P3/P3b | Rehearsal 9/9 + no-server fall-through after 20 s | PROVEN-OFFLINE | `recon/software_checks/p3_env/p3_result.txt`, `p3b_result.txt` | Emulated U-Boot, not stock | P6 covers the live part |
| P4 | Safe RAM-test image: 18/18 read-only, heartbeat, test Wi-Fi, **netconsole** | PROVEN-OFFLINE | `recon/openwrt_build_main/images_ramtest/SHA256SUMS` (769b2f25…), `build_ramtest.log`, `notes/dts/ipq5018-suncomm-o2.ramtest.dts` | **netconsole: not found** in `make_ramtest.py`, `openwrt_build_ramtest.sh`, the DTS, `recon/ramtest/files/` or the final-test manifest | Add kmod-netconsole + bootargs, or delete the claim (plan l.48–49) |
| P5 | U-Boot reads APPSBLENV; bootargs reach Linux (`suncomm_envtest=1`) | PROVEN-LIVE | `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §P5; plan l.79–84 | — (raw output now in the log) | Save outputs next time |
| P6 | RAM-boot env + no PC → stock boots by itself | PROVEN-LIVE | `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §P6; plan l.88 | Whether U-Boot's network/switch ever started: OPEN (plan l.89) | Only P7 (cable) or UART shows it |
| P7 | Network RAM test | OPEN | plan l.60, 96 | **Blocked: the PC has no Ethernet port** | USB-Ethernet adapter, or rely on N4 |
| P8 | Zeros back, md5 fcd6bcb5… | PROVEN-LIVE | `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §P5, §P6, §N2 (restore blocks); plan l.84, 88, 129 | The table still says "needs the owner"; the final P8 after N4 is OPEN | Update the table (§4) |
| NOR-16 | Live md5 of mtd0–mtd15 = backup after the env tests (twice) | PROVEN-LIVE | `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §"Flash integrity after P6" (summary + 3 prefixes), §N2 (16× SAME); plan l.93, 129 | Full md5 list still not saved (only SAME/prefixes); commit f122499 calls it "NOR 16/16", but mtd15 (TRAINING) is NAND | Save the md5 list; say "15 NOR + TRAINING" |
| J2 | RAM-test .itb to router /tmp, sha256 = 769b2f25… | PROVEN-LIVE | `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §J2; plan l.94; `PREFLASH_CHECKLIST.md` J2 | — | — |
| PC-ETH | The PC has no Ethernet port | PROVEN-OFFLINE | (quoted) plan l.96 (PC adapter list) | Not reflected in uart_day, B5/K4, RESTORE_STOCK, hardware_to_buy | Add a USB-Ethernet adapter to `hardware_to_buy.md`; fix the docs |
| N1 | ramtest.ubi: one volume "kernel" = .itb sha 769b2f25… | PROVEN-OFFLINE | `recon/ramtest/nand/SHA256SUMS` (sha256 a6b9c670…; md5 a653a36d… = plan l.130, verified by audit) | — | — |
| N-reh | One-shot env rehearsal 6/6 (was labelled "N3" in plan l.117; **now renamed N1b** in the working tree) | PROVEN-OFFLINE | `recon/software_checks/p3_env/n3_result.txt` | Same ID as router step N3 (ubiformat) | Rename to "N1b" (§4) |
| N2 | Real U-Boot runs `test`, clears the flag, `saveenv` writes only APPSBLENV | PROVEN-LIVE | `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §N2; plan l.129 | — (`fw_printenv` output now in the log) | — |
| N3 | mtd16 (physical 0x80000) now = RAM-test UBI; `/dev/ubi1_0` sha = 769b2f25… | PROVEN-LIVE | `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §N3; plan l.130 | Raw output now in the log; dmesg shows "mtd16 is detached" despite the ubidetach error (harmless). Time in the notes (15:01–15:07) is wrong → ~14:56–14:58 | Record in findings + state register |
| N-NAND | U-Boot can load from NAND dev 0 with `mtdparts 0x3e00000@0x80000` + `ubi read` | INFERRED | plan l.101–105 (bootipq disassembly); `notes/tools/make_uboot_env.py` (SLOT_A string checked by audit) | Not run yet | N4 |
| N4 | OpenWrt RAM test from the spare slot | OPEN | plan l.124, 131 | Needs the owner at home (power cycle) | — |
| N5 | Restore spare slot to backup | OPEN | plan l.125 | Method conflict (risk 1) | Decide: `ubiformat /dev/mtd16 -y -f mtd16_rootfs_1.bin` after the guards (name `rootfs_1` AND offset 0x80000 AND not ubi0); verify by `ubiattach` + per-volume sha vs `R/unpacked/rootfs_1/ubi/*` |
| EXC-NOR | Approved exception: mtd10 writes | PROVEN-LIVE | plan l.63 only | Missing in CLAUDE.md, PREFLASH (header + G), REPORT, findings | Apply §4 |
| EXC-NAND | Approved spare-slot write (N3) vs the owner's "no flash until all disclosed" | ASSUMED | The owner's "Yes, N2 and N3 now" quoted in plan l.128 only | Rule and exception not reconciled in any rule document | Record the approval in PREFLASH + CLAUDE.md (§4) |
| DOC-F | `findings.md` = the running log | OPEN | `findings.md` ends at QEMU 19/19 (l.1197–1203) | No S0–S9, P1–P8, N1–N3 entries | Add a short 2026-11-30 section that points to both plan files |

### 3b. Hardware facts
| Area/ID | Claim / status | Class | Evidence path | Gap / what would prove it | Suggested fix |
|---|---|---|---|---|---|
| HW-SoC | IPQ5018, board AP-MP03.5-C1, 512 MB | PROVEN-LIVE | `R/recon.txt`, `R/device_tree.dts` | — | — |
| HW-NOR | NOR = GD25LQ32, 4 MB | PROVEN-LIVE | findings l.1090 (dmesg); photo U15 marking unreadable | — | — |
| HW-NOR-V | NOR is a 1.8 V part | INFERRED | datasheet family (findings l.1090) | Board voltage not measured | Measure the VCC pin of U15 (multimeter) before any programmer use |
| HW-NAND | GD5F1GQ5REYIG, 2 KiB page, sub-page 2048 | PROVEN-LIVE | `recon/router_tools/` mtdinfo, photo U16 | — | — |
| HW-SB | Secure boot fuse off | PROVEN-LIVE | `R/recon.txt` §04; plus `recon/research_refs/uboot_disasm_handlers.txt` | — | — |
| HW-SW | Switch = RTL8367S-VB, chip id 0x6642 | INFERRED | stock driver probe accepts only 0x6642 (findings l.613); photo "RTL8367SC" | Register 0x1300 never read | N4: dmesg "found an RTL8367S-VB" |
| HW-SW-ADDR | Switch on mdio1 address 29 | INFERRED | sister EX511; stock DT `rtl-instace` has no address (audit grep of `R/device_tree.dts`) | Not observed | N4 dmesg / mdio scan |
| HW-WANPHY | WAN PHY RTL8221B-VB-CG | PROVEN-LIVE | `recon/live_config_20261129/mdio_sysfs.txt` | — | — |
| HW-WANADDR | WAN PHY address: 0 (sysfs) vs 6 (stock driver) | OPEN | findings l.1030–1033 | `uart_day.md` l.59 still says "read … at address 6" | Scan 0–31 on N4; fix uart_day (§4) |
| HW-WANPORT | WAN socket = ext port 7, HSGMII 2.5G, SerDes 1 | INFERRED | `recon/research_refs/stock_init_gsw.txt`, `stock_macForceLinkExt_full.txt`, `recon/r9_wan/stock_port_mib_20261129.txt` | Not run on OpenWrt | N4 with the ASUS on WAN |
| HW-RST39 | GPIO 39 = WAN-PHY reset; switch reset = 33 | INFERRED | findings l.1043–1049 (stock dmesg timing) | Marker test | N4 E3b |
| HW-UART | J45 = console, GPIO 20/21, 115200 | INFERRED | photos, U-Boot DT (`R/toolscan/uboot_dtb/`) | Pin order and voltage unknown | Multimeter (the owner) |
| HW-UART-V | "3.3 V logic" (uart_j45 l.9, source "stock DT") | ASSUMED | The stock DT has no voltage information | Contradicts hardware_to_buy (1.8 V possible) | Fix the text (§4); measure TX idle |
| HW-LED | LED map 5G 24/28, 4G 46/45, Wi-Fi 30/31, logo 40/44 | PROVEN-LIVE | `recon/router_tools/gpio_registers_20261129.txt` + the owner's eyes | — | — |
| HW-LIGHT | LIGHT button = GPIO 23 | PROVEN-LIVE | `recon/router_tools/light_button_test_20261129.txt` | — | — |
| HW-BTN | Reset = 38, MESH = 29 | INFERRED | stock DT + `rc.button` (agent report) | Press test | N4 E8 |
| HW-SOCK | LAN1 = port 1, LAN2 = port 0, WAN = port 5 (stock name) | PROVEN-LIVE | `recon/router_tools/socket_map_test_20261129.txt` | — | — |
| HW-WS223 | Anti-clone chip, not a blocker | INFERRED | `recon/router_tools/ws223_driver_20261129.txt` | Stock kernel behaviour on failure unknown (irrelevant) | — |
| HW-PCIe | Modem 17cb:0308/5201, Gen2 x1; USB = serial only | PROVEN-LIVE | `recon/router_tools/research_F_toolbox2_20261129.txt`, `recon/agent2_20261129/` | — | — |
| HW-ART | Caldata @0x1000/@0x4c000 valid (XOR16 0xFFFF) | PROVEN-OFFLINE | `R/mtd_backup/mtd13_0_ART.bin`, findings l.1039 | Live ath11k load OPEN | N4 E7 |
| HW-MAC | Base MAC at ledeinfo 0x18 = stock br-lan | PROVEN-OFFLINE | `R/mtd_backup/mtd14_ledeinfo.bin` | — | — |
| HW-PART | DTS partitions 18/18 = stock offsets | PROVEN-OFFLINE | `recon/live_config_20261129/dts_partitions_build3.txt`, `proc_mtd.txt` | — | — |

### 3c. Boot chain and recovery
| Area/ID | Claim / status | Class | Evidence path | Gap / what would prove it | Suggested fix |
|---|---|---|---|---|---|
| C2 | U-Boot picks `config@mp03.5-c1` | PROVEN-OFFLINE | U-Boot DT dtb_11, FIT parse | — | — |
| C3 | U-Boot boots an AArch64 FIT | INFERRED | `recon/research_refs/appsbl_strings.txt` ("Jumping to AARCH64 kernel via monitor") | Never executed | N4 |
| C4/D14 | BOOTM_LEN 64 MB, gzip present | INFERRED | `recon/research_refs/qsdk11.5_u-boot-2016_ipq5018.h`, APPSBL strings | Unpacked size of the **ramtest** kernel not recorded (build 2: 33.2 MB, build 4/5: 36.5 MB) | Record it with `fit_list.py` + gzip (PC) |
| C6 | Key stop at bootdelay=1 | INFERRED | APPSBL strings | Live | UART |
| C7 | No automatic slot fallback | INFERRED | findings l.1000–1003 (absence of strings) | — | — |
| C8 | `bootrecovery` only from the console | INFERRED | `recon/research_refs/uboot_recovery_callers.txt` | — | — |
| C9 | U-Boot does not rename our partitions | INFERRED | QSDK `fdt_fixup.c` (notes/upstream) | First flash boot | — |
| C10 | BOOTCONFIG byte 0x80 switch | PROVEN-OFFLINE | `recon/bootconfig/helper_test/result.txt` | Live rehearsal OPEN and **now impossible as written** (slot A = test image) | Rehearse only after N5 |
| SBU-1 | Stock sysupgrade cannot reinstall the same 3.4.2 | PROVEN-LIVE | `recon/careful_tests_20261129/sysupgrade_T_stock342.txt` | — | — |
| RST-L1/L2 | Restore levels 1/2 | INFERRED | `RESTORE_STOCK.md` | Need UART + TFTP over a cable (no Ethernet on the PC); never rehearsed | USB-Ethernet adapter; rehearse L2 on the RAM boot |
| RST-L4 | Full NOR image for a programmer | PROVEN-OFFLINE | `recon/flash_images/nor_full_4MB.bin` + SHA256SUMS | NOR 0x3b0000–0x400000 assumed 0xFF (never read) | Read it with `sf read` on the UART day (H7) |
| A1/A2 | mtd0–17 backup verified block by block | PROVEN-LIVE | `R/mtd_backup/backup_log.txt`, `R/extra/peb_md5_*` | — | — |
| A3 | The owner's 2 copies of mtd_backup | ASSUMED | The owner's statement only (checklist l.11) | No md5 check of the copies | The owner runs `md5sum` on both copies vs `backup_log.txt` |
| J4 | Rescue kit on C: | PROVEN-OFFLINE | `%USERPROFILE%/Documents/suncomm_rescue_kit/` (listed by audit) | **Missing for the NAND method:** `env_once_test.bin`, `env_nand_ramtest.bin`, `ramtest.ubi`, `mtd16_rootfs_1.bin` (needed for N5); the kit's `software_ramboot_plan.md` is the 14:21 copy (before Method 2); `RESTORE_STOCK.md` copy is from 2026-11-29 | Refresh the kit (PC only) |
| NOR-TAIL | NOR tail 320 KB and NAND tail 3.5 MB | OPEN | — | Only U-Boot can read them | UART (H7) |

### 3d. Image, drivers, software
| Area/ID | Claim / status | Class | Evidence path | Gap / what would prove it | Suggested fix |
|---|---|---|---|---|---|
| BLD-5 | Build 5 (read-only stock slot) | PROVEN-OFFLINE | `recon/openwrt_build_main/images/SHA256SUMS` (5bdbfae2…) | — | — |
| BLD-FB | 1G fallback image | PROVEN-OFFLINE | `images_fallback1g/SHA256SUMS` (a489e2fc…) | — | — |
| BLD-RT | RAM-test image | PROVEN-OFFLINE | `images_ramtest/SHA256SUMS` (769b2f25…) | — | — |
| BLD-FT | Final-test image (all features) | PROVEN-OFFLINE | `images_final_test/SHA256SUMS` (written 15:49 after this audit; verifies OK) | — (was: no SHA256SUMS) | Write SHA256SUMS (audit computed: sysupgrade 196e460b…, itb dabab2b6…, factory 7e7506b5…) |
| D11 | Family-D patches 950/951 apply and build | PROVEN-OFFLINE | `recon/openwrt_familyd/familyd_apply.log`, build logs | Run on hardware OPEN | N4 |
| D11-2G5 | Family D at 2.5G HSGMII | OPEN | — (nobody has tested it, findings l.616) | — | N4; 1G fallback ready |
| D15 | Modem patch 952 in the kernel | PROVEN-OFFLINE | `recon/research_refs/openwrt-main-6.18.64_pci_generic.c`, build check | MBIM data over PCIe OPEN | N4 E6 |
| D16 | WAN patches 953/954 compile (-Werror) | PROVEN-OFFLINE | `recon/r9_wan/compile_test.log`, `compile_test_954.log` | Run on hardware OPEN | N4 E4 |
| MM-1 | Empty `allowedmode` → MM sets "any" | INFERRED | `recon/agent_20261129/mm_proto_allowedmode.txt` | — | Template sets `allowedmode 5g` (QEMU PASS) |
| MM-2 | Two modem objects (PCIe + USB) expected | INFERRED | `notes/agent2_report_20261129.md` §C | — | N4 `mmcli -L` |
| MODEM-NV | 5G lock and bands survive the flash (stored in the modem) | INFERRED | Quectel behaviour; AT reads | Never tested across a host change | N4 `AT+QNWPREFCFG` read |
| IPv6-1 | Carrier routes the whole /64 | PROVEN-LIVE | `recon/ipv6_test2_20261129/` | OpenWrt side OPEN | N4 / first boot E11 |
| TTL-S | Stock forwards SYNs with TTL 64 | PROVEN-LIVE | `recon/careful_tests_20261129/ttl_capture.txt` | — | — |
| TTL-O | nft include loads, TTL/HL 64 | PROVEN-OFFLINE | `recon/qemu_openwrt_test/qemu_test_result.txt` | Real netdev name (wwan*?) OPEN | N4 E11b |
| REG-MY | Ch 128 / HE160 legal in MY at 23 dBm | PROVEN-OFFLINE | `recon/research_refs/wireless-regdb_db.txt` | Live `iw reg get` | N4 |
| LED-SCR | signal-leds rules | PROVEN-OFFLINE | `recon/agent_20261129/signal_leds_test/`, QEMU test | — | — |
| WATCHCAT | watchcat config fix (restart wwan first) | PROVEN-OFFLINE | `software_checks.md` l.32 (option names checked in the image) | — | — |
| PERF | Stock speed/CPU/thermal baselines | PROVEN-LIVE | `recon/agent2_20261129/`, `recon/router_tools/research_D_cpu_rerun_20261129.txt` | OpenWrt numbers OPEN (E9/E10, O15) | N4 |
| CVE | cve-bin-tool full scan | OPEN | `notes/unfinished_jobs.md` K2/R3 | Needs > 3 GB RAM | With the owner present, or skip (NVD + Grype exist) |
| SCAN | Only TCP 22/53/80 open | PROVEN-LIVE | `recon/toolscan_nmap/tcp_all65535_open.txt` | — | — |
| DIAG | Modem DIAG works via ttyUSB0 | PROVEN-LIVE | `R/extra/diag2_qcsuper.txt`, captures | — | — |
| LMON | lmonitor restarts the modem on "coffline" | INFERRED | file analysis (findings l.966–973) | Not observed | — (stock only) |
| GNB | gNB 1702561 (24-bit split) | INFERRED | `R/extra/signal_log_20261129_clean.csv` | CellMapper | The owner (optional) |
| STOCK-CH | Stock 2.4 GHz now channel 1 (was 6) | PROVEN-LIVE | `recon/stock_changes_20261129/` | Checklist H1/E7b still say ch 6 | §4 |
| DOC-NUL | `findings.md` contains one NUL byte (l.695) and CRLF line ends | PROVEN-OFFLINE | audit byte check (1 NUL, 1142 CR) | git and grep treat it as binary (no readable diffs) | Replace the NUL with the text `\0`; convert to LF |
| DOC-PII | `findings.md` l.1177 contains a personal account identifier | PROVEN-OFFLINE | audit read | git-tracked file (private repo) | Replace the bracket with "The owner's account" |

---

## 4. Inconsistencies — exact corrections for the coordinator

Format: file (line): old text → new text. Line numbers are as of this audit. `README.md` is generated by `notes/tools/make_readme.py`: fix `PREFLASH_CHECKLIST.md` first, then re-run the script (do not edit `README.md` by hand, except its status line, which the script writes; change it in the script's template if needed).

### A. Spare slot now holds the RAM-test image (1.5.2 gone until N5)
- **A1** `notes/openwrt-port/BOOTCONFIG_SWITCH.md` (6)
  old: `- Entry 5 = \`rootfs\`, primaryboot @ **0x80** = **1** (boots physical slot B @0x3e80000 = stock 3.4.2). 0 = slot A @0x80000 (now old stock 1.5.2).`
  new: `- Entry 5 = \`rootfs\`, primaryboot @ **0x80** = **1** (boots physical slot B @0x3e80000 = stock 3.4.2). 0 = slot A @0x80000 (**since 2026-11-30 N3: the RAM-test UBI image, not 1.5.2; 1.5.2 returns only after N5 restores \`mtd16_rootfs_1.bin\`**).`
- **A2** `BOOTCONFIG_SWITCH.md` (26) — add as the first line under the heading "Rehearsal":
  new: `**Not possible until N5:** slot A holds the RAM-test image. Setting primaryboot = 0 now would boot that test image, not 1.5.2. Do N5 first, verify slot A = backup, then rehearse.`
- **A3** `BOOTCONFIG_SWITCH.md` (32)
  old: `1. Rehearsal (above) → leaves primaryboot = 0 (slot A selected, running 1.5.2) or switch back to 1.`
  new: `1. N5 (restore slot A from backup), then the rehearsal (above) → leaves primaryboot = 0 (slot A selected, running 1.5.2) or switch back to 1.`
- **A4** `notes/openwrt-port/README.md` (28)
  old: `(physical slot A, now the old 1.5.2)`
  new: `(physical slot A; since 2026-11-30 it holds the RAM-test UBI — N3; 1.5.2 back after N5)`
- **A5** `notes/versions.md` (9)
  old: `| Spare slot firmware | 1.5.2-20230216 | (older) |`
  new: `| Spare slot firmware | 1.5.2-20230216 until 2026-11-30; now RAM-test UBI (volume "kernel", sha 769b2f25…) until N5 | backup \`mtd16_rootfs_1.bin\` |`
- **A6** `notes/compatibility.md` (17)
  old fragment: `(0x80000, now old 1.5.2)`
  new fragment: `(0x80000; old 1.5.2 until 2026-11-30, now the RAM-test image until N5)`
- **A7** `notes/findings.md` (310)
  old fragment: `("rootfs" @0x80000, today old 1.5.2)`
  new fragment: `("rootfs" @0x80000, old 1.5.2 on 2026-11-29; RAM-test image since 2026-11-30 N3)`
- **A8** `notes/REPORT.md` (25)
  old fragment: `slot A (old stock 1.5.2) and slot B (current stock 3.4.2, active)`
  new fragment: `slot A (old stock 1.5.2 until 30 Nov; now the OpenWrt RAM-test image, to be restored) and slot B (current stock 3.4.2, active)`
- **A9** `notes/REPORT.md` (101)
  old: `2. The **slot-switch rehearsal** (stock 3.4.2 → old 1.5.2 → back) to prove the method with two known-good firmwares.`
  new: `2. The **slot-switch rehearsal** (stock 3.4.2 → old 1.5.2 → back) — only after slot A is restored (N5).`
- **A10** `notes/openwrt-port/RESTORE_STOCK.md` (14)
  old fragment: `and optionally \`mtd16_rootfs_1.bin\` (slot A, 1.5.2)`
  new fragment: `and \`mtd16_rootfs_1.bin\` (slot A, 1.5.2 — **required since 2026-11-30**, slot A holds the RAM-test image until N5)`
- **A11** `RESTORE_STOCK.md` — insert before "## Level 1":
  new: `## Level 0 — undo the 2026-11-30 test state (stock running, no UART needed)`
  `- APPSBLENV: guarded write of \`recon/uboot_env/env_original.bin\` to /dev/mtd10 (name 0:APPSBLENV, size 65536), read-back md5 fcd6bcb5….`
  `- Spare slot: N5 — restore physical 0x80000 (stock name mtd16 "rootfs_1") from \`mtd16_rootfs_1.bin\` with \`ubiformat -f\`; verify by ubiattach + volume sha. Run only from stock Linux, never by the name "rootfs_1" from OpenWrt (there it means slot B).`
- **A12** `notes/software_ramboot_plan.md` (104) — append to the line:
  new: ` **[State change 2026-11-30 15:07: now holds the RAM-test UBI (N3); 1.5.2 returns at N5.]**`

### B. Approved NOR (mtd10) and NAND (mtd16) writes — record the exception
- **B1** `CLAUDE.md` (31)
  old: `5. The NOR boot chain (mtd0–14) has NO spare copy: APPSBL_1, QSEE_1, DEVCFG_1, CDT_1 are empty. Never write any NOR partition. Flash writes go only to the inactive NAND slot.`
  new: `5. The NOR boot chain (mtd0–14) has NO spare copy: APPSBL_1, QSEE_1, DEVCFG_1, CDT_1 are empty. Never write any NOR partition. **Only exception (owner-approved per exact command, 2026-11-30): mtd10 \`0:APPSBLENV\` (U-Boot settings, not boot code) — guarded write by device + size + md5, read-back, then zeros restored (md5 fcd6bcb5…) and full mtd0–15 md5 compare with the backup.** Flash writes otherwise go only to the inactive NAND slot (physical 0x80000 = stock mtd16 "rootfs_1").`
- **B2** `CLAUDE.md` (after 41) — add:
  new: `- Router state 2026-11-30: spare slot mtd16 (physical 0x80000) holds the OpenWrt RAM-test UBI (N3), not stock 1.5.2, until N5; APPSBLENV = zeros (= backup); Tailscale autostart in /overlay. See notes/software_ramboot_plan.md.`
- **B3** `CLAUDE.md` (47)
  old: `buy 3.3V USB-TTL adapter (never 5V).`
  new: `buy a USB-TTL adapter switchable 1.8 V / 3.3 V (never 5 V); measure J45 TX idle first (notes/tools/hardware_to_buy.md).`
- **B4** `CLAUDE.md` (50)
  old: `6. Test from RAM only (initramfs via TFTP). No flash writes.`
  new: `6. Test from RAM only: initramfs via TFTP (UART/cable), or the approved NAND one-shot method (image in the spare slot, loaded once; notes/software_ramboot_plan.md N1–N5). No writes to the active slot or the boot chain.`
- **B5** `notes/PREFLASH_CHECKLIST.md` (4)
  old: `Rule: **no flash write until every item in sections A–F is ✅** (the owner's rule). Each write step needs the owner's explicit yes.`
  new: `Rule: **no OpenWrt install until every item in sections A–F is ✅** (the owner's rule). Each write step needs the owner's explicit yes. Approved test writes so far (2026-11-30): mtd10 0:APPSBLENV (P5, P6, N2; zeros restored each time, mtd0–15 md5 = backup) and the spare slot mtd16 (N3, RAM-test image; restore = N5).`
- **B6** `PREFLASH_CHECKLIST.md` (161)
  old: `- Write NOR boot chain (SBL1, QSEE, DEVCFG, CDT, APPSBL, ART, ledeinfo) — no spare copies.`
  new: `- Write NOR boot chain (SBL1, MIBIB, BOOTCONFIG outside F2, QSEE, DEVCFG, CDT, APPSBL, ART, ledeinfo) — no spare copies. (APPSBLENV = settings only; approved exception with guards, see header.)`
- **B7** `notes/REPORT.md` (9)
  old: `- **Nothing has been flashed. The router runs exactly as before.**`
  new: `- **OpenWrt is not installed. Stock 3.4.2 runs from slot B as before.** Approved test writes on 30 Nov: the U-Boot settings area (restored to zeros each time) and the spare slot (now holds the RAM-test image; old 1.5.2 to be restored from the backup).`
- **B8** `notes/REPORT.md` (109)
  old: `| Damaging the boot chip (NOR) | Never written. Only the inactive NAND slot and the one-byte slot table are ever touched, each with your yes. A full NOR image for a programmer exists |`
  new: `| Damaging the boot chip (NOR) | Boot code never written. Only the settings area 0:APPSBLENV was written (approved, guarded, zeros restored; all NOR md5 = backup afterwards). A full NOR image for a programmer exists |`
- **B9** `notes/findings.md` (555) — append after "**Never write to the NOR (mtd0–14).**":
  new: ` (Exception approved 2026-11-30: mtd10 APPSBLENV only, see software_ramboot_plan.md.)`
- **B10** `notes/openwrt-port/RESTORE_STOCK.md` (20)
  old: `## Level 4 — U-Boot itself broken (NOR boot chain) — should never happen (we never write it)`
  new: `## Level 4 — U-Boot itself broken (NOR boot chain) — should never happen (boot code is never written; only APPSBLENV was, under guards)`
- **B11** `notes/software_checks.md` (17)
  old: `| **FLASH WRITE** — blocked by the owner's rule "no flash until all disclosed" | ⛔ not now |`
  new: `| **FLASH WRITE** of an OpenWrt install — blocked by the owner's rule "no flash until all disclosed". (A RAM-test image in the spare slot was approved separately: N3, 2026-11-30.) | ⛔ not now |`
- **B12** `README.md` (12) (via make_readme.py template)
  old: `**Status:** nothing flashed yet. Test images build; RAM-boot test pending (needs a 3.3 V UART adapter).`
  new: `**Status:** OpenWrt not installed. RAM-test image staged in the spare NAND slot (one-shot test N4 pending); UART adapter (1.8/3.3 V) still to buy.`

### C. UART voltage (one rule everywhere = hardware_to_buy.md)
- **C1** `notes/tools/uart_day.md` (8)
  old: `the 3.3 V USB-serial adapter (never 5 V)`
  new: `the 1.8 V / 3.3 V switchable USB-serial adapter (never 5 V)`
- **C2** `uart_day.md` (15)
  old fragment: `stop if any pin shows 5 V or 1.8 V`
  new fragment: `stop if any pin shows 5 V; if TX idles at ~1.8 V, set the adapter to 1.8 V`
- **C3** `uart_day.md` (16)
  old fragment: `Adapter: 3.3 V USB-TTL (CP2102/CH340/FT232), **never 5 V**.`
  new fragment: `Adapter: USB-TTL set to the measured level (3.3 V or 1.8 V), **never 5 V**.`
- **C4** `notes/openwrt-port/final-image/uart_j45.md` (9)
  old fragment: `**115200 8N1**, 3.3 V logic | stock DT + stock bootargs; DTS \`serial_0_pins\``
  new fragment: `**115200 8N1**; logic level NOT documented (sibling M01K43: 3.3 V; IPQ5018 has 1.8 V banks) → measure | stock DT + stock bootargs; DTS \`serial_0_pins\``
- **C5** `uart_j45.md` (33)
  old fragment: `If a pin shows **5 V** or **1.8 V**, stop. That pin must never go to the adapter, and the plan needs a re-check (1.8 V logic needs a different adapter).`
  new fragment: `If a pin shows a steady **5 V**, stop. If TX idles at **~1.8 V**, the board uses 1.8 V logic: switch the adapter to 1.8 V (hardware_to_buy.md §1).`
- **C6** `uart_j45.md` (18) and (56): replace `The 3.3 V USB-serial adapter … set to **3.3 V**` / `3.3 V adapter only` with `the switchable adapter, set to the level measured in Step 2`.
- **C7** `notes/REPORT.md` (17)
  old fragment: `the 3.3 V USB-serial adapter`
  new fragment: `the USB-serial adapter (switchable 1.8 V / 3.3 V)`
- **C8** `notes/REPORT.md` (114)
  old fragment: `Measure first; 3.3 V adapter; never connect VCC`
  new fragment: `Measure first; adapter set to the measured 1.8 V or 3.3 V; never 5 V; never connect VCC`

### D. PC has no Ethernet port
- **D1** `notes/PREFLASH_CHECKLIST.md` (B5)
  old: `| B5 | PC connected to a LAN port by cable | 👤 ❌ | — (day checklist: \`tools/uart_day.md\` §0) |`
  new: `| B5 | PC connected to a LAN port by cable | 👤 ❌ **PC has no Ethernet port (2026-11-30) → USB-Ethernet adapter needed** | — (day checklist: \`tools/uart_day.md\` §0) |`
- **D2** `uart_day.md` (7) — append: ` **This PC has no Ethernet port: use a USB-Ethernet adapter.**`
- **D3** `notes/tools/hardware_to_buy.md` — add a section:
  new: `## 1b. USB-Ethernet adapter — needed for any TFTP/cable work (P7, UART-day RAM boot, RESTORE Level 1/2). The PC has no Ethernet port (found 2026-11-30). Any USB 3.0 gigabit adapter (RTL8153 / AX88179) works on Windows without drivers.`
- **D4** `notes/openwrt-port/RESTORE_STOCK.md` (8) — append to the bullet: ` (TFTP needs a cable: the PC has no Ethernet port → USB-Ethernet adapter, or Method 3 \`mw.b\` + \`sf write\` without TFTP.)`

### E. Checklist / plan status that changed
- **E1** `PREFLASH_CHECKLIST.md` (75) E6b
  old fragment: `MM not in RAM image → add to a RAM build or test on first boot of final image`
  new fragment: `MM is in build 4/5 and in the RAM-test image (images_ramtest) → test on N4`
- **E2** `notes/unfinished_jobs.md` (91) R10
  old fragment: `| MM not in the RAM test image | add \`modemmanager\` to a RAM build, or test on first boot of the final image |`
  new fragment: `| MM is in the RAM-test image (P4) | test on N4 |`
- **E3** `notes/unfinished_jobs.md` (18)
  old: `| R4 | OpenWrt main build | **DONE**: build 1 (14:21), build 2 (16:32, +952/tailscale/TTL), build 3 running (+953 WAN, ports, LIGHT, LEDs) |`
  new: `| R4 | OpenWrt main build | **DONE**: builds 1–5, 1G fallback, final-test (2026-11-30 06:5x), RAM-test (2026-11-30 13:53) |`
- **E4** `PREFLASH_CHECKLIST.md` (151) M2
  old: `| M2 | IPv6: odhcpd relay mode (carrier gives no prefix delegation) |`
  new: `| M2 | IPv6: method 1 = carrier /64 on LAN (\`lan.ip6assign 64\`, odhcpd server); relay 2nd, NAT66 3rd (E11, ipv6.md) |`
- **E5** `notes/enhancements.md` (10) E1 — replace the OpenWrt-plan cell `odhcpd **relay** mode … alternative NAT66 (fw4 \`masq6\`)` with `method 1: carrier /64 on LAN (proven routable 2026-11-29 test 2); relay 2nd; NAT66 3rd`.
- **E6** `PREFLASH_CHECKLIST.md` (98) H1
  old fragment: `channels (2.4 ch 6 HE20; 5 GHz ch 128 HE160)`
  new fragment: `channels (2.4 ch 1 HE20 since 2026-11-29 stock change B; 5 GHz ch 128 HE160)`
- **E7** `PREFLASH_CHECKLIST.md` (77) E7b
  old fragment: `2.4 GHz ch 6, 27 dBm`
  new fragment: `2.4 GHz ch 6 → ch 1 since 2026-11-29, 27 dBm`
- **E8** `PREFLASH_CHECKLIST.md` (14) A6 and (107) H10 — status `✅` → `⏳ old identity only: node re-logged in 2026-11-30; copy the current /overlay/tailscaled.state to recon (private)`.
- **E9** `PREFLASH_CHECKLIST.md` (50) D4
  old fragment: `✅ build 2 2026-11-29 16:32`
  new fragment: `✅ build 5 (images/, 5bdbfae2…) + RAM-test (images_ramtest/, 769b2f25…) + final-test (images_final_test/, no SHA256SUMS yet)`
- **E10** `PREFLASH_CHECKLIST.md` (126) J4
  old fragment: `— refresh after build 4`
  new fragment: `— holds build 5 + ramboot_no_uart/ (P-method); add env_once_test.bin, env_nand_ramtest.bin, ramtest.ubi, mtd16_rootfs_1.bin (N5) and the current plan/RESTORE files`
- **E11** `PREFLASH_CHECKLIST.md` (64) section E header
  old: `## E. RAM-boot verification (initramfs via UART — nothing written) 🔧`
  new: `## E. RAM-boot verification (initramfs via UART, or NAND one-shot N4 — no write to the active slot/boot chain)`
- **E12** `notes/software_ramboot_plan.md` (60) P7 status `needs the owner` → `⛔ blocked: PC has no Ethernet port → replaced by N4 (or USB-Ethernet adapter)`.
- **E13** `software_ramboot_plan.md` (61) P8 status `needs the owner` → `✅ done after P5, P6, N2 (md5 fcd6bcb5…); final P8 after N4`.
- **E14** `software_ramboot_plan.md` (67)
  old fragment: `env_ramboot.bin md5 ea955da1…`
  new fragment: `env_ramboot.bin md5 ea955da1… (superseded by bad22a38… before P6, see l.87)`
- **E15** `software_ramboot_plan.md` (117)
  old fragment: `- **N3 ✅ 6/6** \`uboot_once_rehearsal.py\``
  new fragment: `- **N1b ✅ 6/6 (PC rehearsal)** \`uboot_once_rehearsal.py\``
- **E16** `software_ramboot_plan.md` (48–49) — either add netconsole to the RAM-test build, or change
  old fragment: `and sends its kernel log over the network (netconsole) as early as possible.`
  new fragment: `(netconsole is NOT in the current RAM-test image — add kmod-netconsole if wanted).`
- **E17** `software_ramboot_plan.md` (125) N5
  old: `| N5 | restore spare slot from \`mtd16_rootfs_1.bin\` (stream → \`mtd write - rootfs_1\`), md5 = backup | mtd16 | yes |`
  new: `| N5 | from stock Linux only: guards (mtd16 name rootfs_1 AND offset 0x80000 AND ubi0 on mtd17) → \`ubiformat /dev/mtd16 -y -f mtd16_rootfs_1.bin\` (same as RESTORE_STOCK L2); verify: ubiattach -m 16 + per-volume sha = backup volumes, ubidetach | mtd16 | yes |`
- **E18** `notes/software_checks.md` (16) S8
  old fragment: `| router | none (read-only) | ⏳ |`
  new fragment: `| router | none (read-only) | ✅ partly (PHY ID) / SerDes regs → RAM test |`
- **E19** `notes/openwrt-port/README.md` (1, 12, 15)
  old: `(prepared 2026-11-29; test build running, not run on the router yet)` → new: `(prepared 2026-11-29; builds 1–5 + RAM-test done; not run on the router yet)`
  old: `Compiles: 0 errors, 6 warnings` → new: `Compiles: 0 errors, 3 warnings (lan1/lan2/wan version)`
  old: `| ready (lan1–lan5) |` → new: `| ready (\`lan1 lan2 wan\`) |`
- **E20** `notes/tools/uart_day.md` (51)
  old fragment: `and the link on lan1–5.`
  new fragment: `and the link on lan1, lan2 and wan.`
- **E21** `uart_day.md` (59)
  old fragment: `then read the PHY ID registers 2/3 at address 6`
  new fragment: `then scan addresses 0–31 (stock Linux found the PHY at address 0; the stock driver uses "6") and read PHY ID registers 2/3`
- **E22** `uart_day.md` (64)
  old fragment: `If ModemManager is in the image (build 4):`
  new fragment: `ModemManager is in build 4/5 and the RAM-test image:`
- **E23** `notes/openwrt-port/RESTORE_STOCK.md` (27)
  old fragment: `(no automatic slot fallback is known; C7 is still open)`
  new fragment: `(C7 answered: U-Boot has no automatic slot fallback)`
- **E24** `notes/tools/memwatch.sh` (3)
  old: `# Start: sh /tmp/memwatch.sh &   Stop: kill $(cat /tmp/memwatch.pid)`
  new: `# Start: start-stop-daemon -S -b -x /bin/sh -- /tmp/memwatch.sh   (plain "&" dies with the SSH session)   Stop: kill $(cat /tmp/memwatch.pid)`
- **E25** `notes/enhancements.md` (25) E10
  old fragment: `official package (1.104.1, 10.6 MB)`
  new fragment: `official package (1.104.6 in our builds; stock runs 1.104.7 since 2026-11-30)`
- **E26** `notes/tools_matrix.md` (11)
  old fragment: `squashfs step needs \`sasquatch\` (not installed)`
  new fragment: `squashfs step needed \`sasquatch\` (installed 2026-11-29, O2 done)`

### F. Stale "limits" table at the top of findings.md
- **F1** `notes/findings.md` (19)
  old: `| U-Boot boots a 64-bit kernel? (main brick risk) | needs U-Boot console | UART: RAM-only boot of the GL-B3000 initramfs |`
  new: `| U-Boot boots a 64-bit kernel? (main brick risk) | code present (strings), not executed | N4 NAND one-shot test, or UART RAM boot |`
- **F2** `findings.md` (20)
  old: `| Realtek switch chip revision (rtl8365mb support) | registers 0x1300/0x1301 not exposed read-only | chip marking photo, or UART/U-Boot MDIO read |`
  new: `| Realtek switch chip revision | answered by stock driver code: 0x6642 (family D); register read on the RAM test | N4 dmesg |`
- **F3** `findings.md` (22)
  old: `| \`bootrecovery\` trigger | see blocked item 2 | UART, or reset-button TFTP watch test |`
  new: `| \`bootrecovery\` trigger | SOLVED 2026-11-29 by disassembly: console command only | — |`
- **F4** `findings.md` (25)
  old: `| "ws223" chip on GPIO 25/26 | not identifiable by software | PCB photo |`
  new: `| "ws223" chip on GPIO 25/26 | SOLVED 2026-11-29: Suncomm anti-clone chip, stock kernel only | — |`
- **F5** `findings.md` (1002) — append: ` (2026-11-30: the NAND one-shot method N1–N5 gives a RAM test without UART; a working UART is still required before any OpenWrt install.)` Also update the memory note "no-uart-path" or this line so both say the same.
- **F6** `findings.md` (695) — replace the NUL byte inside `${nameraw//S'…'/}` with the visible text `\0`.
- **F7** `findings.md` (1177) — replace the account bracket after "Tailscale 1.102.4" with `(the owner's account)`.

### G. Outside the repo (for the coordinator to mention)
- The auto-memory reminder "REMIND: adapter + reset test" still lists the reset-button TFTP test. The records say it was DROPPED (`unfinished_jobs.md` H9, checklist C8). Only the adapter part is still valid.

---

## 5. Cited evidence that does not exist (or exists only as quoted text)

| Cited / claimed | Where cited | What exists |
|---|---|---|
| netconsole in the RAM-test image | `software_ramboot_plan.md` l.48–49 (Mitigation), P4 row "netconsole" | Not in `make_ramtest.py`, `openwrt_build_ramtest.sh`, the ramtest DTS, `recon/ramtest/files/`, or the final-test manifest (0 hits) |
| Raw router output of P5 (cmdline with marker), P6, N2 (`fw_printenv`), N3 (`ubiformat`, `ubiattach`, `ubi1_0` sha), the mtd0–15 md5 compare, J2, S0, S7 | `software_ramboot_plan.md` l.79–94, 129–130; `software_checks.md` l.43, 47 | At audit time: quoted only. **Now:** `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md` (verbatim transcription; the full mtd0–15 md5 list is still only SAME/prefixes) |
| `recon/openwrt_build_main/images_final_test/SHA256SUMS` | Implied by J1 ("sha256 recorded") and S2 (sha 196e460b…) | Missing at audit time; **now present** (15:49, verifies OK) |
| Current Tailscale node state on the PC | A6/H10 "captured" | Only the old, logged-out state in `R/live_config/tailscale_backup/` |
| Rescue-kit files for the NAND method and N5 | Plan l.98 "Rescue kit updated" | `ramboot_no_uart/` has env_marker/original/ramboot, the RAM-test .itb, p7 checks and the 14:21 plan; **no** env_once_test, env_nand_ramtest, ramtest.ubi, mtd16_rootfs_1.bin |
| memwatch log | findings l.1194 | Only in router `/tmp/memwatch.log` (lost at reboot), no PC copy |
| The owner's two copies of mtd_backup | Checklist A3 | Statement only, no md5 record |
| Source for "3.3 V logic" of the console | `uart_j45.md` l.9 ("stock DT") | The stock DT has no voltage property |
| Switch MDIO address 29 | Checklist E3, DTS | Not in the stock DT (`rtl-instace` has no address); it is the EX511 value |
| `notes/tools/tftp_watch.log` | `findings.md` l.324 | Deleted by design (the note says so). OK |
| `R/extra/conntrack_sample1-3.txt`, `R/extra/peb_md5_mtd16_read1/2.txt` | `findings.md` | Exist as separate files (shorthand). OK |
| All other spot-checked paths | software_checks/*, uboot_env/*, ramtest/nand/*, qemu_openwrt_test/*, build SHA256SUMS, mtd_backup/, bootconfig/, flash_images/, research_refs/*, r9_wan/*, careful_tests/*, ipv6_test2/*, live_config_20261129/*, router_tools/*, agent*/ | Present |

---

## 6. Open and partly-done items — cheapest safe way to close each

| Item | Cheapest safe way | Category |
|---|---|---|
| Record today's work in `findings.md` (S0–S9, P1–P8, N1–N3, NOR exception, state change) | Write a short section with links to both plan files | PC-only |
| Apply the §4 corrections; re-run `make_readme.py`; commit | Edit text | PC-only |
| `images_final_test/SHA256SUMS` | `sha256sum` in the folder | PC-only |
| Unpacked kernel size of `images_ramtest` + RAM-overlap margin | `fit_list.py` + gzip measure (as for builds 2/4) | PC-only |
| S3 on the RAM-test kernel; S1 on the RAM-test DTB | Re-run `kernel_boot_test.sh`, `dtschema_check.sh` | PC-only |
| netconsole (add or drop the claim) | Add `kmod-netconsole` + bootargs and rebuild the RAM-test image (then redo N1–N3), or drop the claim | PC-only (rebuild needs a new N3 = the owner) |
| N5 method decision (ubiformat vs mtd write; verification by volume sha) | Write it down; compare with `RESTORE_STOCK.md` L2; dry-run the guard script | PC-only |
| Rescue kit refresh (N files, mtd16 backup, current plan/RESTORE) | Copy + SHA256SUMS | PC-only |
| `findings.md` NUL byte + CRLF; personal identifier on l.1177 | Edit | PC-only |
| Router state register (all deviations from factory) | New table: Tailscale init + state (overlay), 2.4 GHz ch 1, quagga/ledetools/breakpad disabled, zerotier disabled, uhttpd firmware section removed, lte-watchdog removed, APPSBLENV = zeros, mtd16 = test image | PC-only |
| Tailscale current state backup | `suncomm_run.py --out` of `/overlay/tailscaled.state` (private, never print) | Read-only router |
| GOMEMLIMIT active after reboot; memwatch status | `/proc/<pid>/environ`, `cat /tmp/memwatch.pid` | Read-only router (restarting memwatch = RAM only, the owner's yes) |
| Save raw outputs for P1 extras (sysfs mtd10, fw_env.config) and a fresh mtd0–15 md5 list | `md5sum /dev/mtdNro` → `recon/` | Read-only router |
| N4 (OpenWrt RAM test: switch, WAN 953/954, MBIM, ath11k, LEDs/buttons, MM, IPv6, TTL, thermal, speed; WAN-PHY address; switch MDIO 29; 0x6642) | Write env_nand_ramtest → reboot → p7 checks → power cycle → zeros back | Needs the owner (at home) |
| Final P8 + NOR md5 compare after N4 | Guarded zeros write, md5 list | Needs the owner (approval) |
| N5 restore spare slot, then C10 rehearsal | After N4 | After N4 (the owner) |
| S6/E3b switch reset 39 vs 33 | Marker test on the RAM boot | After N4 (needs a console or SSH into the RAM test) |
| E7c 5 GHz survey | `iw survey dump` on OpenWrt | After N4 |
| O15 64-bit crypto speed | `openssl speed` on OpenWrt | After N4 |
| A3 copies verified | The owner runs md5 on both copies | Needs the owner |
| B1 adapter, J45 pin order (R11), UART voltage | Buy the switchable adapter; multimeter | Needs UART + the owner |
| USB-Ethernet adapter | Buy (≈ cheap) | Needs the owner |
| C3/C6 live, H7 NOR/NAND tails, U-Boot printenv/smeminfo, boot log | `uart_assistant.py`, `sf read` | Needs UART |
| A8 programmer (optional) | 1.8 V-capable CH347 / CH341A + 1.8 V adapter | Needs the owner |
| H9 OpenWrt password; K1–K5 day conditions | The owner | Needs the owner |
| K2/R3 cve-bin-tool | The owner present, WSL 6 GB; or close as covered by NVD + Grype | PC-only (with the owner) |
| O10 gNB confirmation | CellMapper | Needs the owner (optional) |
| I3 post-flash cell check | After install | After N4 / install |

## 7. Addendum 2026-12-01 — items re-classified by the cable-free router runs (coordinator)

The audit above was written before any OpenWrt code ran on the router. These claims have since moved class
(evidence: `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md` + `recon/ramtest2/run3..run7/`, summary in
[../notes/findings.md](../notes/findings.md) "N4-auto runs 1–8").

| Claim | Was | Now | Evidence |
|---|---|---|---|
| Stock U-Boot 2016.01 starts our 64-bit FIT image | INFERRED (disassembly, QEMU) | **PROVEN-LIVE** (runs 1–7) | ROUTER_OUTPUT_LOG §run 1+ |
| One-shot env returns to stock on any reset | PROVEN-OFFLINE (N1b) + N2 | **PROVEN-LIVE** ×8 | ROUTER_OUTPUT_LOG §N2, runs 1–7 |
| Hardware watchdog armed from U-Boot resets the board | INFERRED | **PROVEN-LIVE** (W) | ROUTER_OUTPUT_LOG §W |
| NAND ECC for OpenWrt | ASSUMED (strength 4 from DTS default) | **PROVEN-LIVE: strength 8** (both directions) | run4/, run5/ |
| Switch family D works with patches 950/951 at 2.5G | INFERRED (EX511 v2 at 1G) | **PROVEN-LIVE** with patch 955 (rev 0x0050); CPU link 2.5G HSGMII, DSA ports | run5/ |
| Modem PCI-ID patch 952 + MHI | PROVEN-OFFLINE (build) | **PROVEN-LIVE** (needs GPIO 27 power) | run6/ |
| IPv6 /64 from the carrier on OpenWrt | INFERRED (stock) | **PROVEN-LIVE** on wwan0 (router side; LAN clients still OPEN) | run6/, run7/ |
| 5 GHz caldata + DFS ch 128 | INFERRED | **PROVEN-LIVE** (CAL file name `b00a040`) | run6/, run7/ |
| NOR/NAND tails unused | INFERRED (backup) | **PROVEN-LIVE** (U-Boot capture) | recon/ubcapture/ |
| Switch reset GPIO 39 vs 33 | OPEN | **PROVEN-LIVE: 39** (driver use validated in run 8) | run6/tar/n4/e3b_reset.txt |
| 5G speed on OpenWrt | OPEN | **PARTIAL**: 25.0 Mbit/s single stream | run7/ |
| 2.4 GHz AP | OPEN | OPEN, cause known (interface disabled by default), fix in run 8 | run7/tar/n4/e7_wifi.txt |
| LAN/WAN with cables, buttons | OPEN | OPEN (physical, on hold by the owner) | unfinished_jobs T1/T3/T4 |

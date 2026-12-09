# Documentation map — Suncomm O2 Pro (M01M43) → OpenWrt

This folder is the front door to the project's documentation. Every document has two layers:
**plain English first** (for the owner, the owner), then **full technical detail** (for engineers).

> Last written: 2026-11-30. The working notes in `../notes/` are the primary record and are updated
> more often than this folder. If something here disagrees with `../notes/findings.md` or
> `../notes/software_ramboot_plan.md`, the notes win.

---

## 1. Start here

### If you are the owner (not technical) — read in this order
1. [OVERVIEW.md](OVERVIEW.md) — top part only: what the router is, what we did, where we are, what is next.
2. [SAFETY.md](SAFETY.md) — top part: the rules that keep the router safe, and every "yes" you gave.
3. [GLOSSARY.md](GLOSSARY.md) — look up any word you do not know (UART, U-Boot, slot, one-shot …).
4. [TIMELINE.md](TIMELINE.md) — what happened on which day.
5. [../notes/REPORT.md](../notes/REPORT.md) — the longer plain-English report (written 2026-11-29; the newer
   software RAM-boot work of 2026-11-30 is in OVERVIEW and TIMELINE).

### If you are an engineer — read in this order
1. [OVERVIEW.md](OVERVIEW.md) — technical part: hardware, partition map, boot chain, build, test results, live router state.
2. [SAFETY.md](SAFETY.md) — critical partitions, approved write exceptions, restore ladder, never-do list.
3. [AUDIT.md](AUDIT.md) — evidence audit (written separately; each claim checked against its source).
4. [METHODS.md](METHODS.md) — how each problem was solved, plus the tool inventory (written separately).
5. [../notes/findings.md](../notes/findings.md) — the full research log (about 1,200 lines; newest sections at the bottom, the 2026-11-28 phase 1–2 sections near the middle).
6. [../notes/software_ramboot_plan.md](../notes/software_ramboot_plan.md) — the current work: RAM test without a UART cable (P1–P8, N1–N5).
7. [../notes/PREFLASH_CHECKLIST.md](../notes/PREFLASH_CHECKLIST.md) — the gate: nothing is flashed until sections A–F are green.

---

## 2. What each document is

### This folder (`docs/`)
| Document | What it is | Audience |
|---|---|---|
| [README.md](README.md) | This map | everyone |
| [OVERVIEW.md](OVERVIEW.md) | Project summary + technical reference with evidence classes | The owner (top) / engineers (below) |
| [TIMELINE.md](TIMELINE.md) | Dated log 2026-11-28 → 2026-11-30 | everyone |
| [GLOSSARY.md](GLOSSARY.md) | Simple explanations of every technical word | The owner first |
| [RELEASES.md](RELEASES.md) | Release files, version numbers, drivers, app updates, after-install steps | users, maintainers |
| [SAFETY.md](SAFETY.md) | Safety rules, critical partitions, approvals, restore, never-do list, secrets | everyone |
| [AUDIT.md](AUDIT.md) | Audit of the evidence behind each claim (other author) | engineers, reviewers |
| [METHODS.md](METHODS.md) | How problems were solved + tool inventory (other author) | engineers |
| [REVIEW_NOTES.md](REVIEW_NOTES.md) | Cross-check of all docs before commit (review agent) | engineers, coordinator |
| `status/*.svg` | Status badges and progress map shown on the top-level README (generated) | GitHub view |

### Working notes (`../notes/`)
| Document | What it is |
|---|---|
| [findings.md](../notes/findings.md) | Master research log: every command run, every result, dated sections. Starts with a "LIMITS" section (what could not be checked) and a "METHODS" evidence index. |
| [PREFLASH_CHECKLIST.md](../notes/PREFLASH_CHECKLIST.md) | 92-item gate (sections A–M) that must be green before any flash. Source of the README badges. Section G = "never", section L = abort criteria. |
| [unfinished_jobs.md](../notes/unfinished_jobs.md) | Every job that stopped, failed or was postponed (KIV), with cause and fix idea. |
| [software_checks.md](../notes/software_checks.md) | Software-only checks without a UART cable: S0–S9 (kexec, dt-schema, rootfs smoke test, kernel in QEMU, U-Boot FIT check …). |
| [software_ramboot_plan.md](../notes/software_ramboot_plan.md) | The "RAM test without a cable" plan and its results: method 1 (network, P1–P8) and method 2 (NAND one-shot, N1–N5). **The current front line.** |
| [REPORT.md](../notes/REPORT.md) | Plain-English project report of 2026-11-29 (facts, discoveries, risks, decisions for the owner). |
| [tools_matrix.md](../notes/tools_matrix.md) | Every tool considered or used, grouped by purpose. |
| [enhancements.md](../notes/enhancements.md) | Improvement ideas for the OpenWrt phase (one at a time, after the flash). |
| [AUTOPILOT.md](../notes/AUTOPILOT.md) | Work queue and timestamped log of the autonomous sessions (hard limits at the top). |
| [openwrt-port/README.md](../notes/openwrt-port/README.md) | What each port file is (DTS, board files, patches 950–954) and where it goes in the OpenWrt tree. |
| [openwrt-port/RESTORE_STOCK.md](../notes/openwrt-port/RESTORE_STOCK.md) | The 4-level way back to stock (slot switch, NAND restore, signed image, NOR programmer). |
| [openwrt-port/BOOTCONFIG_SWITCH.md](../notes/openwrt-port/BOOTCONFIG_SWITCH.md) | How to switch the boot slot (primaryboot byte 0x80), revert, and rehearse. |
| [openwrt-port/final-image/README.md](../notes/openwrt-port/final-image/README.md) | The owner's chosen features for the flashed image (SQM, ModemManager, watchcat, adblock …), modem rules, IPv6, LEDs. |
| [openwrt-port/final-image/uart_j45.md](../notes/openwrt-port/final-image/uart_j45.md) | How to find the J45 serial pins safely with a multimeter. |
| [tools/uart_day.md](../notes/tools/uart_day.md) | Step-by-step kit for the day the UART adapter is connected. |
| [tools/hardware_to_buy.md](../notes/tools/hardware_to_buy.md) | Adapter and programmer advice (1.8 V NOR warning). |
| [tools/README.md](../notes/tools/README.md) | Index of the scripts in `notes/tools/`. |
| [dts/](../notes/dts/) | Device tree drafts: `ipq5018-suncomm-o2.dts` (draft 3, main), `.fallback-1g-sgmii.dts`, `.ramtest.dts` (all partitions read-only, heartbeat LED), `.draft2-25.12.dts` (old). |
| `versions.md`, `compatibility.md`, `resources.md`, `cell_lookup.md` | Version list, compatibility notes, resource limits, cell-tower lookup. |
| `agent_report_20261129.md`, `agent2_report_20261129.md` | Raw reports of the helper agents of 2026-11-29 (merged into findings.md). |

### Top level
| File | What it is |
|---|---|
| [../CLAUDE.md](../CLAUDE.md) | Project instructions: goal, access method, **safety rules**, plan. |
| [../README.md](../README.md) | GitHub front page with badges and the checklist (**generated**, see §4). |
| `../suncomm_o2_full_reference.txt` | Original device reference (March 2026 captures). |
| `../suncomm_run.py`, `../suncomm_openwrt_recon.py` | The only tools used to talk to the router (one command at a time; dangerous commands blocked unless approved). |

---

## 3. Where the evidence lives

| Place | What | In git? |
|---|---|---|
| `../notes/` | All text findings, plans, scripts, DTS, patches | **yes** |
| `recon/` (project root) | Raw outputs: recon run, **flash backup `mtd_backup/`**, build images, logs, captures, test results | **no — local only** |
| `recon/suncomm_recon_20261128_221106/` | Phase 1+2 output: `recon.txt`, `device_tree.dtb/.dts`, `kernel_config.gz`, `mtd_backup/` (mtd0–17) | no |
| `recon/openwrt_build_main/images*/` | Built OpenWrt images + `SHA256SUMS` | no |
| `recon/uboot_env/`, `recon/ramtest/` | U-Boot settings blocks, RAM-test UBI image, private test Wi-Fi key | no |
| `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md` | Verbatim router output of the 2026-11-30 live steps (S0, S7, S8, P1, P5, P6, J2, N2, N3, Tailscale fix) | no |
| `photos/` | 20 PCB photos | no |
| `%USERPROFILE%\Documents\suncomm_rescue_kit\` | Second copy of rescue material (images, BOOTCONFIG files, guides, checksums) | no |
| The owner's USB + cloud | Copies of `mtd_backup/` (checklist A3) | no |

Why `recon/` is never in git: it holds the full flash (including the WiFi calibration and the device identity
partition), private Wi-Fi settings, VPN identities and modem captures. `.gitignore` is a **whitelist**: only the
top-level scripts, `CLAUDE.md`, `README.md`, `docs/` and the text in `notes/` are allowed. Notes cite `recon/` paths
so a reader with the local copy can find the raw file.

---

## 4. How README.md and the badges are made

- `README.md` at the top is the **hand-written user guide** (since 2026-12-09). `STATUS.md` (dashboard + checklist) is **generated** by `python notes/tools/make_readme.py` (run from the project root).
- It reads `notes/PREFLASH_CHECKLIST.md`. A row counts as done only if its status has ✅ and no ❌/⏳/🔧/👤.
- It writes the task list into `README.md` and the SVG badges + progress map into `docs/status/`
  (`badge-checklist.svg`, `badge-ramtest.svg`, `badge-patches.svg`, `badge-flashed.svg`, `progress.svg`).
- Workflow: update the checklist → run `make_readme.py` → review → commit → push (the owner pushes to the private GitHub repo).
- The README was regenerated on 2026-11-30 (46 of 92 items; status line: RAM-test image staged in the spare slot,
  N4 pending). Re-run the generator after every checklist change.

- [COMPONENT_MATRIX.md](COMPONENT_MATRIX.md) — every software component (stock QSDK driver vs OpenWrt driver), test status and compatibility % per category (2026-12-03).

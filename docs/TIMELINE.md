# Timeline — 2026-11-28 → 2026-12-12

Plain English: this is the diary of the project, day by day. Each line says what happened and where the
proof is. Times are Malaysia time (+08:00). "~" means the time is approximate (taken from a log entry such
as `~16:4x`). Sources: `git log --date=iso`, [../notes/AUTOPILOT.md](../notes/AUTOPILOT.md) log,
section dates in [../notes/findings.md](../notes/findings.md), results in
[../notes/software_ramboot_plan.md](../notes/software_ramboot_plan.md) and [../notes/software_checks.md](../notes/software_checks.md).

Earlier history (March 2026 captures) is summarised in `../suncomm_o2_full_reference.txt`.

---

## Saturday 2026-11-28 — Recon, backup, clean-up

| Time | Event | Evidence |
|---|---|---|
| 22:11 | **Phase 1 + 2**: `suncomm_openwrt_recon.py --mode 3` (78 s): recon, device tree, kernel config, full flash backup mtd0–17, all md5 = router, 0 bad NAND blocks. Fixes first: paramiko pinned to 3.x, SSH user root | findings "Phase 1 (recon) + Phase 2"; `recon/suncomm_recon_20261128_221106/` |
| same day | Audit pass: spare boot copies empty (APPSBL_1, QSEE_1, DEVCFG_1, CDT_1) → rule "never write NOR"; stock upgrade needs Suncomm RSA signature; U-Boot has no Suncomm check | findings "Audit pass" |
| same day | Deep-dive: one corrupted 2 KB page found in the mtd17 backup (bad read), re-read twice, repaired; both slots re-verified block by block → backup byte-verified | findings "IMPORTANT: backup had one corrupted page" |
| same day | Official signed image `M01M43-3.4.2-…` = active slot; spare slot = older 1.5.2; ART caldata at 0x1000 / 0x4c000 | findings "Deep-dive" |
| same day | Router clean-up (the owner approved): Tailscale removed (backed up), zebra/quagga and ledetools disabled, broken cron line removed, **ZeroTier removed** (identity backed up), LTE watchdog removed | findings "Router clean-up" |
| same day | Upstream comparison: GL-B3000 (same U-Boot config, same radios), XUNISON D50 (modem on PCIe); our switch is Realtek, not QCA | findings "Upstream OpenWrt comparison" |
| same day | Second audit: firewall, DMZ, ledetools (AES command service), why stock Tailscale was unstable | findings "Second audit" |

## Sunday 2026-11-29 — Research, autopilot, five OpenWrt builds

Morning (times from the autopilot log):
| Time | Event | Evidence |
|---|---|---|
| morning | Tools pass in Docker: Binwalk, Unblob, unsquashfs, dtc, Nmap (first run tripped the router's SYN-flood limit — stopped), conntrack. U-Boot's own DT found (UART GPIO 20/21). Yuncore AX830 = near twin | findings "Tools pass" |
| morning | Pro tools: ssh-audit, Syft, Grype (141 CVEs in stock curl/OpenSSL/BusyBox) | findings "Pro tools pass" |
| morning | RAM-only toolbox on the router (the owner: "update tools first, kernel last"); research batches A–G; 5G DIAG capture with QCSuper (approved) | findings "RAM-only toolbox", "5G signalling capture", "Research G" |
| morning | Boot-slot switch designed from public QSDK source (BOOTCONFIG primaryboot @0x80) | findings "Boot-slot switch design" |
| 10:4x | **Autopilot started** (the owner away, with hard limits: no flashing, no config changes) | AUTOPILOT.md |
| 10:52 | Build attempt on OpenWrt 25.12 → moved to **main** (25.12 lacks rtl8365mb HSGMII) | findings "OpenWrt branch switch" |
| 11:xx | DTS draft 2/3; port files; board-2.bin build first refused by Claude Code permission check → the owner approved → built | AUTOPILOT.md; findings "Autopilot: DTS draft 2" |
| ~midday | **Switch is RTL8367S-VB family D (0x6642)** — unsupported by mainline; patches from kuncy7 fork apply cleanly (→ 950/951) | findings "Switch chip is RTL8367S-VB" |
| 13:02 | Full TCP scan done: only 22, 53, 80 open | findings "Full TCP port scan" |
| 13:03 | CPU while forwarding: peak 15 % at ~165 Mbit/s (stock with NSS) | findings "Router CPU while forwarding" |
| 14:21 | **Build 1 OK** (main, kernel 6.18.64): initramfs .itb, factory.ubi, sysupgrade | findings "First OpenWrt image" |
| 14:26 | 1G fallback image built | findings "1G fallback image" |
| ~14:50 | Project report `notes/REPORT.md` written | AUTOPILOT.md |
| 15:1x | OpenWrt BOOTCONFIG helper = our prepared file; own read-only TFTP server works (router fetched .itb, sha256 OK) | findings "slot-switch helper", "TFTP path" |
| 15:3x | Modem profile problem found → patch 952 | findings "Modem driver profile" |
| 15:5x | The owner: keep TTL 64 → nft rule for OpenWrt; DMZ dropped | findings "TTL setting" |
| ~16:00–16:20 | IPv6 relay test on stock ("test only") — fails on old odhcpd; fully undone. **Incident:** `odhcpd -h` started a 2nd odhcpd (killed) | findings "IPv6 relay test" |
| 16:32 | **Build 2 OK** (+952, Tailscale, MBIM, TTL) | findings "Build 2 done" |
| ~16:51–17:05 | With the owner: LIGHT button = GPIO 23; socket test (LAN1 = port 1, LAN2 = port 0); WAN = ASUS router | findings "LIGHT button test", "Socket mapping test" |
| ~17:2x–17:4x | WAN socket = switch port 7 on SerDes 1 (HSGMII 2.5G); LED mapping confirmed | findings "WAN socket = … port 7", "LED mapping confirmed" |
| ~18:3x | 20 PCB photos reviewed: RTL8367SC, GD5F1GQ5REYIG, J45 likely UART | findings "PCB photos" |
| ~19:00 | Patch 953 (WAN SerDes 1); build 3 started | findings "R9: WAN driver patch 953" |
| 19:03 | 24 h signal logger started | AUTOPILOT.md |
| ~19:2x–19:4x | Patch 954 (port 7 rate limits); WAN PHY on mdio@90000 | findings "R9 follow-up" |
| ~19:50 | Helper agent: buttons (38 Reset, 29 MESH), final features list, IPv6 methods, signal lights, `uart_j45.md` | findings "Helper agent" |
| ~20:0x–20:1x | `AT+QGDNRCNT` read-only rule; 5G LED rule (RSRP ≥ −105 & SINR ≥ 10 → blue) | AUTOPILOT.md |
| ~20:14 | Stock `sysupgrade -T` test (approved): signature OK, platform check fails; **hazard found — never again** | findings "Stock sysupgrade -T" |
| ~20:17–20:2x | TTL packet capture (64 confirmed); 2.4 GHz neighbour scan (→ channel 1) | findings "TTL check", "2.4 GHz neighbour scan" |
| ~20:20 | Build 4 OK (+954, mdio-tools, ModemManager) | findings "Build 4 done" |
| ~20:3x | NOR is 1.8 V → programmer/adapter advice | findings "Voltage facts" |
| ~20:35–20:41 | Stock changes (approved): wan26 disable tried → IPv6 lost → **undone**; 2.4 GHz → ch 1 kept | findings "Stock changes approved by the owner" |
| ~20:4x | C7 (no automatic slot fallback) and C6 answered from the U-Boot binary | findings "U-Boot has no automatic slot fallback" |
| ~21:1x | WAN PHY = RTL8221B-VB-CG (sysfs ID) | findings "WAN PHY identified" |
| ~21:2x | Offline pre-checks: partitions 18/18, caldata, sysupgrade structure, MACs; **build 5 = rootfs_1 + APPSBLENV read-only**; build 5 OK after Docker memory fixes | findings "Offline pre-checks"; AUTOPILOT.md |
| ~21:4x–21:5x | IPv6 method-1 in-memory test (approved): carrier routes whole /64; undone | findings "IPv6 method-1 test" |
| ~22:0x–22:2x | Git repo set up (whitelist `.gitignore`), private GitHub repo, badges; UART assistant tested on QEMU U-Boot | AUTOPILOT.md; findings "UART tooling tested" |
| 22:28–22:41 | Helper agent 2: stock speed/thermal reference, PCIe Gen2 ×1, modem reads | findings "Helper agent 2" |
| 20:04 / 20:17 / 20:56 / 22:42 / 22:43 | Commits `8d03177` (first: notes, DTS, patches, tools), `082d812`, `7b317f0`, `db1d907`, `26f4942` | `git log` |

## Monday 2026-11-30 — Remote access, software checks, RAM test without a cable

| Time | Event | Evidence |
|---|---|---|
| 05:32 | Signal logger gap overnight (PC slept); keep-awake bug found and fixed | AUTOPILOT.md |
| ~05:5x | Final-image test build started; first-boot settings template (no secrets) + private generator | findings "First-boot settings"; commit `2f92462` 05:37 |
| ~06:0x | Signal logger stopped by the owner; summary recorded | findings "Signal log summary" |
| ~06:1x–06:5x | **Tailscale tunnel** on the router (RAM only, approved); `SUNCOMM_VIA=ts/auto` | findings "Tailscale tunnel"; commit `8c92676` 06:48 |
| 06:5x | **Final test build OK** (itb 29.4 MB, sysupgrade 29.2 MB; fits ~58 MB slot) | AUTOPILOT.md |
| ~06:56–07:0x | Tailscale RAM fixes (CLI deleted, GOMEMLIMIT/GOGC); **Tailscale 1.104.7 autostart** installed (approved) | findings "Tailscale RAM stability"; commits `c3f2a1c` 06:52, `de8c578` 06:58 |
| 09:21 | **QEMU software test 19/19 PASS** | commit `7185920` |
| 10:05 | Software checks S0 (kexec impossible), S1 (dt-schema OK), S2 (rootfs boots in arm64 emulation; watchcat fix) | commit `5d42265`; software_checks.md |
| 10:52 | S3: our kernel boots to `/init` in QEMU | commit `8776528` |
| 11:18 | S4: stock-like U-Boot loads and starts our `.itb`, 11/11 | commit `5a20ea3` |
| 12:10 | S7 closed (QMI port owned by quectel-CM), S6 not on stock, S5 skipped | commit `0f6c3c7` |
| after 12:10 | The owner: "use software methods too … you may read and write but remove again after that, test part by part" → network RAM-boot plan; P1 facts, **P2** env blocks, **P3** rehearsal 9/9 | software_ramboot_plan.md; commit `9489553` 13:30 |
| 13:33–13:42 | **P5** (the owner: "yes"): marker block in APPSBLENV → reboot → marker in `/proc/cmdline` → zeros back | commit `dbd36cf` 13:42; `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §P5 |
| 13:53 | **P4**: RAM-test image built (18/18 read-only, heartbeat, test Wi-Fi) | commit `5708258` 13:58 |
| ~14:00 | The owner leaves home → work only via Tailscale | software_ramboot_plan.md |
| 14:03–14:11 | **P6** (the owner: "do remotely"): RAM-boot block, reboot 14:06:45, no PC → stock back by itself → zeros back; memwatch restarted | commit `4c26ad8` 14:11; `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §P6 |
| ~14:15–14:30 | NOR integrity 16/16 = backup; J2 image transfer test; **P7 blocker: PC has no Ethernet port** | commit `84cba8b` 14:21; `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §"Flash integrity after P6", §J2 |
| ~14:30–14:46 | **Method 2 (NAND one-shot)** designed; N1 UBI image verified; **N1b** one-shot rehearsal 6/6 (PC) | commit `e897aca` 14:46 |
| 14:49–~14:56 | **N2** (the owner: "Yes, N2 and N3 now"): one-shot test env → reboot 14:51:02 → stock back 14:55, `rb_armed=done` (U-Boot saved env itself) → zeros back, 16/16 = backup. **memwatch not restarted after this reboot.** | `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §N2 |
| ~14:56–14:58 | **N3**: `ubiformat /dev/mtd16` with the RAM-test UBI; read-back sha256 = `769b2f25…` (time: see note below) | commit `f122499` 14:58:07 (contains the N2 and N3 results); `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §N3 |
| 15:58 | Full audit + professional docs (multi-agent) | commit `401c897` |
| ~16:25–16:44 | Closing checks; **N5 dry run** 8/8 guards (nothing written) | commit `f6aa07a`; ROUTER_OUTPUT_LOG "N5 dry run" |
| 17:22–17:30 | **W**: hardware watchdog armed from U-Boot resets the board (~28 s) | commit `d731cdd` 17:53 |
| 18:55–19:53 | **N4-auto runs 1–2**: OpenWrt starts from the spare slot, returns to stock by itself; no results saved (NAND ECC mismatch) | ROUTER_OUTPUT_LOG; software_ramboot_plan.md |
| 20:05–20:30 | **Run 3**: NOR summary shows NAND ECC errors + no switch ports | commit `d937629` 20:45 |
| 20:40–21:00 | **Run 4**: NAND ECC strength 8 → 0 errors; switch revision 0x0050 found | recon/ramtest2/run4/ |
| 21:45–22:52 | **Run 5**: patch 955 → RTL8367S-VB, 2.5G CPU link, lan1/lan2/wan; NAND written by OpenWrt readable by stock; modem off (GPIO 27), 5 GHz caldata name | recon/ramtest2/run5/ |
| 22:53–23:05 | **U-Boot capture**: NOR + NAND tails erased, `bootdelay=1` live | recon/ubcapture/ |
| 23:05–23:50 | **Run 6**: modem on, 5G data IPv4 + IPv6 /64, TTL rule, DFS ch 128, 64 °C, GPIO 39 = switch reset | commit `0dea33f` 23:59 |

Note on the N2/N3 times: `software_ramboot_plan.md` gives N2 = 14:49–15:00 and N3 = 15:01–15:07 (`findings.md` repeats the N3 time).
That cannot be right: commit `f122499` (14:58:07) already contains the N3 result, and in the raw log the N3
`ubiattach`/detach dmesg lines are at uptime 386–391 s after the N2 boot (~14:51:2x) → about **14:57:40–14:57:50**.
On the router's own clock (`14:55:24 up 4 min` → boot no later than 14:51:24) that is no later than ~14:57:50,
and it also fits the PC commit time. So N3 ran at about 14:56–14:58 (INFERRED from uptime + commit time). The
times above use the corrected values.

## Tuesday 2026-12-01 — Speed, fixes, run 8

| Time (+08) | What happened | Evidence |
|---|---|---|
| 00:00–00:50 | **Run 7**: clock set, HTTPS **25.0 Mbit/s** single stream (loop 25.9); plain HTTP refused; 2.4 GHz AP off by default (cause found) | recon/ramtest2/run7/ |
| ~04:20–04:50 | Fixes: 2.4 GHz interface enabled, 4-stream speed test, HTTP probe, txpower/MAC check; DTS switch `reset-gpios` GPIO 39; run 8 image built (itb sha256 `70083be4…`) | software_ramboot_plan.md "Run 8 prepared" |
| 04:52–04:53 | **Run 8** started: spare slot written (read-back sha256 = itb), one-shot env armed, reboot | ROUTER_OUTPUT_LOG |
| ~04:55 | Run 8 result: switch OK with reset-gpios 39, **2.4 GHz AP started**; unexpected reset during settle (~1 min) → back on stock by itself; zeros restored 05:1x | recon/ramtest2/run8/ |
| ~05:20 | Flight recorder added; run 8b image building | software_ramboot_plan.md |
| 05:23–05:26 | **Run 8b**: same silent reset ~140 s; flight log calm | recon/ramtest2/run8b/ |
| 06:22–06:43 | **Run 8c**: 2.4 GHz off at boot → no reset in 20 min; own script bug (bare `wait`) | recon/ramtest2/run8c/ |
| 07:16–07:31 | **Run 8d**: full run, **4 streams 84.3 Mbit/s**, 2.4 GHz AP (late) 180 s OK | recon/ramtest2/run8d/ |
| 08:42–08:50 | Run 8d read via Tailscale; zeros restored | ROUTER_OUTPUT_LOG |
| ~09:05 | T10 closed: stock uses the same tx power (27/24 dBm) | commit `1af9483` |
| 09:18–09:34 | **Run 8e**: 2.4 GHz AP from 126 s → 13 min stable; plain HTTP works (one test host refuses) | recon/ramtest2/run8e/ |
| 09:41 | `wifi24-late` fix written; run 8f image building | software_ramboot_plan.md |
| 10:01–10:17 | **Run 8f**: `wifi24-late` in a real boot → 2.4 GHz up at 137 s, 12.7 min stable; T9b fix validated | recon/ramtest2/run8f/ |
| 10:24–10:32 | **N5**: spare slot = stock 1.5.2 again (5/5 volumes = backup; old ubiformat has no -Q → script fixed); mtd0–15 = backup | ROUTER_OUTPUT_LOG §N5 |
| 10:50–11:12 | C10 rehearsal prepared + verified (return script 13/13 incl. 1.5.2 BusyBox, U-Boot dead-man 8/8, live check PASS) | C10_REHEARSAL_PLAN.md |
| 11:13–11:35 | **C10 PASS** (the owner: "Run now, nobody home"): 3.4.2 → 1.5.2 (slot A) → 3.4.2 by itself; mtd0–15 = backup; N5 again | ROUTER_OUTPUT_LOG §C10 |
| next | ModemManager 5G-only read check; cable + button tests (the owner, on hold) | unfinished_jobs.md T8, T1, T3, T4 |

## 2026-12-02 → 2026-12-10 — speed work, NSS builds, public build
Day-by-day detail for these days is in `notes/AUTOPILOT.md` (Log), `notes/unfinished_jobs.md` and `git log`.

## Thursday 2026-12-11 → Friday 2026-12-12 — free AT port + Modem menu, final image
| Time | What happened | Evidence |
|---|---|---|
| 12-11 23:13–23:25 | **Round p8a**: P7 proven — modem USB ports ttyUSB0–3 next to PCIe, AT on ttyUSB2, one ModemManager modem, data OK; LuCI back-end lock bug found (BusyBox `flock` has no `-w`) | `recon/p8a/`, `notes/openwrt-port/P7_USB_AT_PORT_PLAN.md` |
| 12-11 23:27–23:38 | **Round p8b**: fixed back end run from RAM on the real modem — PASS | `recon/p8b/` |
| 12-12 ~00:30 | Modem menu built (5G info, Band lock, Cell lock, SMS, TTL, AT console); PC tests with a simulated modem | commit `545f98b` |
| 12-12 02:01–02:12 | **Round p8d**: final image, all reads + TTL save proven live; real modem replies checked against the pages | `recon/p8d/`, commit `1cc336c` |
| 12-12 04:02–04:14 | **Round p8e**: rebuild with display fixes = **final image** (sha256 `222cfe65…`) — PASS | `recon/p8e/`, commit `08e3f85` |
| 12-12 | Toolkit: `o2 at` / `o2 modem` use ttyUSB2 on the final image (shared lock with the Modem pages); `o2 webui` shows the Modem menu back end | `toolkit/` |
| next | With the owner at home: apply band lock + restore, cell lock + 3-min auto-unlock, SMS send/delete | `notes/unfinished_jobs.md` |

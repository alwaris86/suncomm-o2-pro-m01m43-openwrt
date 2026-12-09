# Safety — rules, critical parts, approvals, restore, secrets

Sources: [../CLAUDE.md](../CLAUDE.md) (safety rules), [../notes/PREFLASH_CHECKLIST.md](../notes/PREFLASH_CHECKLIST.md)
(sections G "Never" and L "Abort"), [../notes/AUTOPILOT.md](../notes/AUTOPILOT.md) (hard limits),
[../notes/findings.md](../notes/findings.md), [../notes/software_ramboot_plan.md](../notes/software_ramboot_plan.md),
[../notes/openwrt-port/RESTORE_STOCK.md](../notes/openwrt-port/RESTORE_STOCK.md).

---

# Part 1 — Plain English (for the owner)

- **We never change the router without your "yes" for that exact step**, and we explain the risk first.
- **Some parts of the memory can never be replaced**: the Wi-Fi calibration (ART) and the identity
  (ledeinfo), and the start-up programs on the small NOR chip (there is no spare copy). We never write them.
- **The only writes so far** were: (1) the small U-Boot settings area, three times, each time put back to
  the original "all zeros" and checked against the backup; and (2) the spare half of the NAND, which held an
  old 2023 Suncomm version that is safely in the backup.
- **The normal Suncomm system's program files were never rewritten.** It is what runs now. Only a few settings you approved were changed in it (Tailscale autostart, Wi-Fi channel 1, some Suncomm services switched off).
- **Secrets** (Wi-Fi password, VPN identities, SIM/modem numbers, login data) stay only on your PC, in
  folders that never go to GitHub.
- **Nothing is flashed for real** until every item in the pre-flash checklist is green (your rule).

---

# Part 2 — Technical detail

## 2.1 Standing rules

From [../CLAUDE.md](../CLAUDE.md) "SAFETY RULES":
1. Phases 1–5 are read-only. Never run `mtd write`, `mtd erase`, `flash_erase`, `nandwrite`, `ubiformat`,
   `ubiupdatevol`, `ubirmvol`, `dd of=/dev/mtd*`, `sysupgrade`, `fw_setenv`, `firstboot`, `jffs2reset`,
   `uci commit` on system/network, or `reboot` — unless the owner approves that exact command in that session.
2. Before any command that changes the router: explain what it does and the risk, then wait for a yes.
3. Never delete or overwrite anything in `Downloads/suncomm_recon_*` or `mtd_backup/`.
4. `0:ART` (mtd13) and `ledeinfo` (mtd14) cannot be recreated — critical.
5. The NOR boot chain (mtd0–14) has no spare copy (APPSBL_1, QSEE_1, DEVCFG_1, CDT_1 are empty). Never write
   any NOR partition. **Only exception (owner-approved per exact command, 2026-11-30): mtd10 `0:APPSBLENV`**
   (settings, not code), guarded, zeros restored, mtd0–15 md5 compared with the backup. Flash writes otherwise
   go only to the inactive NAND slot (physical 0x80000 = stock mtd16 "rootfs_1").
6. Never expose the ZeroTier secret, Wi-Fi password, IMEI or ICCID outside the project folder.

Additional rules (the owner and lessons learned):
- **No flash until everything is disclosed** — the checklist sections A–F must be green before a real install.
- `suncomm_run.py` blocks dangerous words unless `--allow-write` is given (only after approval).
- Autopilot hard limits ([../notes/AUTOPILOT.md](../notes/AUTOPILOT.md)): no flashing, no router config changes,
  no commands that disconnect modem or Wi-Fi, router RAM > 120 MB available, max one heavy Docker job, record every result.
- Router allows 25 new TCP connections/s (`syn_flood`): no SSH-heavy work during scans.
- Every router write uses guards: name check, size check, file md5 check, then read-back md5.

## 2.2 Critical partitions

| mtd | Name | Why critical | Protection |
|---|---|---|---|
| 0–9, 11 | SBL1, MIBIB, BOOTCONFIG(1), QSEE, DEVCFG, CDT, APPSBL | Boot chain; spare copies empty (mtd5/7/9 all 0x00, mtd12 all 0xFF) → a bad write = dead router, needs a 1.8 V SPI programmer | never written; OpenWrt DTS marks BOOTCONFIG, APPSBLENV, rootfs_1 read-only; RAM-test DTS marks **all 18** read-only |
| 13 | 0:ART | Wi-Fi calibration of this unit | never written; backup `mtd13_0_ART.bin` kept separately (A5) |
| 14 | ledeinfo | MAC/identity/keys | never written; backup kept separately; contents not copied into notes |
| 10 | 0:APPSBLENV | Settings only (not code); empty = defaults | **approved exception** (below) |
| 16 | spare NAND slot | Not running; full backup exists | **approved exception** (below) |
| 17 | active NAND slot (stock 3.4.2) | Running system | kernel and system volumes never written; only the settings volume `rootfs_data` (`/overlay`) changes through the approved config changes in §2.3 |

Full 4 MB NOR image for a programmer: `recon/flash_images/nor_full_4MB.bin` (sha256 `f6490584…`).

## 2.3 Approvals the owner gave (chronological)

| When | What the owner approved | Result / undo | Evidence |
|---|---|---|---|
| 2026-11-28 | Router clean-up: remove Tailscale + ZeroTier (identities backed up), disable quagga and ledetools, remove broken cron line and LTE watchdog | done, reversible | findings "Router clean-up" |
| 2026-11-29 | Remove port 8080 firmware server, switch off breakpad | done, undo commands recorded | findings "Router clean-up" items 7–8 |
| 2026-11-29 | RAM-only toolbox ("update tools first, kernel last"); QCSuper DIAG capture; Docker housekeeping | done, RAM only | findings "RAM-only toolbox", "DIAG capture", "Docker housekeeping" |
| 2026-11-29 | Autopilot with hard limits ("test everything … if blocked → KIV") | queue Q1–Q9 | AUTOPILOT.md |
| 2026-11-29 | "run make_board2" (board-2.bin build, first refused by the permission system) | built | AUTOPILOT.md |
| 2026-11-29 ~16:00 | IPv6 relay test on stock, "test only" | undone (dhcp md5 = original) | findings "IPv6 relay test" |
| 2026-11-29 ~20:14 | Stock `sysupgrade -T` of the official image | nothing written; hazard found | findings "Stock sysupgrade -T" |
| 2026-11-29 ~20:17–20:2x | TTL packet capture; 2.4 GHz neighbour scan | read-only | findings "TTL check", "2.4 GHz scan" |
| 2026-11-29 ~20:35–20:41 | Exact stock changes: wan26 disable (→ **undone**, network md5 = original); 2.4 GHz channel 1 (kept) | | findings "Stock changes approved by the owner" |
| 2026-11-29 ~21:4x | IPv6 method-1 in-memory test | undone | findings "IPv6 method-1 test" |
| 2026-11-30 ~06:1x | Tailscale tunnel in router RAM | running | findings "Tailscale tunnel" |
| 2026-11-30 ~07:0x | Exact change: Tailscale 1.104.7 autostart (init script + `/overlay` state); RAM limits | running; undo: `/etc/init.d/tailscale disable; rm /etc/init.d/tailscale /overlay/tailscaled.state` | findings "Tailscale 1.104.7 autostart", "RAM stability" |
| 2026-11-30 (midday) | "Use software methods … you may read and write but remove again after that, test part by part" | P/N plan | software_ramboot_plan.md (top) |
| 2026-11-30 13:33 | **P5**: "yes" — marker block to mtd10, reboot | restored to zeros | software_ramboot_plan P5; raw: `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §P5 |
| 2026-11-30 14:03 | **P6**: "do remotely" — RAM-boot block to mtd10, reboot | restored to zeros | software_ramboot_plan P6; raw: `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §P6 |
| 2026-11-30 14:49 | **N2 + N3**: "Yes, N2 and N3 now" — one-shot test block (mtd10) and spare-slot write (mtd16) | N2 restored to zeros; N3 replaced by N5 on 2026-12-01 10:29 (slot A = 1.5.2 again) |
| 2026-12-01 11:13 | **C10 slot-switch rehearsal** — "Run now, nobody home": BOOTCONFIG + BOOTCONFIG1 (NOR) primaryboot 0, 1.5.2 wrote them back itself; dead-man env in mtd10 | both copies original, APPSBLENV zeros, mtd0–15 = backup, N5 again | C10_REHEARSAL_PLAN.md; ROUTER_OUTPUT_LOG §C10 | software_ramboot_plan N2/N3; raw: `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §N2, §N3 |

Not approved / refused by safety systems (not retried): ledetools binary text extraction and an early U-Boot
disassembly (2026-11-28); 5 GHz neighbour scan (2026-11-29). See findings "LIMITS".

## 2.4 The approved write exceptions

Evidence class of every row below: **PROVEN-LIVE** (read-back md5 on the router; raw output in `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md`), except the planned N4 row (OPEN).

### NOR mtd10 `0:APPSBLENV` (exception to rule 5)
Reason: it is the U-Boot **settings** area, not code. A bad block there only means "bad CRC → defaults → stock boots".

| Step | Block written | Read-back | Restored | Check after |
|---|---|---|---|---|
| P5 | marker env (md5 `9379211b…`) | OK | zeros, md5 **`fcd6bcb5…`** = backup | `fw_printenv` back to "Bad CRC" |
| P6 | RAM-boot env (md5 `bad22a38…`) | OK | zeros, `fcd6bcb5…` | full md5 compare: **mtd0–15 (15 NOR parts + NAND TRAINING) = backup (16/16)** |
| N2 | one-shot test env (md5 `3f01667f…`); U-Boot then ran `saveenv` itself | OK; `rb_armed=done` | zeros, `fcd6bcb5…` | **16/16 = backup** (proves U-Boot's saveenv wrote only APPSBLENV) |
| N4 (planned) | one-shot NAND RAM-test env (md5 `52228b01…`) | — | zeros | 16/16 again |

Guarded write used (stock `mtd` cannot parse the colon in `0:APPSBLENV`, so the name is checked first):
`[name = 0:APPSBLENV] && [size = 65536] && [md5 file ok] && mtd write <file> /dev/mtd10`, then `md5sum /dev/mtd10ro`.
Note: stock Linux reads `serverip` with `fw_printenv`; our blocks never store `ipaddr`/`serverip` (set only inside U-Boot).

### NAND mtd16 spare slot (N3)
- Guards: mtd16 = `rootfs_1` @524288, ubi0 attached to mtd17 (active, untouched), no ubi1, file md5 `a653a36d…`.
- `ubiformat /dev/mtd16 -y -f /tmp/ramtest.ubi` (496 PEBs) → `ubiattach -m 16 -d 1` → volume read-back sha256
  = **`769b2f25…`** (= RAM-test `.itb`) → `ubidetach`.
- Raw router output of the guards, `ubiformat`, `ubiattach`, the volume sha256 and the detach: `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §N3 (local only).
- Old content (stock 1.5.2) is in `mtd_backup/mtd16_rootfs_1.bin`; restore = **N5**: from stock Linux only, guards (mtd16 name rootfs_1 AND offset 524288 AND ubi0 on mtd17) → `ubiformat /dev/mtd16 -y -f mtd16_rootfs_1.bin`; verify by `ubiattach` + per-volume sha = backup volumes (not `mtd write`; see software_ramboot_plan.md N5).

## 2.5 How to get back (summary)

| Situation | Way back | Needs | Doc |
|---|---|---|---|
| N4 test hangs or misbehaves | Power off/on → `rb_armed=done` → plain `bootipq` → stock | nothing | software_ramboot_plan "One-shot logic" |
| Network env left in place, no PC | U-Boot ping/TFTP fails → `bootipq` → stock (proven P6) | nothing | software_ramboot_plan P6 |
| Settings block corrupt | bad CRC → defaults → stock; write zeros again | SSH | ramboot plan "failure modes" |
| OpenWrt in a slot does not boot (later) | switch primaryboot back (Level 1) | **UART** | [RESTORE_STOCK.md](../notes/openwrt-port/RESTORE_STOCK.md), [BOOTCONFIG_SWITCH.md](../notes/openwrt-port/BOOTCONFIG_SWITCH.md) |
| Both NAND slots bad | RAM-boot initramfs, `ubiformat -f` from `mtd_backup` (Level 2) | UART + TFTP | RESTORE_STOCK.md |
| Stock damaged but runs | Signed image — but stock refuses the **same** 3.4.2 (Level 3 limited) | — | findings "Stock sysupgrade -T" |
| NOR boot chain damaged | SPI programmer with **1.8 V** adapter + `nor_full_4MB.bin` (Level 4) | programmer | RESTORE_STOCK.md, [hardware_to_buy.md](../notes/tools/hardware_to_buy.md) |

Classes: rows 1–2 PROVEN-LIVE (N2 one-shot, P6 fall-through); row 3 INFERRED (U-Boot CRC behaviour seen in P5/P6, a corrupt block never tested); rows 4–5 INFERRED (need UART, never rehearsed); row 6 PROVEN-LIVE (`sysupgrade -T`); row 7 ASSUMED (programmer never used).
There is **no automatic slot fallback** in U-Boot (C7). Abort criteria: checklist section L.
Rescue kit copy: `%USERPROFILE%\Documents\suncomm_rescue_kit\` (incl. `ramboot_no_uart/`).

## 2.6 Never do

| Never | Why | Evidence |
|---|---|---|
| Write NOR boot chain, ART or ledeinfo | no spare copy / cannot be recreated | CLAUDE.md, checklist G |
| `sysupgrade -T` on stock | can **reboot** even in test mode (`dumpimage -c` failure path) | findings "Stock sysupgrade -T" |
| Run `odhcpd`, `odhcp6c` or `dnsmasq` with `-h`/`--version` on the router | starts a second daemon (happened twice) | AUTOPILOT.md 2026-11-29 ~16:1x |
| Disable `wan26` on stock | it carries the router's IPv6 routes | findings "Stock changes approved by the owner" |
| Type `bootrecovery` in U-Boot | rewrites U-Boot + UBI from a TFTP file | RESTORE_STOCK.md |
| Type `saveenv` on the UART day (RAM-only tests) | writes NOR settings | uart_day.md |
| Map the LIGHT button to `KEY_RFKILL` | OpenWrt would switch Wi-Fi off; use `BTN_0` + own script | AUTOPILOT.md 2026-11-29 ~16:55 |
| Press-test the MESH button on stock | may start mesh/WPS pairing | findings "Front panel" |
| `AT+QGDNRCNT=1` or `=0` | writes modem NVM / resets counter | findings "AT+QGDNRCNT" |
| `AT+CFUN`, band/cell lock, `wifi down`, reboot while remote without approval | drops 5G and Tailscale access | AUTOPILOT.md hard limits |
| Second QMI client on `/dev/mhi_QMI0` on stock | may drop the 5G connection | software_checks S7 |
| ModemManager without `allowedmode 5g` | would undo the 5G-only lock | checklist M1 |
| Stock web upgrade with an OpenWrt image | RSA check rejects it | checklist G |
| Flash on unstable power, power off during a write; modem firmware update in the same session | | checklist G |
| 5 V UART adapter; plain 3.3 V CH341A on the 1.8 V NOR | can damage the chips | hardware_to_buy.md |
| Fast Nmap (`-T4`) against the router | trips SYN-flood limit, SSH locked out | findings "Tools pass" |
| Edit a build script while it runs | bash reads it as it goes | findings "Build 2 done" |
| Prune Docker volumes/cache without listing them for the owner | other projects share Docker | enhancements.md P13 |
| Delete or overwrite `mtd_backup/` or `Downloads/suncomm_recon_*` | only copy of the flash | CLAUDE.md rule 3 |

## 2.7 Secrets handling

What is private, and where it lives (paths only — contents are never copied into notes or docs):

| Secret | Location (local only) |
|---|---|
| Router SSH password | `suncomm_settings.json` (made by `setup_settings.bat`; never printed) |
| Stock Wi-Fi settings and keys | `recon/suncomm_recon_20261128_221106/live_config/` (wireless), `recon/stock_changes_20261129/` |
| RAM-test Wi-Fi "Suncomm-TEST" key | `recon/ramtest/wifi_key.txt` |
| Filled first-boot settings | `recon/firstboot/files/` (the git template has no secrets) |
| ZeroTier / Tailscale identities | `live_config/zerotier_backup/`, `live_config/tailscale_backup/`; router `/overlay/tailscaled.state`; `recon/tunnel_20261130/` |
| IMEI, ICCID, modem captures (temporary identities) | recon captures (`recon/router_tools/diag_capture_*`), never posted (checklist I4) |
| LAN clients' connections | `recon/extra/conntrack_sample*.txt` |
| Identity partition | `mtd_backup/mtd14_ledeinfo.bin` |
| Account names / email addresses | not written into docs |

Rules:
- `.gitignore` is a **whitelist**: only top-level scripts, `CLAUDE.md`, `README.md`, `docs/` and the text in `notes/` go to git.
  `recon/`, `photos/`, backups, binaries, `suncomm_settings.json` and `pylib` are excluded.
- The GitHub repository is **private**.
- Generators that need a secret (e.g. `notes/tools/make_firstboot.py`) read it from the local file and never print it.

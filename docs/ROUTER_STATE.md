# Router state register (Suncomm O2 Pro (M01M43), live unit)

Last updated: 2026-12-01 10:32 (after N5; values from ROUTER_OUTPUT_LOG.md).

## In plain English

This page lists **every way the real router is different from how it left the factory**
(or from how it was before this project started), so nothing is forgotten before OpenWrt
is installed, and so each change can be undone.

- **Kept on purpose (small settings):** Tailscale remote access starts by itself at boot;
  the 2.4 GHz Wi-Fi is fixed on channel 1; several vendor services that were not needed
  (or were a security risk) are switched off; the old "firmware server" on port 8080 and
  the old LTE watchdog script are gone; ZeroTier is switched off.
- **The spare firmware slot is back to factory:** the OpenWrt test runs (2026-11-30 → 2026-12-01) used it;
  step **N5** (2026-12-01 10:29) put the old stock firmware 1.5.2 back, checked volume by volume
  against the backup (5/5 identical). It is a stock fallback again.
- **Unchanged:** the boot chain (NOR flash, including the U-Boot settings area, which is
  all zeros exactly as from the factory, except while an approved one-shot test run is armed;
  it is put back to zeros after every run), the Wi-Fi calibration (ART), the identity
  partition (ledeinfo), the active firmware slot (stock 3.4.2) and the slot selector
  (BOOTCONFIG, primaryboot = 1). Last proven by md5: 2026-11-30 16:25, 16/16 = backup.
- **Gone at the next restart anyway (RAM only):** the memory logger, any RAM toolbox.

Every row below was approved by the owner (exact command) unless it says "pre-project".

## Technical table — current deviations

`R` = `recon/suncomm_recon_20261128_221106`. Times are local, approximate where marked ~.

| # | Area | Current state (deviation) | Date | Approved | How to undo | Evidence |
|---|---|---|---|---|---|---|
| 1 | Tailscale autostart (flash, /overlay) | `/etc/init.d/tailscale` (md5 1485820d…, from `notes/tools/tailscale_init_stock.sh`) enabled S99/K10; login state `/overlay/tailscaled.state` (2758 B, mode 600; secret, PC copy in `recon/tailscale_state_20261130/`). At boot downloads 1.104.7 to RAM, checks sha256 1c753fef…, runs userspace-networking as `suncomm-o2` <tailscale-ip>, advertises 192.168.100.0/24 | 2026-11-30 ~07:0x (script fix ~06:56) | The owner ("approved the exact change"; "Yes, update + restart once") | `/etc/init.d/tailscale disable; rm /etc/init.d/tailscale /overlay/tailscaled.state /overlay/tailscale.init.bak` | `notes/findings.md` "Tailscale 1.104.7 autostart"; `recon/tunnel_20261130/autostart_install.txt`; `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md` "Tailscale RAM fix" |
| 1a | Tailscale backup script (/overlay) | `/overlay/tailscale.init.bak` = previous init script version | 2026-11-30 ~06:56 | The owner (same change) | `rm /overlay/tailscale.init.bak` | `notes/findings.md` "Tailscale RAM stability" |
| 1b | Tailscale RAM budget | tailscaled runs with `GOMEMLIMIT=40MiB GOGC=50`; CLI deleted after `up`; /tmp/ts ≈ 36 MB; RSS ≈ 30 MB; MemAvailable ≈ 200–205 MB. Kernel has `vm.panic_on_oom=1`, `kernel.panic=3` (unchanged): running out of RAM = reboot. Rule: keep > 120 MB available; max 1–2 heavy jobs | 2026-11-30 | The owner | n/a (runtime) | `ROUTER_OUTPUT_LOG.md` "Closing checks 16:25" |
| 2 | 2.4 GHz Wi-Fi | `wireless.wifi0.channel=1` (factory: auto, had picked 6). 5 GHz unchanged (auto, ch 128 DFS) | 2026-11-29 ~20:4x | The owner (exact command) | `uci set wireless.wifi0.channel=auto; uci commit wireless; wifi` | `notes/findings.md` "Stock changes approved by the owner" B; backups `recon/stock_changes_20261129/` (private) |
| 3 | Quagga (zebra, port 2601) | stopped + disabled | 2026-11-28 | The owner | `/etc/init.d/quagga enable && /etc/init.d/quagga start` | `notes/findings.md` "Router clean-up" 2 |
| 4 | ledetools (UDP 55555, vendor remote-command service) | stopped + disabled (recommended to stay off) | 2026-11-28 | The owner | `/etc/init.d/ledetools enable && /etc/init.d/ledetools start` | `notes/findings.md` "Router clean-up" 3 |
| 5 | breakpad_reporter (crash collector) | stopped + disabled | 2026-11-29 | The owner | `/etc/init.d/breakpad enable && /etc/init.d/breakpad start` | `notes/findings.md` "Router clean-up" 8 |
| 6 | ZeroTier | stopped + disabled; no remote path via ZeroTier (`--via zt` dead) | 2026-11-28 | The owner (second request) | `/etc/init.d/zerotier enable && /etc/init.d/zerotier start` (identity backup `R/live_config/zerotier_backup/`, secret) | `notes/findings.md` "Router clean-up" 5; `CLAUDE.md` |
| 7 | uhttpd port 8080 "firmware" section | `uci delete uhttpd.firmware` + commit; port 80 web UI unchanged | 2026-11-29 | The owner | `cp /etc/config/uhttpd.bak-20261129 /etc/config/uhttpd && /etc/init.d/uhttpd restart` (PC copy `R/live_config/uhttpd.before`) | `notes/findings.md` "Router clean-up" 7 |
| 7a | uhttpd backup file | `/etc/config/uhttpd.bak-20261129` exists on /overlay | 2026-11-29 | The owner (same change) | `rm /etc/config/uhttpd.bak-20261129` (after OpenWrt, not needed) | same |
| 8 | LTE watchdog | `/etc/lte-watchdog.sh` deleted and its cron line removed; crontab empty. A stuck mobile link needs a manual restart | 2026-11-28 | The owner | copy back `R/live_config/lte-watchdog.sh` to `/etc/`, `chmod +x`, add `* * * * * /etc/lte-watchdog.sh` to `/etc/crontabs/root`, `/etc/init.d/cron restart` | `notes/findings.md` "Router clean-up" 6 |
| 9 | Broken cron line | `/etc/cron.d/internet-watchdog` line (pointed to a missing file) removed from crontab | 2026-11-28 | The owner | not useful to undo (the file never existed) | `notes/findings.md` "Router clean-up" 4 |
| 10 | Spare NAND slot (stock mtd16 `rootfs_1`, physical 0x80000) | **Stock 1.5.2-20230216 again** (N5 2026-12-01 10:29: 5/5 volume sha256 = backup; new random image_seq, erase counters kept). Used for N4-auto test runs 1–8f before | first N3 2026-11-30 ~14:56–14:58; latest 2026-12-01 10:01 (run 8f) | The owner ("Yes, N2 and N3 now") | **N5:** `notes/tools/n5_restore_spare_slot.sh` (guards, `ubiformat /dev/mtd16 -y -f /tmp/mtd16_rootfs_1.bin`, per-volume sha check vs `recon/n5_prep/volume_sha256.txt`). Needs the owner's yes | `ROUTER_OUTPUT_LOG.md` §N3; `notes/software_ramboot_plan.md` N3/N5; `docs/AUDIT.md` §6 |
| 11 | RAM-only items (lost at reboot) | memwatch logger `/tmp/memwatch.sh` → `/tmp/memwatch.log` (restarted 16:25); RAM toolboxes `/tmp/tools`, `/tmp/alpine*` only when installed | 2026-11-30 | The owner (monitoring) / per job | `kill $(cat /tmp/memwatch.pid)`; `rm -rf /tmp/tools /tmp/alpine /tmp/alpine2` | `ROUTER_OUTPUT_LOG.md` "Closing checks 16:25" |

## Areas checked and equal to factory (no deviation)

| Area | State | Note | Evidence |
|---|---|---|---|
| mtd10 `0:APPSBLENV` (U-Boot settings) | all zeros, md5 `fcd6bcb5…` = backup ("Bad CRC" → U-Boot defaults) | Written several times on 2026-11-30 (P5, P6, N2 tests, incl. one U-Boot saveenv) and each time restored to zeros | `ROUTER_OUTPUT_LOG.md` P5/P6/N2, closing checks |
| NOR mtd0–14 + TRAINING mtd15 | 16/16 md5 = `mtd_backup/` (2026-11-30 16:25) | never written except mtd10 above | `recon/router_writes_20261130/nor_md5_live_1625.txt` |
| BOOTCONFIG (mtd2/3) | primaryboot = 1 (runs physical slot B @0x3e80000 = stock 3.4.2) | rehearsal only after N5 | `notes/openwrt-port/BOOTCONFIG_SWITCH.md` |
| Active slot mtd17 `rootfs` | stock 3.4.2 (only /overlay changes listed above) | — | `R/mtd_backup/backup_log.txt` |
| 0:ART (mtd13), ledeinfo (mtd14) | = backup | critical, never written | `nor_md5_live_1625.txt` |
| `network` config | md5 = original (wan26 disable test undone 2026-11-29) | do not disable wan26 on stock | `notes/findings.md` "Stock changes" A |
| `dhcp` / IPv6 / firewall tests | IPv6 relay test and method-1 test fully undone (2026-11-29) | — | `notes/findings.md` IPv6 sections |
| Modem | no settings changed (AT reads and DIAG capture only) | — | `notes/findings.md` DIAG section |

## Changes made before this project (pre-project, by the owner or earlier setup)

Found in `/overlay` and shell history on 2026-11-28 (`R/extra/overlay_files.txt`); not made by this project, listed so they are not mistaken for factory defaults:
telnet off / dropbear SSH on; DMZ to the ASUS router (192.168.100.73; the owner: not needed on OpenWrt);
configs edited in March 2026; the original Tailscale install (1.96.2, removed 2026-11-28, replaced by row 1);
ZeroTier install (row 6); modem mode lock NR5G-only (origin not recorded).

## Rules for this register

- Add a row for every router change **in the same session** it is made (date, the owner's words, undo, evidence).
- No secrets here: no keys, passwords, IMEI/ICCID, Tailscale/ZeroTier identities.
- Before an OpenWrt install, every row must be either "kept on purpose" or undone (the owner's rule: no flash until all is disclosed).

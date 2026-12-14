# Next re-flash: issues and changes to put into the next OpenWrt image

Started 2026-12-13, when the router went live on OpenWrt (image = round p12d build, kernel sha16 0978304c…, factory.ubi md5 50320b9e…).
Every time something is changed on the live router by hand, or a problem is found, it is listed here, so the next image has it built in.
Status: **LIVE-FIX** = already changed by hand on the running router (lost if the image is installed again without it) ·
**IN TREE** = in `hardware/`, the next build includes it · **OPEN** = not done yet · **OWNER** = needs the owner's decision or presence.

## A. Changed by hand on the live router (all also IN TREE)

| # | What | Router files | Tree | Date |
|---|---|---|---|---|
| A1 | Blocking categories page (Services → Blocking categories), 10 on/off switches over adblock | /usr/libexec/rpcd/suncomm-adblock, /www/luci-static/resources/view/suncomm/adblock_categories.js, menu.d + acl.d `luci-app-suncomm-adblock.json` | hardware/90-system/files/main | 2026-12-13 07:15 |
| A2 | Bands page listed only the allowed bands (n28/n78, NSA empty): now reads `policy_band` = all hardware bands | /usr/libexec/rpcd/modem-diag | hardware/12-luci-modem-diag | 2026-12-13 |
| A3 | Pages clearer (owner 2026-12-13): Bands = one 5G table with SA / NSA columns (separate modem settings) + 4G table, "in use" marks, unused bands hidden behind "Show all bands", warning when a band in use would be removed; 5G info = "Bands in use: n78 (main) + n28 (extra)" + readable CA table + same-tower note; Cell lock = note that a lock holds only the main cell | view/suncomm/modem_bands.js, modem_info.js, modem_cell.js | hardware/12-luci-modem-diag | 2026-12-13 (installed, md5 = tree) |
| A4 | Antenna aim: three cards RSRP / SINR / RSRQ, each green / yellow / red (good ≥-90 dBm / ≥13 dB / ≥-10 dB; poor <-105 / <0 / <-15), wrap on a phone (values overlapped before); antenna table in the same colours | view/suncomm/modem_aim.js | hardware/12-luci-modem-diag | 2026-12-13 (installed, md5 42422c1f = tree) |
| A5 | Bands page v3 (owner: "why 2 boxes", "too long"): compact chips like before, grouped 5G / 4G, one box per band; 5G ticks set the SA list, NSA follows (NSA-capable bands only) when NSA bands are set, left unchanged while NSA is off; in-use bands green with main / extra | view/suncomm/modem_bands.js | hardware/12-luci-modem-diag | 2026-12-13 (installed, md5 dbf8e334 = tree) |
| A6 | luci-theme-material installed with `apk add` (Software test, owner yes): 1 package, no dependencies, overlay +284 KB; theme NOT switched (owner picks in System → System → Language and Style) | /www/luci-static/material* | hardware/90-system/config/main.config (Material + Footstrap added 2026-12-13; OpenWrt-2020 was removed from the official feed 2026-11-04 in favour of Footstrap; Argon = third-party, not added) | 2026-12-13 |
| A7 | Firewall rule `suncomm_torrent` Allow-Torrent-IPv6: wan → lan, tcp+udp 51413, IPv6 only (IPv4 is carrier NAT). Added with a 90 s auto-undo; router, IPv4 and IPv6 checked OK, undo cancelled | /etc/config/firewall | hardware/90-system/files/nss/etc/uci-defaults/91-suncomm-torrent | 2026-12-13 |
| A8 | Antenna aim: "Sound follows" choice (RSRP / SINR / RSRQ of the main band; was RSRP only) | view/suncomm/modem_aim.js | hardware/12-luci-modem-diag | 2026-12-13 (installed, md5 126cb5ed = tree) |
| A9 | 5G info: "Modem" section with model + full firmware build (AT+QGMR, e.g. RM520NGLAAR01A06M4G_01.001.01.001); rpcd `info` gains `firmware`; IMEI not shown | rpcd/modem-diag (md5 b669f8c3), view/suncomm/modem_info.js (md5 45300273) | hardware/12-luci-modem-diag | 2026-12-13 (installed = tree) |
| A10 | 5G frequency lock list (owner 2026-12-13): Modem → Cell lock top section "5G frequency lock (several frequencies)": all frequencies seen here (carrier log + in use), band + MHz, tick boxes, mode Off / Prefer (`nr5g_pref_freq_list`) / Lock (`nr5g_earfcn_lock`), add by ARFCN; 3-minute auto-undo; rpcd `freq_get/freq_set/freq_clear` + ACL | rpcd/modem-diag (md5 3820b93d), view/suncomm/modem_cell.js (md5 8db7de94), acl.d/luci-app-modem-diag.json (md5 22a7d1b1); old copies in /root/bak_freq | hardware/12-luci-modem-diag | 2026-12-13 (installed = tree; no lock set yet) |
| A11 | Auto best frequency (owner: "optional: normal or auto find the best and lock"): `suncomm-freqfinder` tests no-lock + each known 5G frequency as main carrier (other bands kept for CA), ~30 MB each, keeps the fastest as Prefer (default) or Lock only if ≥10 % better than no lock, else clears the lists; skips when busy (>4 Mbit/s) or while a safety check runs; Stop puts the old setting back. Mode Normal (default) / Auto (daily or Sundays, hour); started by suncomm-modemmon `finder_tick`; rpcd finder_get/set/run/stop; uci `suncomm_monitor.finder` (created on first Save) | /usr/sbin/suncomm-freqfinder, suncomm-modemmon (md5 97d1dedf), rpcd/modem-diag (c5c3834e), modem_cell.js (05453efd), acl (b94c60ad) | hardware/12-luci-modem-diag | 2026-12-13 (installed; finder md5 46dd7713 live, tree 59b8ba53 = +10 % rule, not yet copied: router offline) |
| A12 | **Live image replaced by the clean public image** (rc1 candidate b, sysupgrade sha256 c1b0aba4…, build 2026-12-13 13:44) with `sysupgrade` keep-settings = F7 rehearsal PASS. All earlier A-items are now inside the image (A6 themes too); settings kept from the overlay. Before-copies on PC: recon/f7_update/ (settings backup, overlay copy, mtd md5 before/after) | whole slot A | hardware/ (commit 6f080c8) | 2026-12-13 21:46 |

- **A13 (2026-12-14 07:22–07:55) installer rehearsal:** switch to Suncomm → `suncomm_install_openwrt.py --install --settings` → uninstall → reinstall from the as-bought state with settings. PASS; router back on the same public image with all settings; flash outside the firmware slots unchanged.

## B. Issues found, to fix or check

| # | Issue | Status | Fix idea |
|---|---|---|---|
| B1 | Root password is still the temporary test default (selftest WARN) | OWNER | The owner changes it in System → Administration; then run `setup_settings.bat` so the PC tools use the new one. The image must keep a temporary default for remote test rounds. |
| B2 | A new LuCI page only shows in the menu after logging out and in again (session ACL) | note | No fix needed. Tell the owner after each live page install. |
| B3 | **TESTED 2026-12-13: works** (`apk update`: 10 165 packages; luci-theme-material installed fine). Was: not tested. Uses **apk** with **snapshot** feeds (downloads.openwrt.org/snapshots …/aarch64_cortex-a53); our build is a fixed snapshot r0-5b38de0, so newer snapshot packages may not match (libc/ABI); kernel modules will not match the NSS kernel (driver store only) | OPEN | Test "Update lists" + install/remove one small userspace app. If mismatches: pin the feeds to our build, or show a warning on the page. |
| B4 | **FIXED 2026-12-13 10:2x: store folder b3e9469d pushed to the public store (b6c010c..b176c9f); `apk update` clean, 11 220 packages, `apk add --simulate kmod-usb-storage` OK.** Was: CONFIRMED 404; CAUSE FOUND 2026-12-13: URL is right, but the store has no folder for this image (kernel b3e9469d). Folder built (1164 kmods, signed) on branch `driver-store-public` (worktree recon/driver_store/public, on top of the public repo commit b6c010c) → owner push to alwaris86/suncomm-o2-pro-m01m43-openwrt driver-store fixes it.** Every new image needs its folder pushed (DRIVER_STORE.md).** The driver-store feed URL points to `alwaris86/suncomm-o2-pro-m01m43-openwrt` (branch driver-store); the project repo is `suncomm-o2-pro-openwrt` | OPEN | Check that the URL exists, or fix it in 96-suncomm-feeds. |
| B5 | Memory: MemAvailable 75–86 MB; adblock (dnsmasq 27 MB) and tailscaled (~40 MB) are the biggest | OPEN | Blocking categories page lets the owner choose; cloud-DNS options in notes/enhancements.md (E3 research); smaller tailscale build. |
| B6 | Back-to-Suncomm needs the PC (`suncomm-switch stock`) | OPEN | MESH hold ≥10 s = switch to stock (OpenWrt side); LuCI "System switch" page (F10). |
| B7 | No "Start OpenWrt" button on the Suncomm side | OWNER | Extra small page on the stock web server + MESH hold on stock (stock change, needs the owner's yes, installed while on stock). |
| B8 | T21: one Wi-Fi + Speedtest freeze seen earlier, cause unknown | OWNER | Real-client black-box run with the owner at home. |
| B9 | Wi-Fi client test (T17 + E11) | OWNER | Phone or PC joins the test Wi-Fi, when the owner is home. |
| B10 | Tests that need the owner at home: band lock apply/restore, cell lock, SMS send/delete | OWNER | One session at home. |
| B11 | Download SQM (ingress cake on ifb4wwan0) stops all 5G data on the NSS image (test C 2026-12-13) → router fell back to stock via suncomm-diag | OPEN | Keep download unshaped (latency under load only +15 ms). If ever needed: find why ifb redirect fails on wwan0 (NSS / raw-ip MHI) on a test round, never on the live router. |
| B12 | suncomm-diag freeze rule sends the router to stock after 3 short data freezes within minutes — right for test rounds, harsh for daily use (one bad minute = Suncomm) | OPEN | Daily-use profile: R1/R2 repairs + modem restart, return to stock only after a long outage (e.g. 30 min) or at boot failures. |
| B13 | Remote tests on the live router need an auto-revert armed before every change | RULE | `(sleep 90; uci revert <cfg>; restart) &`, cancel when the check passes. |
| B14 | 2026-12-13 12:51:29: router went silent over Tailscale = **power was switched off by accident** (black box log ends 12:51:29, all normal before; owner confirmed). Tailscale's "Online" flag stayed stale for 1.5 h. Back 14:25 on OpenWrt, boot confirmed (fb_count 0), finder update 59b8ba53 installed | — | — | CLOSED (not a fault) |
| B15 | dnsmasq logs "possible DNS-rebind attack detected: dns.msftncsi.com" every minute: Microsoft's IPv6 check answers with a private address on purpose (fd3e:4f5a:5b81::1); rebind protection drops it, so Windows PCs may think IPv6 is missing | /etc/config/dhcp | hardware/90-system/files/nss/etc/uci-defaults/92-suncomm-ncsi (adds rebind_domain msftncsi.com) | FIXED 2026-12-13 14:37 (owner yes): applied live, AAAA answer passes, no more warnings; old dhcp config in /root/bak_freq/dhcp.before_ncsi |

- **B16 (2026-12-14) Wi-Fi real client: PASS.** Owner measured 500 Mbit/s over 5 GHz (160 MHz Wi-Fi 6, link 1441 Mbit/s); stock gave 302–344. T17 closed.

## C. Wanted features (not built yet)

- MESH button: hold ≥10 s = back to Suncomm (B6).
- Adblock with fewer MB: hybrid cloud DNS (Control D / AdGuard DNS) + small local lists, or NextDNS (notes/enhancements.md, E3 research 2026-12-13).
- Simple DNS provider picker like the ASUS one (Cloudflare / Google / AdGuard / Cloudflare Family).
- E4 guest Wi-Fi (undecided), F5 night band schedule (measure first), F10 system switch page.
- **Tailscale self-heal (from B14):** every 5 min on the router: if the internet works but `tailscale status --json` shows no DERP home / no recent peer handshake, or `tailscale netcheck` fails, restart tailscaled (at most once per 30 min, logged). Belongs in suncomm-modemmon or the tailscale init script. Also consider a second remote path (Telegram /status command is read-only; a `/restart-tailscale` command would help remote recovery).

## D. How the next flash works (reminder)

Build (private, after `make_firstboot.py`) → guarded spare-slot install (same as the live switch on 2026-12-13, `recon/live1/`) → env_install_v2 → boot → suncomm-bootok confirms after 5 min. Settings made in LuCI live in the overlay of the current install and are **wiped** by a new ubiformat: export them first (`o2 config-backup`) and restore after.

## E. Look and feel (owner 2026-12-13: "more beautiful UI")
- Candidate themes: **Footstrap** (official feed 2026: collapsible sidebar or top bar, light/dark, menu search, page router), **Argon** (most popular modern look, third-party, light/dark, background image; not in the official feed → add its git repo to the build), **Material** and **OpenWrt-2020** (official feed, theme files only, no RAM cost). Plan: build all chosen ones into the next image; switch in System → System → Language and Style. A Material install via apk would also be the B3 Software-page test.

## F. Modem firmware (owner asked 2026-12-13)
- Plan + method: notes/modem/R03_UPGRADE_ASSESSMENT.md "Update 2026-12-13" (at home, SMB share + QFirehose, one run). Now RM520NGLAAR01A06M4G_01.001.01.001. Advice given: keep it; update only for a concrete modem problem a newer build fixes (QFirehose over the modem's own link; risk of a modem needing recovery, settings reset). Optional: research newer builds and changelogs (no install).

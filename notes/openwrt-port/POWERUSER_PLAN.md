# Power-user enhancements — compatibility plan (2026-12-12)

The idea list is in `notes/enhancements.md` § E-POWERUSER. This file checks each idea against what the router can actually carry.
For each idea it gives the cost, how it fits the NSS image, and a verdict: **GO**, **ADJUST** (do it in a lighter or safer way),
**LATER**, **NO** (not recommended) or **N/A** (does not apply to this router).
Evidence classes: PROVEN-LIVE / PROVEN-OFFLINE / INFERRED / ASSUMED / OPEN. Nothing here has touched the router.

## 1. The budget (what the final image has to spare)
| Resource | Fact | Evidence |
|---|---|---|
| RAM seen by Linux | **415 MiB** (424 500 KiB); the rest of the 512 MB is reserved for NSS firmware, Wi-Fi firmware (wcss 20 MiB), TrustZone, etc. | `recon/p8e/ex/diag/boot_1/snap_367s_end_of_round/free.txt`, dmesg — PROVEN-LIVE |
| RAM free after boot | **~105 MiB "available"** (6 min after boot, Wi-Fi + 5G up, Tailscale, adblock, ModemManager, collectd running) | same `free.txt` — PROVEN-LIVE |
| Biggest RAM users | dnsmasq with the adblock list ~27 MB · ModemManager ~16 MB · Tailscale (no memory cap set on OpenWrt; ~30 MB on stock *with* a cap) · mmcli monitor 7 MB · mbim-proxy 6 MB · two DoH proxies 3.5 MB each · collectd 3.7 MB | `ps.txt` same folder (VSZ) — PROVEN-LIVE; Tailscale size INFERRED |
| Flash | image 30.8 MB; slot ≈ 58 MB → **≈ 25 MB left** for saved settings/extra files | image size PROVEN-OFFLINE; slot size INFERRED (`notes/openwrt-port/final-image/README.md`) — measure `df /overlay` next round |
| CPU | 2× A53 (OpenWrt shows 1296 MHz). Forwarded 5G traffic mostly runs on the NSS accelerator, not the CPU | `PLANC_NSS.md` l.79 — PROVEN-LIVE |

**Rules for adding features:**
1. Keep **≥ 60 MiB RAM available** after everything is on. The headroom covers adblock list reloads (they briefly double the list), Wi-Fi client spikes and Tailscale bursts. The budget for new features is therefore about **40 MiB**, plus whatever the step-0 tuning frees.
2. Keep the image **≤ 40 MB**, leaving ≥ 15 MB for settings.
3. **One process talks to the modem's AT port at a time:** every new script uses the same lock as the Modem pages (`/var/lock/modem-diag.lock`).
4. **Anything that needs to see each packet** (shaping, per-device counting) runs into the NSS accelerator, which moves offloaded traffic past Linux. Check this first for every traffic feature.

## 2. Verdict per idea
### A — Cellular
| ID | Idea | Cost (RAM / flash) | Compatibility check | Verdict |
|---|---|---|---|---|
| A1 | Modem watchdog + auto-recovery | ~0.5 MB / < 10 KB (shell) | Step 1 (restart wwan) = **`watchcat` already in the image** (restart_iface). Step 2 `AT+CFUN=1,1` = small script, must take the modem lock, wait out the cell-lock safety net and ModemManager's own reconnect (cool-down 10 min). **Step 3 (GPIO power toggle) not safe as written:** GPIO 27 is a DTS *hog* (Linux holds it, user space cannot toggle it), and cutting power under a live PCIe/MHI link can hang the kernel. Last resort instead = watchcat "reboot" after 15 min. | **ADJUST** (steps 1–2 + reboot; no GPIO) |
| A2 | APN / PDP manager with Malaysian presets | 0 / < 20 KB | ModemManager **owns the PDP contexts** and sets the APN at every connect from UCI (`option apn/iptype/auth`). Writing `AT+CGDCONT` behind its back is overwritten or causes a mismatch. | **ADJUST**: preset dropdown that writes the UCI fields of `luci-proto-modemmanager` (CelcomDigi, Maxis, U Mobile, Unifi, Yes, plus custom); show `AT+CGDCONT?` read-only on the Modem page |
| A3 | Network mode selector (Auto / 5G SA / NSA / LTE) | 0 / < 10 KB | The modem currently stores `mode_pref NR5G`, `nr5g_disable_mode 2` (NSA off) — the owner's 5G-only lock (findings l.261). That is why the NSA band list shows "0". ModemManager also has `allowedmode 5g` in UCI and re-applies it, so the page must change **both** UCI `allowedmode` and `AT+QNWPREFCFG="mode_pref"/"nr5g_disable_mode"` together, save the original, and offer "Restore", like the band page. | **GO** (with restore + clear warning that Auto/LTE removes the 5G-only lock) |
| A4 | SIM slot switcher | — | The router has **one physical SIM slot** (findings l.805); a second slot or eSIM is not wired (INFERRED). | **N/A** |

### B — Traffic, privacy, routing
| ID | Idea | Cost | Compatibility check | Verdict |
|---|---|---|---|---|
| B1 | Encrypted DNS + stop DNS leaks | already paid (~7 MB) | **Already in the image and running**: `https-dns-proxy` with Cloudflare + Google, "force DNS" on (PLANC_NSS l.175, PROVEN-LIVE). Optional saving: one provider instead of two (−3.5 MB). Optional extra: a firewall rule refusing LAN port 853 (DoT) so devices cannot bypass. | **DONE** (+ small tweaks) |
| B2 | 464XLAT for IPv6-only networks | ~0 until used / ~30 KB | `kmod-nat46` is already in the image; only the `464xlat` package is missing. The current carrier gives IPv4 + IPv6, so it is not needed today. NAT46 traffic is not NSS-accelerated (slower path) — fine as a fallback. | **GO — owner 2026-12-12**: add `464xlat` (uses the `kmod-nat46` already in the image), interface prepared but **off**; it switches on only if the carrier gives no IPv4 (test: confirm it stays off and costs no RAM with the current SIM) |
| B3 | Policy routing (pbr) + Tailscale / WireGuard | pbr ~0.2 MB; Tailscale already 30–60 MB | Tunnelled traffic is not NSS-accelerated: Tailscale (WireGuard in Go) on 2× A53 gives roughly 50–100 Mbit/s (ASSUMED, measure). pbr + nft marks work with fw4. Kernel WireGuard (`kmod-wireguard`, ~0.3 MB, much less RAM than Tailscale) is the lighter choice for a commercial VPN. | **LATER** (only if the owner has a real need: exit node / VPN provider) |
| B4 | SQM / cake against bufferbloat | already in image | **Already on: upload only, 20 Mbit/s.** Download shaping does not fit: (1) NSS/ECM moves offloaded flows past Linux qdiscs, so cake never sees them; (2) shaping 300–580 Mbit/s with cake on 2× A53 would cut the speed. Next step = measure bufferbloat (Waveform test) with the owner. Research option: NSS's own qdisc (`nssfq_codel`, needs the nss-qdisc kmod). | **KEEP as is** + measure |

### C — Hardware and thermal
| ID | Idea | Cost | Compatibility check | Verdict |
|---|---|---|---|---|
| C1 | Thermal monitor (graph only) | ~0.5 MB / < 30 KB | SoC thermal zones are **already graphed** (`collectd-mod-thermal`). Missing: modem temperature (AT+QTEMP) in the same graphs. No fan on the board (INFERRED, check PCB photos), so there is no fan curve. **Push alerts removed (owner 2026-12-12).** | **GO** (graph only), part of the "modem monitor" service (below) |
| C2 | Data usage / quota tracker | vnstat2 ~1 MB RAM / ~0.2 MB | **nlbwmon (per device) cannot work on NSS** (PROVEN-LIVE, PLANC_NSS l.178; removed from the image). `vnstat2` counts per *interface* (total 5G usage per day/month) from interface counters; whether `wwan0` counters stay correct with NSS must be tested against a known download. Per device = E-NSSUSAGE research. | **ADJUST**: vnstat2 for the monthly total (after a counter test); per device later |

### D — Extra ideas from the earlier list
| ID | Idea | Cost | Verdict |
|---|---|---|---|
| D1 | Signal-drop push alert (RSRP < −110 dBm / SINR < 5 dB) | ~0 | **REMOVED (owner 2026-12-12: no alerts)**; signal stays visible on 5G info and in the graphs |
| D2 | Carrier-aggregation change log | ~0 (log in /tmp, 200 KB cap) | **GO**, part of the modem monitor |
| D3 | Speed test from the router | `iperf3` already in image | **ADJUST**: no librespeed/Ookla CLI (Go/binary, 8+ MB flash, ~15 MB RAM). Use a small `curl` download test against Cloudflare's speed endpoint, plus iperf3 for LAN tests |
| D4 | Forward SMS to the phone | ~0 | **GO — owner 2026-12-12.** New SMS (ModemManager) → forwarded, then kept on the router (not deleted). Privacy: SMS text, including bank codes, leaves the router, so the destination must be the owner's own (her Telegram bot/chat or her ntfy topic with a secret name). Destination token kept in UCI on the router only, never in git. Switch on/off on the SMS page |
| D5 | Dynamic DNS | ~0.1 MB / ~0.2 MB (`ddns-scripts` + `luci-app-ddns`) | **GO — owner 2026-12-12**, with limits: IPv4 is behind carrier NAT (a name for it cannot reach the router from outside), so the useful record is **IPv6 (AAAA)** of the router. **No firewall ports are opened by DDNS**; remote access stays through Tailscale unless the owner later asks for a specific open port. Provider (e.g. Cloudflare or DuckDNS) + token chosen by the owner, token only on the router |
| D6 | 802.11r fast roaming | 0 | **N/A** now: needs a second AP of the same system; the ASUS is a separate router (AiMesh is not compatible) |
| D7 | UPS / power-fail via USB | — | **N/A**: no external USB port (only the internal modem USB link) |

## 3. New power-user ideas (2026-12-12), checked the same way
| ID | Idea | Cost | Why / check | Verdict |
|---|---|---|---|---|
| E1 | **Tailscale memory cap on OpenWrt** (`GOMEMLIMIT=40MiB GOGC=50`, as on stock) | frees ~10–30 MB | The OpenWrt `tailscaled` runs without a cap (VSZ 1.26 GB, so the real size is unknown); stock was fixed the same way on 2026-11-30 | **GO, first** |
| E2 | **zram swap** (compressed RAM swap) | ~30 KB flash, uses RAM only under pressure | Absorbs memory spikes (adblock reload, many Wi-Fi clients) instead of the out-of-memory killer | **GO** |
| E3 | **Adblock list trim** | frees ~10–20 MB | 331 198 domains = dnsmasq ~27 MB. Keep only useful lists | **NEXT TIME** (owner 2026-12-12: focus on it later, enable only useful lists) |
| E4 | **Guest Wi-Fi** (separate network, no LAN access) | ~1–2 MB (extra AP interface) | UCI + firewall only, no package; keeps visitors off the LAN | **UNDECIDED** (owner 2026-12-12: not sure) — not built until she decides |
| E5 | **Wi-Fi schedule** (e.g. off 01:00–06:00) | 0 | cron + `wifi down/up`; LuCI "Scheduled tasks" already present | **optional** |
| E6 | **Wake-on-LAN** (etherwake + luci-app-wol) | ~50 KB | Wake a home PC remotely through Tailscale | **optional** |
| E7 | **Settings backup to the PC** (`o2 backup-config`: `sysupgrade -b` → PC folder, dated) | 0 on the router | Toolkit, PC side; after every settings change | **GO** |
| E8 | **Daily health report** (toolkit, PC side: RAM, temperatures, signal, uptime, errors) | 0 on the router | Builds on `o2 all`; the black box already logs on the router | **optional** |
| E9 | Web terminal (`luci-app-ttyd`) | ~0.2 MB / ~1 MB RAM | Admin-only shell in the browser; SSH already works | **optional** |
| E10 | UPnP / NAT-PMP | ~0.3 MB | Under carrier NAT it cannot open anything from the internet; adds risk | **NO** |

## 4. Combine: one "modem monitor" service instead of several scripts (amended 2026-12-12: no alerts)
Watchdog step 2, modem temperature, CA log and SMS forwarding all need the modem regularly.
One small shell service (`/usr/sbin/suncomm-modemmon`, procd) does all of them in one loop:
- every 60 s: take the modem lock, then send AT+QENG="servingcell", AT+QCAINFO and AT+QTEMP in one go;
- write the values for collectd (graphs: modem temperature, RSRP/SINR) and the CA change log (/tmp, capped). **No push alerts.**
- watchdog: no internet for 3 min (two ping targets) and watchcat's interface restart did not help → AT+CFUN=1,1 (at most once per 10 min, never during the 3-min cell-lock test);
- SMS forwarding: ModemManager reports a new SMS → send it to the owner's destination (on/off switch, retry while offline).

Settings live in UCI `/etc/config/suncomm_monitor` (watchdog on/off, SMS forward on/off + destination), with one LuCI page "Modem → Monitor".
Cost: about 1 MB RAM and under 30 KB flash.

## 5. Final decision list (owner 2026-12-12: "what I don't mention, please proceed too")
Everything the owner did not mention goes ahead in the recommended (safe) form. Items that cannot work on this router or add risk with no gain stay out.

| Decision | Items |
|---|---|
| **GO (owner named)** | B2 464xlat (prepared, off until the carrier gives no IPv4) · D5 DDNS (IPv6 record, no open ports) · D4 SMS forwarding (owner's own destination) |
| **GO (not mentioned → proceed, safe form)** | E1 Tailscale memory cap · E2 zram swap · A1 watchdog (watchcat restart → AT+CFUN=1,1 → router reboot; no GPIO) · A2 APN presets (UCI of ModemManager) · A3 network-mode selector with Restore · C1 modem temperature graph · D2 CA change log · C2 vnstat2 monthly total (after a counter test) · D3 curl speed test · B1 keep both DoH providers + block LAN DoT (port 853) · B3 pbr + kernel WireGuard **installed but off** (no VPN until configured) · B4 SQM stays upload-only + bufferbloat measurement · E5 Wi-Fi schedule (built, off; times set in LuCI) · E6 Wake-on-LAN · E7 settings backup to the PC (toolkit) · E8 daily health report (toolkit) · E9 web terminal (admin login only) |
| **Next time** | E3 adblock: keep only useful lists |
| **Undecided (owner)** | E4 guest Wi-Fi (`luci` only, no package; can be added any time in Network → Wireless) |
| **Removed (owner)** | C1/D1 push alerts |
| **Out — cannot work or not safe** | A4 SIM switch (one SIM slot) · D6 802.11r (no second AP of the same system) · D7 USB UPS (no external USB port) · E10 UPnP (useless behind carrier NAT, adds risk) · GPIO modem power toggle (can hang the kernel) · librespeed/Ookla CLI (too big) · nlbwmon per device (NSS bypass, proven) · cake download shaping (NSS bypass + CPU cost) |

## 6. Order of work (each step = build → spare-slot round → measure RAM/flash → owner check)
| Phase | Content | Expected RAM change |
|---|---|---|
| 0 | Measure first (read-only, next round): `df /overlay`, `VmRSS` of tailscaled / dnsmasq / ModemManager, MemAvailable after 30 min | — |
| 1 | E1 Tailscale cap, E2 zram | **+10 to +30 MiB freed** |
| 2 | A3 mode selector, A2 APN presets, modem monitor (A1 step 2, C1 graph, D2 CA log, D4 SMS forward) + Monitor page, B2 464xlat (off), D5 DDNS, B1 DoT block | −2 MiB |
| 3 | C2 vnstat2, D3 speed test, B3 pbr + WireGuard (off), E5 Wi-Fi schedule (off), E6 Wake-on-LAN, E9 web terminal | −2 MiB (+ ~1 MiB only while the terminal is open) |
| 4 (PC side) | E7 settings backup, E8 daily health report (toolkit) | 0 on the router |
| Next time | E3 adblock lists | +10 to +20 MiB freed |

Total image growth estimate: ~1.5 MB (ddns-scripts, 464xlat, pbr, wireguard, vnstat2, etherwake, ttyd, zram-swap) → ~32 MB, inside the 40 MB rule.
**Accounts and keys: placeholders (owner 2026-12-12: "make it ready, put placeholders, the user fills them in").**
- DDNS: `luci-app-ddns` is installed with one example service **disabled**, provider/domain/username/token = `CHANGE_ME`. The user opens Services → Dynamic DNS, fills in the fields and ticks Enabled. While disabled, nothing is sent anywhere.
- SMS forwarding: Modem → Monitor page has empty fields: method (Telegram / ntfy / off, default **off**), Telegram bot token + chat id, or ntfy server + topic. The service forwards nothing while the fields are empty or the method is off.
- No real key is ever written into the image or git; the user's values live only in the router's settings (`/etc/config/ddns`, `/etc/config/suncomm_monitor`), and they are kept across firmware updates like the other settings.

## 7. Can each item be installed by hand inside OpenWrt? (checked 2026-12-12)
Yes for most items. The NSS image has the package manager (`apk`, LuCI **System → Software**). It has the official OpenWrt package list (≈ 10 000 programs, `apk update` OK on 2026-12-10) and our **driver store**. The driver store is needed because driver packages must match our own kernel exactly. The final image's kernel fingerprint `c782ae40…` (manifest) already has a driver-store folder with `kmod-wireguard`, `kmod-zram` and `kmod-nat46` (branch `driver-store`). Our own pieces are not in any package list; they come with our image.

| Item | Ready-made package (install by hand possible) | Our own work (comes with our image) |
|---|---|---|
| B2 464xlat | `464xlat` (+ `kmod-nat46`, already in the image) | — |
| D5 DDNS | `ddns-scripts`, `luci-app-ddns` (+ provider add-on e.g. `ddns-scripts-cloudflare`) | the disabled example with placeholders |
| E2 zram | `zram-swap` (+ `kmod-zram` from the driver store) | — |
| C2 data total | `vnstat2`, `luci-app-vnstat2` | counter check |
| B3 VPN | `pbr`, `luci-app-pbr`, `wireguard-tools`, `luci-proto-wireguard` (+ `kmod-wireguard` from the driver store) | left switched off |
| E6 Wake-on-LAN | `etherwake`, `luci-app-wol` | — |
| E9 web terminal | `ttyd`, `luci-app-ttyd` | admin-only setting |
| D3 speed test | `curl` (iperf3 already in) | small test script/button |
| E1 Tailscale cap | — | 2-line change to the Tailscale start script |
| B1 DoT block | — | one firewall rule |
| E5 Wi-Fi schedule | — (cron is built in) | 2 cron lines, off |
| A1, C1, D2, D4 | — | the "modem monitor" service + Monitor page |
| A2, A3 | — | additions to our Modem pages (APN presets, mode selector) |
| E7, E8 | — | toolkit on the PC (nothing on the router) |

**Install by hand vs. build into the image:**
- Built in = compressed inside the read-only part, survives a reset, and costs less flash.
- Installed by hand = goes into the ~25 MB settings space, uncompressed, and must be installed again after every firmware update (apk can keep a list).

Plan: build the items above into the next image. Hand install stays available for anything extra the owner wants later.

## 8. Owner ideas round 2 (2026-12-12), checked against the hardware
Facts used: no external USB socket (P7 = the modem's internal USB AT port), no fan / no fan header and no cooling
device in the DT (modem 53–56 °C, SoC 64–67 °C, trips 70/80 °C, `limit_rates` 0), buttons GPIO 29 = front MESH
(KEY_WPS_BUTTON), 38 = Reset, 23 = LIGHT (BTN_0); carrier = two n78 carriers (620736 / 627360) + n28 CA.

| Item | Decision | Form |
|---|---|---|
| F1 Antenna aiming page | **GO** (owner) | LuCI Modem → Aim: browser polls a small read-only rpcd call (`AT+QENG="servingcell"` + `AT+QRSRP`) every 500 ms; tone pitch + full-screen colour from SINR/RSRP, computed in the phone's browser. Polling stops when the page is hidden. |
| F2 Per-antenna health (`AT+QRSRP`) | **GO** (owner) | table PRX/DRX/RX2/RX3 per RAT on the Modem page; flag a path ≥ 10 dB below the others or at the "no signal" value. |
| F3 MESH button | **GO** (owner) | `/etc/rc.button/wps` (KEY_WPS_BUTTON): short press = modem refresh (`AT+CFUN=1,1` through the existing modem-diag path, rate-limited); hold 3 s = VPN on/off (only once WireGuard/pbr is configured) with the logo LED as confirmation. Never a flash write from a button. |
| F4 Telegram commands | **GO, limited** | part of D4 (off + empty fields by default): read-only commands only (`/status`, `/ip`, `/signal`, `/speedtest`), accepted only from the owner's chat id. **No commands by SMS** (the sender number can be spoofed). No reboot/flash/AT pass-through over Telegram. |
| F5 Night/day band schedule | **Measure first** | do the night signal sample (Q8 in findings) first; only if n78 really disappears at night, build a cron profile on top of the existing band lock + Restore. |
| F6 sing-box/xray split tunnel | **Out for now** | 15–30 MB flash + heavy CPU on 2×A53; B3 pbr + WireGuard (installed, off) covers split routing. |
| F7 AdGuard Home | **Out** | no external storage; E3 adblock (next time) instead. |
| F8 Fan curve | **Out** | no fan or header; temperatures far from throttling. |
| F9 mwan3 USB failover, USB NAS/extroot/aria2/Samba | **Out** | no external USB socket (would need a hardware mod). |
| F10 Switch Suncomm ↔ OpenWrt | **Proposed, not on a button** (owner asked for a button; Claude advised against, 2026-12-12) | belongs to plan step 7 (OpenWrt installed in one slot). A LuCI page "Switch system" with a typed `SWITCH` confirmation using the proven C10 guarded BOOTCONFIG method (write → read-back → restore on mismatch), plus a small return helper in the Suncomm half. Writing BOOTCONFIG (NOR mtd2/3) is outside CLAUDE.md rule 5 → each use needs the owner's explicit approval until the owner decides otherwise. A button would allow accidental presses and gives no chance to check power before a NOR write. |

## 9. Status 2026-12-12: A2 + A3 written (not built yet)
- LuCI Modem → **Bands & mode** (was "Band lock", `modem_bands.js`): Network mode (Automatic / 5G SA only / 5G NSA only / 4G LTE only / Manual tick boxes), APN profile (Malaysian presets + Custom, IP type, auth, user/password, read-only `AT+CGDCONT?`), then the unchanged band lock.
- Backend `modem-diag`: `mode_get/mode_set/mode_restore` write modem `mode_pref` + `nr5g_disable_mode` **and** UCI `allowedmode/preferredmode` together (SA → NR5G/2/5g · NSA → LTE:NR5G/1/4g\|5g pref 5g · LTE → LTE/0/4g · Auto → AUTO/0/any); `apn_get/apn_set/apn_restore` write UCI only. Original kept in `/etc/suncomm/{mode,apn}.orig`; each change keeps the previous setting in `/tmp/modem-diag/` and **auto-undoes after 3 min without internet**. ACL updated.
- PC tests: node syntax (all Modem JS), JSON, `dash -n`, and a BusyBox run against a fake modem + fake uci: all mappings, refusals (no type ticked, bad mode, bad APN, quote in password), Restore, and both auto-undo paths PASS. Router test pending (next build + round).

## 10. Status 2026-12-13 00:20: phases 1-4 written (owner 2026-12-12: "proceed with phase 1, then next n next automatically")
| Phase | What | Files | Tested |
|---|---|---|---|
| 1 | E1 Tailscale cap (GOMEMLIMIT 40MiB / GOGC 50, UCI `tailscale.settings.gomemlimit/gogc`), E2 zram 128 MB lzo-rle | `hardware/90-system/files/nss/etc/init.d/tailscale` (feed copy + cap), `uci-defaults/98-suncomm-zram`, nss.config | round p10a (running) |
| 2 | modem monitor `suncomm-modemmon` (history 24 h, CA log, watchdog step 2 = AT+CFUN=1,1 after 15 min offline, max 1/30 min, never during a guard; SMS forwarding Telegram/ntfy, off), Modem -> Monitor page, B1 DoT block, B2 464xlat (off), D5 DDNS duckdns IPv6 placeholders (off; IPv6 is on `wwan`, checked p10a), "AT port busy" wait 5 -> 15 s | `hardware/12-luci-modem-diag/...`, `uci-defaults/93-suncomm-phase2` | PC: 32/32 (fake modem, OpenWrt x86 rootfs); round p11a (queued) |
| 3 | C2 vnstat2 (wwan0, DB on flash, saved hourly), D3 speed test (curl, Cloudflare; Monitor page button), B3 pbr + WireGuard (off), E5 Wi-Fi schedule (commented cron), E6 Wake-on-LAN, E9 ttyd (@lan), F1 Antenna aim page + F2 per-antenna table (AT+QRSRP), F3 MESH button (short = modem refresh, rate-limited), F4 Telegram read-only commands (off) | `uci-defaults/92-suncomm-phase3`, `modem_aim.js`, `suncomm-speedtest`, `rc.wps/50-suncomm-mesh` | PC: 16/16; round p12a (queued, waits for p11a) |
| 4 | E7 `o2 config-backup`, E8 `o2 health` (+ click files 18/19) | `toolkit/` | live on the router (OpenWrt, p10a): both OK |
Not done (owner): E3 adblock lists (next time), E4 guest Wi-Fi (undecided), F5 night band schedule (measure first), F10 system switch page (needs her approval per use).

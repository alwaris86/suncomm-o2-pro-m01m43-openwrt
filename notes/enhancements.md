# Feature improvements — Suncomm O2 Pro (M01M43) (kept up to date)

**Order of work (the owner, 2026-11-29):** first finish all tools and data collection; then improve the **stock** system part by part (one change at a time, each checked for compatibility with the old 2015–2016 software and the hardware limits, each with an undo step); OpenWrt flashing only after that.

Each item: what we found (evidence) → what to do on OpenWrt → whether it could also be done on stock now (all stock changes are writes: ask the owner first). Status: **IDEA** · **PLANNED** · **TESTED** · **DONE**.

## Connectivity
| # | Item | Evidence | OpenWrt plan | Stock now? | Status |
|---|---|---|---|---|---|
| E1 | **IPv6 for LAN devices** | carrier gives one /64 on rmnet (`2402:b400:xxxx:xxxx::/64`), **no prefix delegation**; LAN in server mode → odhcpd "no addresses available"; br-lan has only fe80:: | method 1: carrier /64 on LAN (proven routable 2026-11-29 test 2); relay 2nd; NAT66 3rd | **tested 2026-11-29: NO on stock as-is**: relay gives addresses, but the 2016 odhcpd learns no client routes on the NOARP modem link (see findings "IPv6 relay test"). Needs per-client routes or NAT66 → OpenWrt: relay first, NAT66 fallback (the owner) | TESTED (stock: fails) |
| E2 | Duplicate DHCPv6 clients (**tested 2026-11-29: wan26 is the one carrying IPv6 routes; disabling it broke router IPv6 → undone; keep on stock**) | `wan6` and `wan26` both `proto dhcpv6` on `rmnet_mhi0.1` → 2 × odhcp6c | one wan6 interface only | yes (disable wan26) | IDEA |
| E3 | 4G fallback | `mode_pref` = NR5G only, no LTE | **The owner's decision 2026-11-29: keep 5G-only lock** (4G is slow in her area). Revisit only if the signal log shows 5G outages | — | **DECIDED: keep** |
| E4 | Connection monitor | vendor `lmonitor` pings 223.6.6.6 (AliDNS) 10×/min; removed lte-watchdog pinged 8.8.8.8 | **in the final image:** black box reacts after 30 s without data (R1 reconnect, R2 restart the modem data driver); watchcat backstop: reconnect after 10 min offline, reboot after 6 h (1.1.1.1 / 8.8.8.8) | — | PLANNED (in image) |
| E5 | Modem management | stock uses Quectel MHI driver + quectel-CM (QMI) | mainline MHI + MBIM (`umbim`/ModemManager), LuCI page for signal, bands, cell, SMS | — | IDEA |
| E5b | Modem info on the Status page (the owner 2026-12-05) | stock page shows the IMEI in an editable box (changing an IMEI is illegal → refused) | **in the final image:** read-only "5G modem" box on the main Status page (IMEI hidden until "Show", RSRP/SINR/RSRQ, bands, operator, firmware); ACL allows only two read-only mmcli calls | — | PLANNED (in image) |
| E6 | Signal history | only short logs so far | `collectd` + `luci-app-statistics` or a signal logger with graphs | partly (SSH logger) | IDEA |
| E7 | Latency under load | upload only ~25 Mbit/s; ping max 64–88 ms | **in the final image (2026-12-05):** cake on wwan0 **upload only**, 20 Mbit/s start value, `nat dual-srchost ack-filter`; download not shaped (would cost the CPU needed for speed). Config parse + service checked in emulated OpenWrt; cake queue itself not testable on the PC (WSL kernel has no cake) → selftest line `sqm` at home; tune the rate with a bufferbloat test | no (no SQM on stock) | PLANNED (in image) |
| E8 | Modem link | PCIe link Gen2 ×1 (5 GT/s); modem supports 16 GT/s ×2 | check DT `max-link-speed`/lanes of pcie1 (U-Boot DT says `lane = 1`) — probably board-limited; measure | — | IDEA |
| E28 | Stop n78 carrier ping-pong (optional) | DIAG: network re-adds A5 measurement for n78 620736 every ~4–5 s, measurement gaps 6/80 ms (~7.5 % air time); signal log: primary switches 3410 ↔ 3311 MHz | test a cell/PCI lock on the better carrier (`AT+QNWLOCK="common/5g",…`) only after measuring speed on each carrier; keep unlocked if speed is not better | yes (AT command, reversible) | IDEA |
| E29 | n28 secondary cell is noisy | DIAG: n28 RSRP −95 dBm but SINR 3.5–4 dB | measure speed with/without n28 (band lock 78 only vs 28:78); router placement/orientation | yes (reversible) | IDEA |
| E9 | Modem firmware | R01A06; newer R01A08 / R03A04 exist | optional update with QFirehose (separate job, own risk) | possible from stock | IDEA |

## Remote access / VPN
| # | Item | Evidence | OpenWrt plan | Status |
|---|---|---|---|---|
| E10 | **Tailscale stable** | stock ran userspace mode, re-downloaded 29 MB into RAM each boot, `curl -k`, overwrote resolv.conf | official package (1.104.6 in our builds; stock runs 1.104.7 since 2026-11-30) built into the image, kernel `tun` mode, restore backed-up `tailscaled.state`, subnet route 192.168.100.0/24 | PLANNED |
| E11 | Firewall zones for VPN interfaces | ZeroTier interface had no zone → default ACCEPT to all router services | put `tailscale0` (and any VPN) in its own zone with explicit rules | PLANNED |
| E12 | ZeroTier (optional) | removed from stock; identity backed up | only if the owner wants it again (package 0.46 MB) | IDEA |

## Security
| # | Item | Evidence | OpenWrt plan | Status |
|---|---|---|---|---|
| E13 | Up-to-date software | 141 CVEs in curl/OpenSSL/BusyBox (Grype); dnsmasq 2.80 14 CVEs; kernel 4.4.60 | OpenWrt **main** (Linux 6.18, current dnsmasq/OpenSSL 3); first image built 2026-11-29. Move to the first stable release that contains the family-D switch support | PLANNED |
| E14 | SSH hardening | ssh-audit: `ssh-rsa`, `dh-group14-sha1`, `hmac-sha1` fail | Ed25519 host key, SHA-1 off (default in new Dropbear), optional key-only login | PLANNED |
| E15 | Remove vendor services | ledetools (AES UDP command channel), mesh firmware server, TR-069, mesh MQTT in old slot | not present in OpenWrt | PLANNED |
| E16 | Web admin password | default `admin` stored base64 | strong root password; LuCI over HTTPS | PLANNED |
| E17 | DMZ review (**The owner 2026-11-29: not used → drop on OpenWrt**) | DMZ forwards all WAN IPv4 to 192.168.100.73 | keep only if needed; prefer explicit port forwards | IDEA |
| E18 | Connection limits | SYN-flood 25/s (INPUT only); conntrack max 8192 | keep SYN protection; size conntrack for 512 MB RAM | IDEA |

## Performance / system
| # | Item | Evidence | OpenWrt plan | Status |
|---|---|---|---|---|
| E19 | Routing speed without NSS | stock uses Qualcomm NSS offload; OpenWrt official has none | software flow offloading; measure vs stock (179–212 Mbit/s PC download baseline); community NSS builds as a later option | IDEA |
| E30 | Thermal headroom | all sensors 65 °C, first trip 70 °C, no fan | watch temperature in long tests; better airflow/placement; OpenWrt thermal config with same trips | IDEA |
| E20 | More free RAM | stock 404 MB visible; OpenWrt reserves less (no 16 MB NSS, WiFi 48 MB vs 84 MB) | confirm on RAM boot; optional zram-swap | IDEA |
| E21 | Dual-boot fallback | slot B keeps stock 3.4.2 | install OpenWrt in slot A ("rootfs", primaryboot 0); document a switch-back procedure | PLANNED |
| E21b | Firmware switch buttons (the owner 2026-12-05) | — | OpenWrt: System → Firmware switch ("Start Suncomm", in the image); Suncomm: System → Firmware switch (prepared, installed after the real install with the owner's yes); only the U-Boot setting changes; notes/openwrt-port/FIRMWARE_SWITCH.md | PLANNED |
| E22 | Backups | — | regular config backup (`sysupgrade -b`), keep `mtd_backup` copies off-device | PLANNED |
| E23 | DNS | tailscale script forced 8.8.8.8; router uses carrier DNS | dnsmasq with chosen upstream; optional DNS-over-HTTPS (`https-dns-proxy`) | IDEA |
| E24 | TTL setting (**The owner: keep, 2026-11-29**; done for OpenWrt in `openwrt-port/files/etc/nftables.d/10-suncomm-ttl.nft`, IPv4 + IPv6) | stock `ttl` feature enabled (hides tethering from carrier); netfilter TTL/HL modules present | reproduce with nftables if the mobile plan needs it | IDEA |
| E25 | LEDs | 8 LEDs mapped (4G/5G/eth/status) | LED triggers: 5G/4G LEDs show RAT/signal, eth LEDs show link | IDEA |
| E31 | WPA3 possibly on stock | driver reports SAE support + GCMP-256/CCMP-256 | test WPA2/WPA3 mixed + PMF on stock hostapd (if the QCA hostapd build supports SAE) — improvement phase | IDEA |
| E32 | Download & verify images on the router | router curl 8.14.1/OpenSSL 3 reaches downloads.openwrt.org (HTTP/2 200) | flash procedure: fetch image + `sha256sum` check on the router itself | PLANNED |
| E26 | WiFi | 5 GHz ch 128 (DFS) HE160 2×2 2.4 Gbit/s, 2.4 GHz ch 6 HE20; **WPA/WPA2 mixed, no PMF (`ieee80211w=0`), no WPA3**; 14 clients on 5 GHz | ath11k with **WPA2/WPA3 + PMF**, keep HE160 if DFS stable, guest WiFi on its own VLAN | IDEA |
| E27 | Data usage | no per-device stats | **in the final image (2026-12-05):** nlbwmon (LuCI "Bandwidth Monitor", per device, monthly from day 1), database on flash `/etc/nlbwmon` (package default was RAM = lost at power-off), saved every 6 h; selftest line `data-usage` | PLANNED (in image) |


## Limits found and how to unlock them (collected 2026-11-29; apply only in the improvement phase, one at a time)
| # | Limit (current value) | What it limits | Unlock option | Compatibility / risk |
|---|---|---|---|---|
| L1 | SYN-flood protection: 25 new TCP/s, burst 50 (`syn_flood`, INPUT only) | new connections **to the router** (SSH, web, scans) — not internet traffic | raise (e.g. 200/s, burst 500) or disable on LAN only; OpenWrt fw4: `synflood_rate`/`synflood_burst` | keep it on WAN side; low risk on LAN |
| L2 | Conntrack table 8192 entries (`nf_conntrack_max`), 7168 buckets | simultaneous connections for all devices (P2P, many clients) | 32768–65536 (512 MB RAM allows it) via sysctl | ~300 B per entry → 64k ≈ 20 MB RAM; fine |
| L3 | Conntrack TCP established timeout 7440 s | old idle entries fill the table | lower (e.g. 3600) if table fills | low risk |
| L4 | TCP buffers `rmem_max`/`wmem_max` 160 KB, `tcp_rmem/wmem` max 3.2 MB | speed of the router's **own** TCP (Tailscale, downloads on the router) on high-latency links | 4–16 MB | more RAM per socket; fine on 512 MB |
| L5 | Congestion control only `cubic`/`reno` (kernel 4.4) | router's own TCP under loss | **BBR** on OpenWrt (kernel 6.18 has `tcp_bbr`; kmod-tcp-bbr is in the test image) | OpenWrt only |
| L6 | `somaxconn` 128, `netdev_max_backlog` 2000 | burst handling | 1024 / 5000 | low risk |
| L7 | `fs/file-max` 40364, `ulimit -n` 1024 | open files/sockets per process (dnsmasq, tailscaled) | raise ulimit for busy services | low risk |
| L8 | Web server `uhttpd -n 3` (max 3 script requests at once), `-t/-T 60` | LuCI/web UI responsiveness | `max_requests` 10+ | low risk |
| L9 | SSH `dropbear -T 3` (3 password tries), `-K 300` keepalive | login attempts | keep (security); use keys | — |
| L10 | DHCP pool start 10, limit 240, lease 12 h | max 240 LAN devices | widen if needed | none |
| L11 | WiFi `maxsta` 128 per radio, channel/htmode `auto` | clients per radio | keep; set fixed channel/width after a survey | DFS rules |
| L12 | `txqueuelen` 1000 on rmnet/br-lan/eth1, 0 on WiFi | bufferbloat / latency under load | SQM (cake) instead (E7) | OpenWrt |
| L13 | Modem PCIe link Gen2 ×1 (5 GT/s, ~4 Gbit/s raw); modem can do Gen3/4 ×2 | ceiling far above 5G speeds seen (≤ 212 Mbit/s) | check DT `max-link-speed` for pcie1 (U-Boot DT `gen3 = 1`, `lane = 1`) | board-limited lanes; low priority |
| L14 | No NSS offload in OpenWrt (stock has it) | routing CPU load at high speed | software flow offloading; later community NSS builds | measure first |
| L15 | Upload ~25 Mbit/s | carrier/radio, not router | 5G n78 placement/orientation (cell sheet), SINR | physical |
| L16 | 5G-only lock (no LTE) | fallback | **kept by the owner's decision** | — |
| L17 | Modem DIAG (was thought locked) | signalling capture | **SOLVED 2026-11-29**: works on `ttyUSB0` with BusyBox 1.36 `stty raw` + `nc -l` | — |
| L18 | Router BusyBox `nc` client-only, no `stty`, no python/socat | tooling on stock | **DONE 2026-11-29 (RAM only):** BusyBox 1.36.1 + Alpine toolbox (tcpdump, socat, ethtool, iperf3, mtr, mtd-utils, i2c-tools) in /tmp; re-install script | gone after restart |
| L19 | PC: 7.7 GB RAM (~1 GB free), Docker VM 3.7 GB | heavy scans (cve-bin-tool > 3 GB) | `.wslconfig memory=6GB` + close apps, or a bigger PC | The owner's machine |
| L20 | PC disk: Docker data on C: | build space | **done**: moved to F:, 23 GB cleaned | — |

## How we work (process improvements)
| # | Item | Why |
|---|---|---|
| P1 | Run at most 1 heavy job (Docker, scans, downloads) at a time; light SSH jobs alongside; check `docker stats` and free RAM before starting more | 2026-11-29: PC 87 % RAM used, cve-bin-tool 2.4 GB of 3.7 GB Docker limit; one OOM kill already |
| P2 | Gentle network scans (≤ 18 probes/s) | router SYN-flood limit 25/s blocked SSH once |
| P3 | Read versions from package lists, never run daemons with guessed options | `odhcpd -h` started a second odhcpd |
| P4 | Write scripts with LF line endings (binary/`newline="\n"`) | CRLF broke a container script twice |
| P5 | Extract Linux file systems inside Linux or keep tar archives | NTFS lost 8 case-twin files |
| P7 | After any Docker error, confirm health by running a real test container (not just `docker version`); watch for Docker Desktop self-updates | 2026-11-29: engine answered version checks but still failed jobs with HTTP 500; it had updated 29.4.0 → 29.9.3 |
| P8 | Cap heavy containers with `--memory` so only that container stops, not the whole engine | crash at 08:31 took two jobs down |
| P9 | Keep jobs short: 10–15 min signal baselines; long runs only to catch rare events. Use `suncomm_run.py --stream` for any job over a few minutes so it can be stopped without losing data | 2026-11-29: the owner asked why jobs ran 1–2 h; the logger could not be stopped without losing everything |
| P10 | Prefer the router's own view for complete lists (e.g. `netstat` for all 65 535 ports in seconds) and use outside scans only as a short cross-check | full Nmap needs ~60 min because of the 25/s SYN limit |
| P11 | Check disk space before big Docker jobs (`docker system df`, C: free); keep Docker data on F: | Docker vhdx 31.5 GB on C:, C: 31 GB free (2026-11-29) |
| P12 | Run long containers detached (`docker run -d --name …`) and watch with `docker wait`, so a closed client session cannot kill the job | 2026-11-29 09:04: chunked Nmap died with `context canceled` from the client while the engine was fine |
| P13 | Never prune Docker volumes/cache without listing them for the owner first | her own project container `zakat-app-web` exists on this Docker |
| P14 | Don't run SSH-heavy jobs while the full Nmap scan runs (it uses 18 of the 25 new connections/s); `suncomm_run.py` retries 3× | CPU sampler failed to connect during the scan |
| P6 | Optional: raise Docker memory (WSL `.wslconfig`) or close other apps before heavy scans | only 1 GB PC RAM free during scans |
- DTS tidy (from S1 dt-schema check, cosmetic): rename LED nodes to led-*, keys to button-*, drop nand-bus-width on spi-nand; re-run notes/tools/docker/dtschema_check.sh. Check signal-leds names stay blue:wan-5 etc.

- **Faster boot (the owner, 2026-12-01):** keep bootdelay=1 (UART recovery door) and no new U-Boot env writes. Gains come from the final image (small kernel volume ~6 MB vs 29 MB initramfs itb read by U-Boot; squashfs rootfs) + trimming unneeded services after install; measure power-on to internet (target ~45-60 s, mostly 5G registration). Test settle 150 s can shrink after T9b is solved.

## E-BANDTEST: on-demand band / carrier-aggregation test (the owner, 2026-12-02)
- **Wanted:** a tool the owner starts herself (LuCI button or `suncomm-bandtest`) that tests **n78 only**, **n28 only** and **n78 + n28 (CA)**, shows a table (download / upload / ping, averages of 2–3 rounds) and applies the best choice or lets her pick. On demand only, not automatic.
- **Facts (stock, 2026-12-02 22:1x, read-only AT):** 5G **SA** (`AT+QENG="servingcell"` → NR5G-SA, n78, RSRP −104, RSRQ −11, SINR 18); CA active: `AT+QCAINFO` → PCC NR5G BAND 78, SCC NR5G BAND 28.
- **Design:**
  1. Save the current setting first: `AT+QNWPREFCFG="nr5g_band"` (and mode_pref); always restore it on abort/error.
  2. Lock per option: `AT+QNWPREFCFG="nr5g_band",78` / `28` / `28:78`; wait for re-attach + data (10–30 s); check `AT+QCAINFO` (CA active?) and `AT+QENG="servingcell"`.
  3. Speed: 2–3 rounds of multi-stream downloads (curl) + upload + ping; average; report data used.
  4. Result table in LuCI/CLI; apply the winner or restore the saved setting.
- **Caveats to show in the tool:** CA is decided by the network (allow both bands is normally best); speed varies by time of day; ~0.5–1 GB per full run; the band lock is stored in the modem (NV) — the tool must restore it.
- **When:** after T14 (wwan0 RX drops) is fixed — the current OpenWrt bottleneck (~70 Mbit/s) would hide band differences.
- Also: add a CA check (`AT+QCAINFO` via /dev/wwan0at0) to suncomm-selftest and the next test run.

## E-SPEED: ideas to raise the speed ceiling (the owner, 2026-12-02) — assessed
Facts today: 5G **SA**, CA **n78 (PCC) + n28 (SCC)**, RSRP −104 / SINR 18; stock clients 265–410 Mbit/s down, 13–23 up.

| # | Idea | Possible? | How / notes |
|---|---|---|---|
| S1 | **CA with more bands, 5G + 4G together** | partly | 4G+5G together = **EN-DC (NSA)**: LTE anchor + NR; our plan uses **SA** (NR-CA n78+n28). The operator decides which combinations it configures. Test: allow NSA + LTE bands (modem setting), compare SA-CA vs NSA EN-DC with the on-demand tester (E-BANDTEST). Modem: RM520N-GL supports many NR-CA / EN-DC combos (read list: `AT+QNWPREFCFG="ue_capability_band"`, VERIFY). |
| S2 | **Understand which bands the carrier combines, make it follow our choice** | yes (understand) / limited (control) | Capture the radio setup messages (RRC Reconfiguration: SCell add/release, band combos) with our DIAG tools (QCSuper + decode scripts, already used on stock). We can **allow/forbid** bands and **lock cells**; the network still decides what it schedules. |
| S3 | **"Unlock" the plan's speed limit** | **no** | Plan limits / fair-use shaping are enforced in the operator's network (per-SIM policy), not in the modem or router. Nothing on our side can remove them, and trying to evade them breaks the plan terms. Legitimate options: a different plan/APN the operator offers, test at off-peak times. |
| S4 | **Understand how the tower communicates** | yes | Learn from our DIAG captures: SIB/MIB (cell config), RRC setup, measurement reports, CA activation, scheduling (MCS, MIMO layers, PRBs). Write `notes/radio_basics.md` with owner-level explanations + examples from her own cell. |
| S5 | **Unlock all bands for travel** | yes, mostly | RM520N-**GL** is the global variant (many LTE/NR bands). Band selection is a modem setting (`AT+QNWPREFCFG="nr5g_band"/"lte_band"`). Abroad it works if the SIM/operator allows roaming (or a local SIM). We keep the current lock at home (5G-only, n28:78) and add a "travel profile" (all bands) to the on-demand tool. Use only bands licensed in the country you are in (the modem follows the network's rules). |
| S6 | **Advanced routing** | yes | OpenWrt packages: mwan3 (multi-WAN failover/load balance), pbr (policy routing per device/domain), WireGuard/Tailscale exit routes, VLANs (see S11), static/IPv6 routing. |
| S7 | **TTL tweaks** | already in | Stock and our image set TTL/HL 64 on forwarded traffic (proven runs 9/9c). Nothing more to do. |
| S7b | **IMEI changes** | **no** | Changing a device's IMEI is illegal in Malaysia (and most countries) and against the operator's terms. We do not do or document it. The IMEI stays private (CLAUDE.md rule 6). |
| S8 | **Cell (tower) lock** | yes, with care | `AT+QNWLOCK="common/5g",<pci>,<arfcn>,<scs>,<band>` locks to the best cell (ours: PCI 364, ARFCN 620736, n78). Pros: avoids hopping to a worse cell. Cons: if that cell is down/busy → no service until unlocked. Add to the on-demand tool with **auto-unlock if no data for N minutes**. |
| S9 | **Multiple towers** | network-side / or 2nd link | One modem connects to one serving cell (+ its CA cells). Using two towers at once = a **second internet link** (2nd modem, phone USB tether, or the ASUS's own WAN) + mwan3 load balancing (S6). |
| S10 | **SQM / CAKE QoS** | yes (planned M6) | `sqm-scripts` + `kmod-sched-cake` on wwan0: keeps ping low when the line is full (today loaded ping 150–210 ms vs 22 ms idle). Set limits ~85–90 % of measured speed; measure bufferbloat before/after (waveform/fast.com loaded latency). Note: cake needs CPU; test that it does not cut peak speed. |
| S11 | **Better use of LAN1 / LAN2** | yes, later | With the headerless switch all sockets are one LAN today. Options: (a) wired NAS / PC / TV / access point on LAN1/LAN2; (b) separate guest/IoT LAN per port → needs per-port separation again (802.1Q-based CPU port as in kuncy7's "8021q topology", research item); (c) port 2.5G WAN socket as a second WAN for S9. |

Order of work: T14 (speed fix) → E-BANDTEST (S1/S5/S8 profiles) → SQM (S10) → DIAG radio study (S2/S4) → routing/multi-WAN (S6/S9) → LAN options (S11).

## E-PARITY-IMEI: stock IMEI page (the owner, 2026-12-03)
- Stock web UI has an IMEI **change** function. OpenWrt will **not** get a change function (altering an IMEI is an offence in Malaysia; not built, not documented how). Parity item instead: LuCI status shows the IMEI **read-only, masked by default** (reveal on click), from ModemManager. Record in findings where the stock page/function lives (for completeness only).

## E-RADIOLOG: tower ↔ modem signalling log (the owner, 2026-12-03)
- Goal: an on/off logging service on OpenWrt that records the modem's signalling (RRC/NAS: cell setup, handovers, CA SCell add/release, measurements, granted QoS/AMBR, registration), viewable in Wireshark, plus a plain-English summary page (cell, bands, CA, granted rate, recent handovers).
- Building blocks already proven on stock: DIAG on ttyUSB0 + QCSuper (`--tcp`), decode scripts (`notes/tools/docker/decode_nr_rrc*.sh`, `diag_bridge.sh`). On OpenWrt the DIAG port is `wwan0qcdm0` (seen in runs 6+).
- Design: (1) service streams DIAG to rotating pcap files under /tmp or USB (size cap, e.g. 20 MB × 5); (2) optional TCP bridge to the PC for live QCSuper/Wireshark; (3) LuCI page: start/stop, download, summary; (4) never log user data, only signalling.
- Privacy: captures contain IMSI/IMEI/cell IDs → stay on router/PC, never in git (CLAUDE.md rule 6); summary page masks identities.
- Also education: read the network-granted session AMBR (speed policy) and explain it (E-SPEED S3).

### E-SPEED update (2026-12-05, radio survey)
- CA n78 100 MHz + n28 is already on (5G SA, bands 28:78 = all DNB 5G spectrum) → "more bands" cannot add speed here.
- Biggest radio lever: antenna placement. RSRP −105 dBm, antennas 3/4 ~10 dB weaker than 1/2. Test: move the router (window, higher, rotate 90°) while `notes/tools/signal_logger.py 60 1` logs RSRP/SINR; keep the best spot. Optional: external antennas, if the case has connectors (check the PCB photos).
- NSA/EN-DC trial (LTE + NR): changes a persistent modem setting → only with the owner's yes; compare upload/download against SA.
- Idea 4 (plan B, stock-style QMI + QMAP): feasible with mainline mhi_net + rmnet + ModemManager `--test-multiplex-requested`; patch 959 ready in patches-modem-planb/ (kept out of the default build). Possible gain unclear (MBIM + 958 is already near stock); possible benefit: a different data driver if the DR5 freeze is MBIM-specific. Details: notes/openwrt-port/PLANB_QMI_QMAP.md.

## E-NSSUSAGE: data usage per device on the NSS image (the owner, 2026-12-08: "B, but later")
- Problem: Bandwidth Monitor (nlbwmon) reads conntrack byte counters; NSS/ECM offload moves the data without updating them (check (b): whole conntrack table 11.8 KB after MB-sized downloads). Removed from the NSS image (option A) until this is solved.
- Idea B: read per-connection/per-host byte counts from NSS/ECM (debugfs ecm_db / ecm_state, nss stats, or ECM's own conntrack-sync option if the fork has one) and show them per device (small LuCI page, or feed them back into nlbwmon). Research first: which counters the fork exposes, whether ECM can sync stats into conntrack (QSDK has such an option), cost in CPU.
- Status: open, later (after the final image / real install).

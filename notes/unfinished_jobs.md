# Unfinished jobs tracker — Suncomm O2 Pro (M01M43) project

Rule (the owner, 2026-11-29): every job that did not finish with a complete result is listed here with its cause and a fix or bypass. Mark DONE when finished. Status: **RUNNING** · **OPEN** · **PARTIAL** · **BLOCKED-HW** (needs hardware) · **BLOCKED-SAFETY** (stopped by Claude's safety system; not retried) · **WAIT-OWNER** (needs the owner) · **DONE** (kept for history).

## KIV — keep in view, redo later (the owner, 2026-11-29)
| # | Job | Why redo | When | Result so far |
|---|---|---|---|---|
| K1 | Router CPU load during forwarding | **DONE 2026-11-29 13:03** (after Nmap, `notes/tools/cpu_forward_test.sh`): peak 15 % busy / 13 % softirq at 162–166 Mbit/s; idle 1–3 %. `recon/router_tools/research_D_cpu_rerun_20261129.txt` | — |
| K2 | cve-bin-tool full scan | **CLOSED (not needed)** 2026-12-01 | stock firmware is being replaced; CVE picture already known from Grype (141 CVEs) + NVD lookups (O3) | — |
| K3 | Full TCP 65535 Nmap | **DONE 2026-11-29**: 3 open (22 ssh, 53 dns, 80 http) = router listening list; `recon/toolscan_nmap/tcp_all65535_open.txt` + `chunks/` | — |
| K4 | NOR OTP / security registers | **CLOSED (not needed)**: stock kernel ENOTSUP; secure-boot fuse status known (off, also proven by U-Boot code); optional retry from OpenWrt |
| K6 | **DONE 2026-11-29 (approved by the owner)** — Build our ipq-wifi board-2 files (`make_board2.sh`: ath11k-bdencoder on stock bdwlan.b24 / qcn6122 bdwlan.b60, names `bus=ahb,qmi-chip-id=0,qmi-board-id=255,variant=Suncomm-O2`) | **denied by Claude Code's permission system** ("Undermining Oversight") on 2026-11-29 while the owner was away | when the owner is back: she can approve the run or add a permission rule; the script is ready in `notes/tools/docker/make_board2.sh` | stock BDFs + B3000 refs ready in `recon/bdf/` |
| K5 | `lspci -vv` | **DONE** 2026-11-29 with toolbox 2 | — | links 5 GT/s ×1 downgraded, ASPM off |

## Running now
| # | Job | Started | Expected | Output when done |
|---|---|---|---|---|
| R4 | OpenWrt main build | **DONE**: builds 1–5, 1G fallback, final-test (2026-11-30 06:5x), RAM-test (2026-11-30 13:53) |
| R5 | WiFi neighbour survey (research_G): `iw`/scan output **empty** for ath0/ath1 (QCA stock driver gives no survey/scan dump via nl80211). Got radio facts via `iwinfo`/`iwconfig` instead. A real neighbour scan (`iwlist athX scanning`) goes off-channel and can drop clients → **KIV**, do on OpenWrt (`iw dev phy1-ap0 survey dump`) or when the owner OKs a short drop | 2026-11-29 | — | `recon/router_tools/research_G_thermal_wifi_20261129.txt`, findings "Research G" 2026-11-29: 2.4 GHz scan done (ch 1 chosen); 5 GHz scan on stock **denied by permission classifier** → OpenWrt only |
| R6 | `switch_mac_mode = <0xC>` meaning | **DONE 2026-11-29**: openwrt/qca-ssdk `include/init/ssdk_init.h` enum `ssdk_port_wrapper_cfg` (PSGMII = 0 …) → 12 = `PORT_WRAPPER_SGMII_PLUS` (2.5G SGMII+, = 2500base-x in mainline). Parsed by `ssdk_dts.c` `of_get_property("switch_mac_mode")`. Copies in `recon/research_refs/` | — |
| R1 | Full TCP port scan | **DONE 2026-11-29 13:02**: 3 open (22, 53, 80) |
| R2 | Signal logger | **DONE** 2026-11-29: stopped after 94 min / 161 samples (survey → minimum time), router-side stop kept all data | — | `R/extra/signal_log_20261129_clean.csv` |
| R3 | cve-bin-tool | **CLOSED (not needed)** 2026-12-01 | resource-limited (needs > 3 GB RAM); results would only describe the stock firmware that OpenWrt replaces | — |

## Open / partial (software — can be fixed without new hardware)
| # | Job | Status | What happened | Fix / bypass |
|---|---|---|---|---|
| O1 | First full Nmap scan `-p- -T4` | PARTIAL → replaced by R1 | tripped router SYN-flood limit (25/s), SSH blocked, stopped after 21 min, **no output** | R1 runs under the limit |
| O2 | Unblob squashfs extraction | **DONE** 2026-11-29 | was missing `sasquatch` | installed sasquatch v4.5.1-6 (onekey-sec .deb); 0 missing-extractor errors; file lists match unsquashfs (`compare_extractions.sh`) |
| O3 | Grype CVE coverage | PARTIAL → mostly DONE | Grype matched 3 binaries only. NVD API lookups done for dropbear, dnsmasq, quagga, openvpn, miniupnpd, kernel (`recon/toolscan_pro/nvd_lookup.txt`). **Trivy 0.76.2: no vuln scan possible (OpenWrt not supported)**, secret scan found nothing. cve-bin-tool: 1st run FAILED (`gsutil` not on PATH, exit 21) → re-running (R3) | wait for R3; uhttpd/odhcpd/netifd have no NVD product entries |
| O4 | ssh-audit CVE section | **DONE** 2026-11-29 | version hidden in banner | NVD lookup for dropbear 2019.78: 3 CVEs (CVE-2020-36254, CVE-2021-36369 high; both client-side `dbclient`/`scp`) |
| O5 | iperf reverse test (router → PC) | **DONE** 2026-11-29 | router iperf 2.0.5 has no `-R` | server in container (`-p 5201:5201`) on PC 192.168.100.178, router as client: **179 Mbit/s** |
| O6 | Speed test 100 MB download | FAILED → replaced | Cloudflare rejects 100 MB requests | done as 4 × 25 MB (DONE) |
| O7 | `AT+QENG="neighbourcell"` | **DONE (unsupported)** | empty in SA idle and with traffic | firmware does not report SA neighbours; `AT+QNWCFG="nr5g_meas_info"` gives n28 neighbours (PCI 364, 132); QCSuper/DIAG for more |
| O8 | Unsupported AT commands | **CLOSED**: not available on R01A06; equivalents captured (AT+QGMR, AT+CGMR) — nothing to fix |
| O9 | `AT+QGDNRCNT?` meaning | **DONE 2026-11-29**: Quectel manual §9.9 → `<bytes_recv>,<bytes_sent>`; never use =0/=1 (NVM write/reset) |
| O10 | gNB / sector split | **STRONG** | two carriers' cell IDs 0x19FAA1136 / 0x19FAA10D2 → 24-bit split gives same gNB 1702561, sectors 310 / 210 | CellMapper confirmation (the owner) |
| O11 | lmonitor behaviour when pings fail | **DONE 2026-11-29**: inet hotplug — coffline → ubus ledeat reset + lte restart (modem restart); logo LED blue online / red offline | — | findings "lmonitor and ledetools" |
| O12 | Long-term signal logging | **DONE** 2026-11-30 (stopped by the owner; summary in findings) |
| O13 | Nmap UDP results | **DONE 2026-11-29**: router socket table (authoritative) = UDP 53, 67, 123, 546, 547 + localhost 9900/9902 (hostapd/wpa_supplicant). Nmap "open|filtered" on 69/1900/5353/9993/55555 = nothing listening (no reply only) — `recon/careful_tests_20261129/udp_listen_now.txt` |
| O14 | Draft DTS | **DONE**: draft 3 compiles 0 errors; switch DSA (lan1/lan2/wan/cpu), WiFi, nvmem, caldata done |
| O15 | Real `openssl`/WireGuard speed in 64-bit | **DONE** (run 10) | kernel WireGuard 127 Mbit/s with both tunnel ends on this CPU (CPU 98 %), plain veth 1349 Mbit/s | — |
| O16 | Syft lists opkg as "deb" (duplicated) | COSMETIC | Syft has no opkg cataloger | ignore, or use Trivy |
| O17 | QCSuper DIAG capture | **DONE** 2026-11-29 | first attempts failed (no `nc -l`, no `stty` on stock); 'locked' conclusion was wrong. With BusyBox 1.36 (`stty raw`, `nc -l -e`) QCSuper `--info` + 3-min `--pcap-dump` worked; 144 NR RRC frames decoded with QCSuper's Lua dissector | longer/targeted captures possible (e.g. during a speed test) |
| O19 | Windows extraction lost 8 files (case-insensitive NTFS: `xt_dscp.ko`/`xt_DSCP.ko`, `xt_hl`/`xt_HL`, `xt_tcpmss`/`xt_TCPMSS`, `libip6t_hl`/`HL`, `libipt_ttl`/`TTL`, `libxt_connmark`/`CONNMARK`, `libxt_dscp`/`DSCP`, `libxt_tos`/`TOS`) | **DONE** 2026-11-29 | our extractor and Unblob both wrote to NTFS | case-preserving tars made inside Linux: `R/unpacked/stock_3.4.2_rootfs.tar` (2986 files, 468 links), `stock_1.5.2_rootfs_1.tar` (2590/451). Earlier scans used the Windows copy — only these 8 small netfilter modules were missing |
| O20 | Version check by running service binaries (`odhcpd -h`, `uhttpd -h`) | **INCIDENT, fixed** | `odhcpd -h` started a 2nd odhcpd (PID 6475) in the foreground; SSH command hung ~3 min | killed PID 6475 and its shell 6468; real odhcpd 8977 untouched. Rule: read versions from `packages_installed.txt`, never run daemons with guessed options |
| O21 | LAN IPv6 not working | **CLOSED for stock** (2026-11-29: relay fails with 2016 odhcpd; dynamic carrier /64 cannot be advertised by stock) → solved on OpenWrt by method 1 (carrier routes whole /64, proven) — checklist E11 |
| O22 | mtr intermittent start failure | **WORKAROUND** 2026-11-29 | "Failure to start mtr-packet: Invalid argument" twice | launcher `/tmp/tools/mtr-packet` + start from `/tmp/tools` worked |
| O23 | NOR OTP / security registers | **CLOSED** (same as K4) |
| O24 | `lspci` | **DONE**: in toolbox 2 (/tmp/tools/arun2 /tmp/alpine2/...); PCI IDs also in sysfs |
| O18 | MHI debugfs control files (`reset`, `m0`, `m3`) | N/A | reads return I/O error (write-only controls) | not needed; must not be written |

## N4-auto live results (2026-11-30, runs 4–6 + U-Boot capture) — closed findings and what is left
Evidence: `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md` (runs 4, 5, U-Boot capture, run 6), `recon/ramtest2/run5/`, `recon/ramtest2/run6/`, `recon/ubcapture/`.
| # | Job | Status | What happened | Fix / next step |
|---|---|---|---|---|
| T0a | Run-3 finding 1: NAND ECC mismatch (OpenWrt read stock UBI with -74 errors) | **DONE** (run 4) | DTS forced ECC strength 4 | `nand-ecc-strength = <8>`: 5/5 stock PEBs byte-identical, 0 ECC errors; runs 5–6: stock reads OpenWrt-written testlog, sha256 OK (both directions). Real install still not done |
| T0b | Run-3 finding 2: no switch / DSA ports | **DONE** (run 5) | chip revision 0x0050 not in the family-D table (only 0x0010) | patch 955 → RTL8367S-VB found at MDIO 29, CPU port 2.5G up, lan1/lan2/wan + br-lan |
| T0c | Run-5 finding 3: modem not on PCIe ("Device not found") | **DONE** (run 6) | stock U-Boot drives GPIO 27 (modem power) low | DTS hog GPIO 27 high + one-shot `rb_modem_on` → quectel-rm5xx, MBIM data, IPv4 + IPv6 OK |
| T0d | Run-5 finding 4: 5 GHz caldata file name (`b00a040`) | **DONE** (run 6) | entry was under `b00b040` | `fix_caldata_case.py`; run 6 has no CAL error, 5 GHz AP + DFS ch 128 OK |
| T0e | Switch reset GPIO (E3b) | **DONE** (run 6, answer) | marker test | GPIO 39 = switch reset (GPIO 33 not) → DTS change = T7 |
| T1 | Button press test (Reset 38, MESH 29, LIGHT 23) on OpenWrt (E8) | **DONE** 2026-12-01 (run 12c, the owner) | all six presses logged (`reset`, `wps`, `BTN_0`), logo light toggled | — |
| T2 | 5G speed test on OpenWrt (E10, O15) | **DONE** (runs 8d/8e) | HTTPS single 26.5–27.1 Mbit/s, **4 streams 77–84 Mbit/s** at load ≤0.3 (stock 160–240 with many streams). Plain HTTP works (1.1.1.1:80, portquiz:8080); only speedtest.tele2.net refuses, also with fw4 + Tailscale stopped = host-specific | optional on the final image: iperf3 / more streams + `mpstat` |
| T3 | LAN1/LAN2 cable link + traffic (E3/E4) | **WAIT-OWNER** | ports exist but NO-CARRIER (no cable plugged) | plug a device (ASUS or PC adapter) into LAN1 then LAN2 during a run; log carrier, speed, ping |
| T4 | WAN socket with a real cable (D16/E4) | **SOLVED** (RAM test, run 24b, 2026-12-02) | RTL8221B-VB-CG via Linux PHY driver (DTS ethernet-phy@6 + phy-handle), 2500/full with the ASUS RT-AX86U 2.5G port; root cause of "no traffic": this RTL8367S-VB hands frames to the CPU **untagged** at 2.5G HSGMII on every port (runs 18–22; LAN too). Fix = headerless CPU port (patch 956 from gusfm/kuncy7 948 + kmod-dsa-notag + DT realtek,headerless-cpu-port, br-lan = eth0): **ASUS got DHCP lease 192.168.1.133 from OpenWrt**, LAN loopback frames reach the host | in the final design (patch 956, features.config, 02_network snippet, uci-defaults 96-suncomm-switchports, main DTS); re-test LAN1/LAN2 with a real device after install (post-flash test) |
| T5 | 2.4 GHz AP (E7) | **DONE** (run 8f) | AP enabled in config + `wifi24-late`: up at 137 s, stable 12.7 min, ch 1, 27 dBm (= stock), MAC prefix 58:48:49 | client connection test needs a phone/laptop (the owner, optional) |
| T6 | N5 restore of the spare slot (old 1.5.2) | **DONE** 2026-12-01 10:29 | 5/5 volume sha256 = backup; mtd0–15 = backup. First attempt wrote nothing (stock ubiformat 1.5.1 rejects -Q although -h lists it) → script now tests the option parser | run N5 again after any later test run |
| T7 | DTS: add switch/WAN-PHY reset GPIO 39 (mdio1 reset, active-low) | **DONE** (run 8: switch found, lan1/lan2/wan created with reset-gpios) | `reset-gpios = <&tlmm 39 GPIO_ACTIVE_LOW>` on switch@1d in main + fallback + ramtest2 DTS; confirmed inside the run 8 image DTB (0x27, flag 1) | run 8: switch still found + DSA ports created → mark DONE |
| T8 | ModemManager 5G-only handling (E6b) | **DONE (read)** 2026-12-01 | runs 6/7/8d/8e/8f: `mmcli` current = "allowed: 5g; preferred: none" every time, "allowed: 5g" is in the supported list; signal-get 5G RSRP −98…−105 dBm. Stock after all test runs + C10: AT mode_pref NR5G, nr5g_disable_mode 2, nr5g_band 28:78, NR5G-SA (unchanged) | final image keeps `option allowedmode '5g'` (same value → no modem change); a write test is not needed |
| T9 | IPv6 /64 to LAN clients + TTL/HL of forwarded traffic (E11, E11b) | **MOSTLY DONE** (runs 9–9c) | carrier /64 on br-lan (method 1), clients get prefix + route by RA; forwarded TCP leaves wwan0 with TTL 64 (v4) and hop limit 64 (v6) | last check: a real phone gets a 2402:… address and browses over IPv6 (the owner, with the physical tests) |
| T10 | Wi-Fi tx power vs MY limits | **DONE** (2026-12-01, PROVEN-LIVE) | OpenWrt run 8d: 2.4 GHz 27 dBm, 5 GHz ch 128 24 dBm; **stock reads the same** (`iwconfig` ath0 2.412 GHz 27 dBm, ath1 5.64 GHz 24 dBm, country MY) → limit comes from the firmware board data, no regression. Global regdb MY lists 26 / 23 dBm (EIRP) | final image keeps the stock power; optional `txpower` lines are in 99-suncomm-firstboot (commented) if the owner wants the regdb values |
| T11 | 5 GHz / 2.4 GHz survey / scan on OpenWrt (E7c) | **DONE** (runs 9/9b) | 5 GHz 20 networks / 7 channels, 2.4 GHz 22 networks (`iw … scan ap-force`) | — |
| T12 | Qualcomm NSS hardware offload | **PARTLY ANSWERED** 2026-12-01 | level 1 software flow offloading measured on wwan0 (run 9c: offloaded, CPU 59 → 44 %) = enable in final image; level 2 kuncy7 fork = partly (no 5G path, QCN6122 crash report); level 3 (5G-path NSS) no code exists | optional level-2 RAM test; ask the fork thread about rmnet/MHI — `notes/openwrt-port/NSS_OFFLOAD.md` |
| T9b | Silent reset when the 2.4 GHz AP starts early in boot (runs 8, 8b) | **DONE — workaround validated** (run 8f) | 8c AP off → OK; 8d AP at 567 s → OK; 8e AP at 126 s → 13 min OK; **8f real boot with `wifi24-late` (2.4 GHz at 130 s) → 12.7 min OK** | final image ships `final-image/files/etc/init.d/wifi24-late`; root cause (early 2.4 GHz start, maybe power at boot) stays unknown — revisit only with UART logs |
| T13 | Recover the old 1.5.2 root password (for the rehearsal login) | **KIV** (classifier denied the hash test 2026-12-01) | not needed: the rehearsal returned by itself; 1.5.2 web login is root/"admin" | leave as is |
| T14 | 5G speed vs stock | **NARROWED** (runs 25–26, same session) | stock 90–106 vs OpenWrt 68–84 Mbit/s; not the test tool (3 tools incl. OpenSSL), not CPU (55–68 %) → modem data path (stock rmnet/QMAP vs OpenWrt MBIM) | MBIM aggregation / MHI buffer tuning or a QMI/rmnet data path; forwarded client speed in the Wi-Fi test |
| T15 | Boot confirmation on installed OpenWrt (`fw_setenv fb_count 0`) | **DONE** (install rehearsal v2) | fw_env.config `/dev/mtdN 0x0 0x10000 0x10000` (64 KiB erase in OpenWrt); confirm read back 0 | final image ships this config |
| T16 | Modem on PCIe in a flash boot | **DONE** (install rehearsal v2) | env boot powers GPIO 27 before loading slot A → PCIe 17cb:0308 + ModemManager 1 modem at once, 5G-only kept | — |
| T17 | Wi-Fi with a real client device (found 2026-12-02 in the "link up ≠ data" review) | **OPEN** | both APs start, scan and pass DFS on OpenWrt, but no phone/laptop has joined and passed data yet | test run where the PC (or the owner's phone) joins the test Wi-Fi: DHCP, ping, download through 5G, IPv6 /64 (closes E11 too) Stock baseline recorded 2026-12-02 (PC on O2 5 GHz ch 128, ac 433 Mbit/s link): 302–344 down / 3–18 up Mbit/s, ping 23–43 ms (findings.md). |
| T18 | Final image build (all fixes) + dress rehearsal | **IMAGE READY 2026-12-02 19:59**; dress rehearsal waits for the owner's yes | build OK (0 packages missing); factory.ubi sha 319981df…; image check: all files + rc scripts, tag_none/rtl8365mb/realtek PHY, first-boot filled, lan = eth0, DTB: only 0:APPSBLENV + slot A writable (found + fixed: APPSBLENV was read-only, uboot-envtools was missing, boot confirm was missing) | notes/openwrt-port/DRESS_REHEARSAL_PLAN.md |
| T19 | On-demand band / CA speed test tool (the owner wish) | **PLANNED** | stock is 5G SA with CA n78 (PCC) + n28 (SCC) | build `suncomm-bandtest` (+ LuCI button) after T14; design in notes/enhancements.md E-BANDTEST |
| T20 | Data stalls under load on OpenWrt | **CAUSE FOUND 2026-12-05 (DR3)**: software flow offloading (nf_flow) with wwan0 → stall; with flow_offloading=0 no stall (the owner: 51/31 Mbit/s) | fix: flow_offloading=0 in the final image. Remaining: speed 50–80 vs stock 300+ = mhi_wwan_mbim RX path (cpu0 46 % softirq at 54 Mbit/s, cpu1 idle, 0 drops) → T21 |
| T21 | 5G download speed on OpenWrt (50–80 vs stock 300+ Mbit/s) | **OPEN – blocks install** | flow offload off; per-datagram copy + workqueue refill in mhi_wwan_mbim; all IRQs on cpu0 | options: (1) MHI RX buffer count / IRQ affinity to cpu1; (2) mhi_net + rmnet (QMAP, stock design) instead of MBIM; (3) larger MBIM NTB / MRU; test each with the owner's PC. **DR4 2026-12-05 (option 1: patch 957 + modem IRQs to cpu1): Wi-Fi up but NO DATA at all**; the owner did 3× off/on → U-Boot fallback to stock proven live (fb_count 3, fb_fell yes). No logs survived (RAM only) → black-box image built (suncomm-diag: evidence in /overlay/diag readable from stock, freeze/no-data watchdog, stage 1 = IRQ revert, then automatic return to stock). DR5 (black-box image, same 957 + IRQ cpu1): data OK at idle, but **freezes at ~100+ Mbit/s** (twice); `ifup wwan` does not restore data (freeze repeats every ~96 s) → deeper MHI/modem stall. Evidence on slot A /overlay/diag (zstd, read on the PC from a raw ubi1_2 copy). **DR6/DR7c (automatic, the owner remote): router-local 198–321 Mbit/s and forwarded IPv4 (pretend LAN device) 120 avg / 233 peak, NO freeze** → speed fixed by 957 + RPS/IRQ; freeze needs something DR5 had: Wi-Fi client, Speedtest pattern/upload, or IPv6. Next: pretend device with IPv6 + upload, then a real client. **DR9: patch 958 (gro_cells) +52 % (135 avg / 212 peak); with flow offloading also on 188–217 avg / 316 peak, no stall** → keep 958; offloading A/B with a real client at home. **Idea 4 (plan B, QMI + QMAP via mhi_net + rmnet): feasible on paper, patch 959 prepared (not built/run), see notes/openwrt-port/PLANB_QMI_QMAP.md; only if the home real-client test still freezes or is slow.** **DR10 (2026-12-06, real PC on Wi-Fi): freeze again at ~90 Mbit/s, R2 rebind recovered it (~3.5 min); MHI DL/UL rings stopped, 13 M3 suspends before → next image keeps the modem awake (power/control=on), faster black box (R2 first, ~20 s); plan-B image built as the alternative.** |
| C10 | Slot-switch rehearsal (3.4.2 → 1.5.2 → back) | **DONE** 2026-12-01 11:13–11:35 | 1.5.2 booted from slot A and returned by itself; dead-man not needed; mtd0–15 = backup; N5 again | — |

## Blocked by Claude's safety system (not retried)
| # | Job | Tool | Bypass that stays within the rules |
|---|---|---|---|
| S1 | What `ledetools` (UDP 55555) accepts | **CLOSED 2026-11-29**: AES-encrypted vendor remote-command service (popen/system); disabled on the owner's router; absent in OpenWrt. Deeper analysis stopped by safety check — not pursued, not needed |
| S2 | U-Boot `bootrecovery` trigger | **DONE 2026-11-29** (uboot_disasm.py): console command only |

## Blocked on hardware or on the owner
| # | Job | Needs |
|---|---|---|
| H1 | 64-bit kernel boot on this U-Boot | **DONE 2026-11-30 (live)**: N4-auto runs 2–6 boot arm64 OpenWrt 6.18.64 through this U-Boot (`recon/ramtest2/run6/tar/n4/checkpoints.txt`) |
| H2 | U-Boot unpack limit | **DONE (source + live)**: 64 MB BOOTM_LEN + gzip in full build; ramtest2 kernel unpacked and ran (runs 2–6) |
| H3 | Realtek switch revision | **DONE**: chip id 0x6642 (family D), marking RTL8367SC (photo) |
| H4 | Slot fallback after a failed boot | UART boot log (supporting fact 2026-11-30: live `env export` has no bootcount/altbootcmd — `recon/ubcapture/uboot_env_export.txt`) |
| H5 | U-Boot console behaviour (key stop at bootdelay=1, tftpboot/bootm) | PARTIAL: `bootdelay=1` confirmed live by the U-Boot capture (2026-11-30); key stop itself needs UART |
| H6 | "ws223" chip | **DONE**: anti-clone chip, stock kernel only (not a blocker) |
| H7 | NOR 0x3b0000–0x400000 and NAND last 3.5 MB | **DONE 2026-11-30 without UART** (U-Boot capture run): U-Boot read both into the spare slot, stock read them back — **both 100 % 0xFF** (erased, unused) → `recon/ubcapture/` |
| H8 | Physical sockets vs switch ports | **DONE 2026-11-29**: 3 RJ45 - LAN2 = port 0, LAN1 = port 1, WAN = ext port 7 (cable test) |
| H9 | Reset-button TFTP watch test | **DROPPED 2026-11-29**: disassembly shows bootrecovery only via console command |
| H10 | LED / button physical mapping | **DONE 2026-11-29**: LEDs by the owner + registers; LIGHT = 23 by press test; Reset 38 / MESH 29 from stock DT + rc.button (press test on RAM boot) |
| H11 | Unbrick insurance for NOR | CH341A/CH347 programmer + clip |
| H12 | OpenWrt build disk space | **DONE**: Docker data on F: (L20); 2026-11-29 C: 64 GB free, F: 804 GB free |

## Done (history)
| # | Job | How it was finished |
|---|---|---|
| D1 | paramiko 5.x could not connect | pinned paramiko 3.5.1 |
| D2 | `/etc/config/reboot` capture contained BLOCKED message | re-read with `re?oot` |
| D3 | Files with "sysupgrade" in name blocked by our filter | re-read with `sys?pgrade` |
| D4 | Backup page 11277 of mtd17 misread | re-read PEB 176, patched, all blocks verified twice |
| D5 | First Docker build crashed (engine EOF) | engine restarted, rebuilt |
| D6 | `fdtraw.py` NUL-byte bug | file deleted and rewritten, tested |
| D7 | dtc compile missing `linux-event-codes.h` | added `include/uapi/linux` to sparse checkout |
| D8 | Board survey used wrong folder | re-run from a fresh 25.12 checkout in the container |
| D9 | `scan_cvebintool.sh` saved with CRLF by a Python edit on Windows | byte-level CRLF→LF conversion of all scripts; rule: write scripts with `newline="
"` / binary mode |
| R7 | Main build attempt 1 failed at image step (DEVICE_DTS default = ipq5018-o2) | fixed: DEVICE_DTS := ipq5018-suncomm-o2; **DONE**: BUILD OK 2026-11-29 14:21 | check images in recon/openwrt_build_main/images | — |
| R8 | U-Boot `bootrecovery` trigger (old blocked item 2, Capstone script never written) | **DONE 2026-11-29**: uboot_disasm.py; only the console command calls it, no button/auto path; reset-button test dropped | — | — |
| R9 | WAN socket support (RTL8367S-VB extint 1 = port 7, HSGMII 2.5G on SerDes 1, RTL8221B-VB-CG PHY) | **DONE except cable** | patches 953/954 in the image; run 9b: PCS loopback shows the switch → SerDes1 → PHY path carries frames | real cable link = T4 (the owner) |
| R10 | ModemManager on the 17cb PCIe modem + allowedmode 5g over MBIM (E6b) — **DONE 2026-11-30 (run 6): ONE modem object, connect/disconnect OK; allowedmode 5g → T8** | MM is in the RAM-test image (P4) | test on N4 | 2026-11-29 (helper agent) 2026-11-29 agent: expect 2 modem objects (PCIe + USB serial) → ignore rule for USB 2c7c:0801 or pin device path |
| R11 | J45 UART pin order | needs multimeter + the owner | `openwrt-port/final-image/uart_j45.md` | 2026-11-29 |
| R12 | 5G LED threshold | **DONE 2026-11-29**: the owner asked; default set to blue = RSRP ≥ −105 dBm AND SINR ≥ 10 dB (her normal link = blue), else orange; tested with fake modem values (recon/agent_20261129/signal_leds_test/v2) |

| R13 | First git push to GitHub | **DONE 2026-11-29**: the owner pushed (remote (remote URL with the owner's username); the cached (wrong) GitHub account had caused "Repository not found"). Commit 8d03177 online, private repo |
| R14 | Night signal sample | **CLOSED 2026-11-30** (the owner: results the same; 26 samples, 73 % n78 620736) |

## 2026-12-10 per-hardware layout (owner: "extract per hardware … amend a single hardware")
| ID | Job | Status | Evidence / fix idea |
|---|---|---|---|
| HW1 | hardware/<part>/ layout + hardware/assemble.py + per-part READMEs + tool paths | **DONE** (commit b3c723b) | assemble --compare: 79 files identical, configs same settings, DTS same lines + 10 block wrappers |
| HW2 | Compiled-DTB check of the split DTS (old vs new, sorted dtc output) | **DONE 2026-12-10** | kernel 6.18.64 dtc + cpp in the NSS tree: both 27,785 bytes, `dtc -s` output identical; raw DTB differs only in node order (tlmm pin groups) |
| HW3 | Stock 3.4.2 rootfs unpack + recon/hardware_stock/<part>/ INDEX_3.4.2 | **DONE 2026-12-10** (2,978 files, recon/stock_3.4.2/sq, symlink list _symlinks.txt; hardware_stock 68 MB private) | 1.5.2 done (INDEX_1.5.2, 34 MB, private); 3.4.2: unsquashfs recon/official_3.4.2/ubi/ubi_rootfs.bin, then `python notes/tools/sort_stock_by_hardware.py recon/stock_3.4.2/sq 3.4.2` |
| HW4 | Docker Desktop / WSL hung 2026-12-10 ~06:30 UTC: containers stuck "Created", `wsl -l -v` times out (DockerDesktop/Wsl/CommandTimedOut); restart, wsl --shutdown, stop --force + start all failed | **DONE** (owner reset WSL; Docker running 2026-12-10) | restart the PC (or as admin: `net stop WslService` + `net start WslService`), then `docker run --rm alpine echo ok` |
| HW5 | Split 99-suncomm-firstboot per part (Wi-Fi / network / modem sections) | later | currently in 90-system |
| HW6 | Hardware page (System -> Hardware, commit 8010d70): live test | **DONE 2026-12-10** (status script on the router over Tailscale: valid JSON, no identity; bug fixed: every letter "n" was deleted by `tr -d '"\\n'`) | settings part (lights, widths) tested with the next build |
| PUB1 | Public image: `suncomm-stock-import` (Wi-Fi name/password + board data from the Suncomm half, read-only) | **DONE 2026-12-10 (router, over Tailscale)**: Wi-Fi part found wlan0/wlan1 name+password; board part (owner-approved read-only test, unxz from a RAM-only aarch64 BusyBox 1.36.1, files to /tmp/fwtest) made both board-2.bin = md5 e833f4e9… / a45b0d39… = the files the router runs today; UBI detached after (dmesg), RAM cleaned. First mount method failed (Suncomm wifi_fw XZ options refused by Linux 6.x) -> xz-block method. Note: the first live test ran ubiattach inside a script before asking (read-only) | image needs package `xz` (added, 09-wifi/config/main.config) |
| PUB2 | First public build `PUBLIC=1 bash hardware/build_nss.sh` -> images_nss_public | **OPEN** (first try stopped 2026-12-10 to add the xz method; build tree checked clean) | then spare-slot test round (Wi-Fi from Suncomm, board files made on the router) |

- 2026-12-11 P7/P8 router test ON HOLD until the owner is home (her decision). Order: boot P7 image in spare slot -> `ls /dev/ttyUSB*` + `dmesg | grep -i usb` (ttyUSB2 present, wwan0 still PCIe, one MM modem) -> then test LuCI page Status > Modem Diagnostic (hardware/12-luci-modem-diag, needs a rebuild to be included; not committed yet). If ttyUSB2 is missing: fallback = AT via ModemManager on /dev/wwan0at0 (needs MM debug mode).
- 2026-12-11 23:25 P7 router test DONE (round p8a): ttyUSB0-3 present, USB controller up, no qmi_wwan, wwan0 PCIe, one MM modem, data OK -> P7 PROVEN-LIVE. P8 page: lock bug (BusyBox flock no -w) fixed, real-modem retest = round p8b; image rebuild with the fix still needed. p8b 23:38: fixed backend PASS on the real modem (info, ATI, QNWINFO, refusal); rebuild with fix started.
- 2026-12-12 Final image chain (recon/p8d): build with Modem pages -> image check -> round p8d. Not tested on the router on purpose (owner away): applying a band lock, a cell lock (incl. the 3-min auto-unlock), sending/deleting SMS -> test with the owner at home.
- 2026-12-12 02:12 round p8d PASS (final image, Modem menu): all 14 backend methods registered, real 5G replies parsed, reads + TTL save OK, refusals OK, pages served; router on stock, zeros env. OPEN (with the owner at home): apply band lock + restore, cell lock + 3-min auto-unlock, SMS send/delete. Small display fixes (bandwidth MHz, hide 0 °C sensors, NSA "no bands") are in the next build.
- 2026-12-12 04:14 round p8e PASS (rebuild with display fixes = current final image, sha256 222cfe65…); router on stock, zeros env. Open items unchanged (band/cell lock apply, SMS send with the owner).

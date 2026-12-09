# Tool matrix — Suncomm O2 Pro (M01M43) project (kept up to date)

Status: **USED** = run on this project · **EQUIV** = same job done with another tool · **NOT YET** = useful, not run yet · **N/A** = does not fit this router · **NOT USING** = deliberately avoided (binary reverse engineering / emulation of vendor programs, which the safety system stopped twice) · **HARDWARE** = needs a device we don't have yet.

Add new tools at the bottom of the right section. Commands, outputs and dates: `notes/findings.md` (METHODS section). Script details: `notes/tools/README.md`.

## 1. Image unpacking and file systems
| Tool | Status | Version | What we did / why not | Output |
|---|---|---|---|---|
| Binwalk | **USED** 2026-11-29 | 2.3.3 (Docker) | signature + entropy scan of all 18 backup sections; found U-Boot's embedded `dtb_combined.bin` | `R/toolscan/binwalk/` |
| Unblob | **USED** 2026-11-29 | 26.11.26 (Docker) | full extraction of all sections; agrees with our parsers; squashfs step needed `sasquatch` (installed 2026-11-29, O2 done) | `R/toolscan/unblob/` |
| ubi_reader | **USED** | 0.8.16 | UBI volumes of both slots + official file (`notes/tools/ubi_dump.py`) | `R/unpacked/*/ubi*`, `recon/official_3.4.2/ubi` |
| unsquashfs | **USED** 2026-11-29 | 4.5.1 (Docker) | cross-check: same file counts as PySquashfsImage (2986/468, 2590/451) | console |
| PySquashfsImage | **USED** | 0.9.0 | unpacked both rootfs (`notes/tools/sqfs_extract.py`) | `R/unpacked/*/fs` |
| Custom FIT / FDT / MIBIB parsers | **USED** | own (`notes/tools/`) | firmware package, signature trailer, kernel FIT, MIBIB partition table | console + notes |
| jefferson | N/A | — | for JFFS2; this router has none (UBIFS) | — |
| firmware-mod-kit | N/A | — | firmware not encrypted; repack not needed | — |
| router-keygen / dlink-decrypt | N/A | — | not encrypted | — |
| OpenWrt firmware-utils | NOT YET | — | needed only when building/packing images | — |
| EMBA / FACT_core / FAT / OFRAK / fwanalyzer | NOT USING | — | core is automated binary analysis/emulation; unpacking, versions and version-diff already done by hand | — |

## 2. Low-level text and byte tools
| Tool | Status | Version | What we did | Output |
|---|---|---|---|---|
| dd | **USED** | BusyBox 1.30.1 (router) | block re-reads, weak-page check, single-block fetch | `R/extra/peb_md5_*`, `mtd17_peb176_now.bin` |
| strings (Python regex equivalent) | **USED** | Python 3.14.4 | text labels in U-Boot, SBL, QSEE, lede-check, version strings | console |
| md5sum / sha256sum / xxd | **USED** | Git Bash | backup checks, official image SHA256, trailer dump | console |
| Python `fdt` | **USED** | 0.3.3 | live `.dtb` → `.dts` | `R/device_tree.dts` |
| dtc | **USED** 2026-11-29 | 1.6.1 (Docker) | decompiled U-Boot's 20 DTBs; compiled our draft DTS against Linux v6.12 + 101 OpenWrt 25.12 patches (0 errors, 14 warnings; GL-B3000 control 17 warnings) | `R/toolscan/uboot_dtb/`, `recon/toolscan_dtc/` |
| pyelftools | **USED** | 0.33 | ELF headers, imports, .modinfo (ledetools, ledecore.ko, U-Boot) | console |

## 3. Live system inspection (on the router, read-only)
| Tool | Status | What we did |
|---|---|---|
| /proc, /sys, debugfs (`cpuinfo`, `mtd`, `gpio`, `iomem`, `boot_info`, `mhi_q`) | **USED** | hardware, partitions, pins, slot state, modem channels |
| lsmod, swconfig, iptables/ip6tables, netstat, ps, top, ubus, uci, logread, dmesg, brctl | **USED** | drivers, switch, firewall, ports, services |
| AT commands via microcom (queries only) | **USED** | modem versions, MBN, SIM |
| openssl speed | **USED** | CPU crypto benchmark |
| `/proc/net/nf_conntrack` | **USED** 2026-11-29 | outbound connections the router itself makes (3 samples) |

## 4. Network tools
| Tool | Status | Version | What we did | Output |
|---|---|---|---|---|
| Nmap | **USED** 2026-11-29 | 7.93 (Docker) | first full-speed scan (`-p- -T4`) tripped the router's SYN-flood limit (25/s, burst 50) and blocked SSH; stopped. Re-run gently (`--max-rate 15`, `scan_nmap.sh`): TCP top-1000 open = 22, 53, 80 only | `recon/toolscan_nmap/` |
| traceroute / ping (BusyBox, on router) | **USED** 2026-11-29 | 1.30.1 | carrier hides internal hops (8.8.8.8 at hop 1); 10/10 pings, avg 23 ms, max 64 ms | `R/extra/link_quality.txt` |
| ICMP counters (`/proc/net/snmp`) | **USED** 2026-11-29 | — | measured lmonitor ping rate: 10 per minute | console |
| Wireshark | NOT YET | — | conntrack sampling used instead; Wireshark planned for the reset-button test | — |
| curl | **USED** | 8.22.0 | downloads of OpenWrt files, images, packages | `notes/upstream/`, `recon/openwrt_25.12.6_glb3000/` |
| TFTP watcher (`notes/tools/tftp_watch.py`) | **USED** (tested locally) | own | ready for the reset-button test | — |
| TFTP server (tftpd-hpa or Tftpd64) | HARDWARE | — | needed with the UART adapter for the RAM boot | — |

## 4b. Cellular connection and tower study
| Tool | Status | What it does / what we did | Output |
|---|---|---|---|
| Quectel AT queries via microcom (`AT+COPS?`, `AT+QSPN`, `AT+QNWINFO`, `AT+QENG="servingcell"`, `"neighbourcell"`, `AT+QCAINFO`, `AT+QRSRP`, `AT+QSINR`, `AT+CEREG?`, `AT+C5GREG?`, `AT+QNWPREFCFG=…` queries, `AT+CGDCONT?`, `AT+QMAP="WWAN"`) | **USED** 2026-11-29 | operator, cell, bands, CA, signal per antenna, mode lock, APN. Query forms only, no `AT+COPS=?` network scan | `R/extra/cell_survey.txt` (contains cell ID = location hint) |
| 60 s signal log (QENG + QSINR every 10 s) | **USED** 2026-11-29 | stability check | `R/extra/link_quality.txt` |
| Signal logger over SSH (no router files; QENG, QCAINFO, QSINR, QRSRP, ping, byte counters every 30 s) | **USED** 2026-11-29 (2 h run) | longer runs (days) need a cron script on the router — a write, ask first | `R/extra/signal_log_20261129.csv` |
| Extra AT queries (`QNWLOCK`, `rat_acq_order`, `srv_domain`, `roam_pref`, `3gpp_rel`, `nr5g_meas_info`, `QGDCNT`, `QGDNRCNT`, `QTEMP`, `CGPADDR`, `CGACT`, `CFUN`, `CPAS`, `ims`, `usbspeed`, `pcie_gen`, `thermal/limit_rates`) | **USED** 2026-11-29 | locks, measurements, counters, temperature | `R/extra/cell_survey2.txt` |
| NR-ARFCN → MHz and NCI → gNB split (Python) | **USED** 2026-11-29 | 3410.40 MHz / 763.35 MHz; gNB candidates | findings |
| CellMapper / OpenCellID | NOT YET | look up the tower (gNB) location and neighbouring towers from cell ID / PCI / TAC; best done by the owner in a browser (location-sensitive) | — |
| `AT+QENG="neighbourcell"` while idle vs busy, `AT+QNWCFG` queries | NOT YET | more neighbour data (returned empty in SA idle) | — |
| Speed test with `curl` → speed.cloudflare.com (`__down`, `__up`) | **USED** 2026-11-29 | PC: 179–212 down / 25 up Mbit/s; router itself 87–98 (CPU-bound) | `R/extra/speedtest_20261129.txt` |
| iperf 2 (router 2.0.5 server, container 2.1.8 client) | **USED** 2026-11-29 | LAN/WiFi only: 245 (1 stream) / 278 (4 streams) Mbit/s | same file |
| iperf3, Ookla speedtest, librespeed-cli | NOT YET | multi-server and reverse tests; iperf3 not on stock router | — |
| `netsh wlan show interfaces` (Windows) | **USED** 2026-11-29 | PC WiFi: 5 GHz ch 128, 802.11ac, 433/292 Mbit/s, 79–83 % | same file |
| mtr | NOT YET | path/jitter over time (carrier hides hops, limited value) | — |
| tcpdump / Wireshark | NOT YET | packet-level view (e.g. confirm lmonitor ping content); not on stock router | — |
| ModemManager `mmcli`, libqmi `qmicli`, libmbim `mbimcli`, `uqmi`, `umbim`, `sms-tool` | NOT YET (OpenWrt) | standard modem tools once OpenWrt runs (MBIM over MHI) | — |
| QuecManager / Simpleadmin-style web UIs | NOT YET (OpenWrt) | cell info, band lock, signal graphs in a browser | — |
| Quectel QFlash / QFirehose | NOT YET (optional) | modem firmware update to R01A08 / R03A04; separate job with its own risk | — |
| Phone WiFi analyzer app | NOT YET | WiFi channel survey without touching the router | — |
| sasquatch | **USED** 2026-11-29 | lets Unblob extract vendor-modified squashfs | see section 9 |

## 5. Reverse engineering and emulation
| Tool | Status | Why |
|---|---|---|
| Ghidra / Radare2 / Cutter | NOT USING | binary reverse engineering |
| Capstone | **USED** 2026-11-29 | U-Boot handler disassembly (`uboot_disasm.py`) and stock switch driver (`ko_disasm.py`); see section 9 |
| vmlinux-to-elf / rbasefind / angr / cwe_checker / Avatar² | NOT USING | binary reverse engineering |
| QEMU (running vendor programs) | NOT USING | emulating vendor programs to watch their behaviour |

## 6. Hardware and chip-level access
| Tool | Status | Why / when |
|---|---|---|
| 1.8 V / 3.3 V switchable USB-serial adapter + PuTTY / minicom / picocom | HARDWARE | ordered; U-Boot console, RAM boot, slot test |
| flashrom / SNANDer + CH341A or CH347 + SOIC/WSON clip | HARDWARE | direct NOR/NAND read-write; unbrick insurance |
| qualcomm qdl / bkerler edl (EDL 9008) | HARDWARE | needs USB data access to the SoC; last resort |
| JTAGulator / JTAGenum | HARDWARE (optional) | only if UART pads can't be found from photos + multimeter |
| Multimeter | HARDWARE | find UART pins (U-Boot DT says RX = GPIO 20, TX = GPIO 21) |

## 7. Chip-family tools that do not fit
| Tool | Status | Why |
|---|---|---|
| mtkclient, mtk_uartboot | N/A | MediaTek only |
| bcm2-utils | N/A | Broadcom only |

## 8. Build and environment
| Tool | Status | Version |
|---|---|---|
| Docker Desktop + `suncomm-tools` image (`notes/tools/docker/Dockerfile`) | **USED** | engine 29.4.0, Debian bookworm |
| git (sparse clones of Linux v6.12 and OpenWrt 25.12) | **USED** | 2.39 (container), 2.56 (Windows) |
| paramiko | **USED** | 3.5.1 |
| OpenWrt build system | NOT YET | for the first test image |

## 9. Security / software-inventory tools
| Tool | Status | What we did / what it would do |
|---|---|---|
| ssh-audit | **USED** 2026-11-29 | audit of Dropbear algorithms (`recon/toolscan_pro/ssh_audit.txt`) |
| Syft | **USED** 2026-11-29 (1.57.2) | SBOM of stock rootfs |
| Grype | **USED** 2026-11-29 (0.122.1) | CVE match of SBOM (lower bound) |
| cve-bin-tool (Intel) 3.4 | **RUNNING** 2026-11-29 (1st run failed: `gsutil` not on PATH) | version-signature CVE scan of many more binaries |
| Trivy 0.76.2 | **USED** 2026-11-29 — PARTIAL | no vuln scan (OpenWrt unsupported); secret scan clean |
| NVD API 2.0 (`curl` + Python) | **USED** 2026-11-29 | CVE counts for dropbear, dnsmasq, quagga, openvpn, miniupnpd, linux 4.4.60 (`recon/toolscan_pro/nvd_lookup.txt`) |
| sasquatch v4.5.1-6 | **USED** 2026-11-29 | lets Unblob extract the squashfs |
| tar (inside Linux) | **USED** 2026-11-29 | case-preserving archives of both rootfs (Windows NTFS lost 8 case-twin files) |
| Firmwalker | NOT YET | grep extracted fs for keys/passwords/configs (we did this by hand) |
| testssl.sh | N/A now | web UI has no HTTPS listener (443 closed) |
| Nikto / ZAP | NOT YET (optional) | web-UI scanner; aggressive, low value for porting |

## 10. Professional cellular / RF tools (study only, all passive)
| Tool | Status | What it would show | Notes |
|---|---|---|---|
| QCSuper (git 65e1477) | **USED** 2026-11-29 — `--info` + 3-min NR RRC capture via router `nc -l` (BusyBox 1.36) | SCAT not tried |
| tshark 4.0.17 + QCSuper Lua NR RRC dissector | **USED** 2026-11-29 | decoded 144 NR RRC frames |
| QCSuper / SCAT (old row) | superseded | capture the modem's own Qualcomm DIAG signalling (RRC, NAS, cell changes) into Wireshark via GSMTAP | needs the DIAG port: stock has `/dev/mhi_DIAG`; easier under OpenWrt. Reads only your own modem |
| MobileInsight | NOT YET | analysis of DIAG logs (handover, throughput, signalling) | same DIAG source |
| Qualcomm QXDM / QCAT | NOT YET | professional DIAG logging/analysis | licensed Qualcomm tools |
| Quectel QNavigator / QCOM | NOT YET | Windows AT-command GUIs | needs a PC connection to the modem's AT port (not direct here) |
| Network Signal Guru, G-NetTrack, NetMonster, CellMapper app | NOT YET | phone-side cell logging, tower mapping, comparison with the router | Android; NSG needs root + Qualcomm phone |
| CellMapper web / OpenCellID | NOT YET | tower location, sectors, bands for MCC 502 MNC 152 | location-sensitive — for the owner |
| RTL-SDR / HackRF + LTE-Cell-Scanner | NOT YET (optional) | passive scan of cell broadcast channels (receive only) | hardware; low value vs modem's own data |
| iamromulan RM5xx toolkit / modem ADB | NOT USING for now | modifies the modem's own internal Linux | risky; not needed for OpenWrt |

## 11. Professional network / monitoring tools
| Tool | Status | Use |
|---|---|---|
| tshark / Wireshark + tcpdump | NOT YET | packet capture (e.g. confirm lmonitor ping content) — tcpdump not on stock |
| mtr | NOT YET | path + loss over time |
| Kismet / airodump-ng / inSSIDer / phone WiFi analyzer | NOT YET | WiFi channel survey (passive) |
| vnStat, collectd + luci-app-statistics, Prometheus + Grafana | NOT YET (OpenWrt) | long-term traffic/signal graphs |
| masscan | NOT USING | far above the router's 25/s SYN limit |

## 12. Professional hardware lab tools
| Tool | Status | Use |
|---|---|---|
| Logic analyzer (Saleae or cheap 8-ch) + sigrok / PulseView | HARDWARE | decode UART/SPI/I2C (would identify the "ws223" I2C traffic) |
| Bus Pirate / Tigard | HARDWARE | multi-protocol (UART, SPI, I2C) interface |
| XGecu T48 / RT809H | HARDWARE | stronger chip programmers incl. SPI NAND |
| Oscilloscope, hot-air station | HARDWARE | signal checks, chip removal (last resort) |

## 13. Other tools — not used, kept for later (may be useful)
| Tool | Category | Why not now / when it could help |
|---|---|---|
| masscan | fast port scanner | far above the router's 25/s SYN limit; useful only with the limit raised (OpenWrt test bench) |
| ZMap, RustScan | fast port scanners | same reason as masscan |
| hping3, Scapy | packet crafting | test firewall rules precisely; can stress the router |
| ngrep, Zeek, Suricata, ntopng | traffic analysis / IDS | long-term traffic insight after OpenWrt |
| iftop, nethogs, bmon, vnstat | live bandwidth per host/interface | on OpenWrt (packages) |
| ethtool | NIC/PHY details | stock `ethtool` present; use under OpenWrt for switch ports |
| iw, iwinfo, horst, wavemon | WiFi link/survey | after OpenWrt (stock uses QCA `wlanconfig`) |
| LTESniffer, srsRAN, OpenAirInterface | cellular research stacks | NOT USING: decoding other people's traffic or transmitting on licensed bands is not appropriate; listed for completeness |
| Firmadyne / FirmAE | firmware emulation | NOT USING (emulation of vendor binaries) |
| binwalk v3 (Rust) | unpacking | newer than 2.3.3; optional upgrade |
| sasquatch | vendor squashfs | **USED** 2026-11-29 (O2 done) |
| QFIL / QPST | Qualcomm flashing suite (EDL) | last-resort recovery; needs EDL access |
| Quectel QFlash / QFirehose | modem firmware update | optional modem upgrade |
| ADB to modem (Quectel) | modem's internal Linux | NOT USING (modifies the modem) |

## 14. RAM-only toolbox on the stock router (2026-11-29)
| Tool | Version | Status |
|---|---|---|
| BusyBox (static) | 1.36.1 | **USED** — `/tmp/tools/busybox` |
| tcpdump | 4.99.4 | **USED** — lmonitor ping capture |
| socat | 1.8.0.0 | ready |
| ethtool | 6.7 | **USED** |
| iperf3 | 3.17.1 | ready (router-side iperf3 tests) |
| mtr | 0.95 | **USED** — needs `MTR_PACKET=/tmp/tools/mtr-packet`; run from `/tmp/tools` |
| mtd-utils (mtdinfo, ubinfo, nanddump …) | 2.2.0 | **USED** — mtdinfo/ubinfo (read only) |
| i2c-tools | 4.3 | **USED** (`-l` only; no bus present) |
| router_put.py / router_toolbox_install.sh | own | **USED** |

| iwconfig / cfg80211tool / wlanconfig (stock QCA tools) | **USED** 2026-11-29 — WiFi survey (batch B) |
| tcpdump IPv6 RA/DHCPv6 capture | **USED** 2026-11-29 — proves no DHCPv6/PD from carrier |
| /proc/stat CPU sampler (shell) | **USED** 2026-11-29 — 21 % peak at ~180 Mbit/s with NSS |

## 15. Toolbox 2 (RAM only, 2026-11-29)
| Tool | Version | Status |
|---|---|---|
| lspci (pciutils) | 3.12.0 | **USED** — PCIe link speeds |
| iw | 6.9 | **USED** — WiFi caps (SAE) |
| ss (iproute2) | — | **USED** |
| mpstat (sysstat) | — | **USED** |
| ps (procps-ng) | — | **USED** |
| curl + OpenSSL 3.3.7 | 8.14.1 | **USED** — HTTPS from router |
| Python | 3.12.13 | ready |
| htop / iotop-c / lsof | 3.3.0 / — / — | ready |
| flash_otp_info | — | **not available** (KIV K4) |
| router_put.py `--untar` | own | **USED** |

## New tools to try later
(add rows here)
| gpioreg_read.py (python3 mmap /dev/mem, read-only TLMM) | own | **USED** 2026-11-29 (GPIO levels/polarity) |
| devmem (BusyBox) | — | **not available** in either BusyBox → replaced by gpioreg_read.py |
| ARM A32/Thumb-2 immediate scan (Python) | own | **USED** (chip-ID check in rtl8367s_gsw.ko) |
| test_familyd_patches.sh (GNU patch 2.7.6 in Docker) | own | **USED** (family-D patches apply on main) |
| otp_info.py (own, Python ioctl) | NOR/NAND OTP regions | router, toolbox python3 | ran: ENOTSUP on all mtd (stock kernel lacks OTP) | 2026-11-29 |
| cpu_forward_test.sh (own) | router CPU during PC download | PC Git Bash + router /proc/stat | ran: peak 15 % at 165 Mbit/s | 2026-11-29 |
| qcsuper_capture.sh (own) | 2nd NR RRC capture | router busybox nc + PC Docker QCSuper | ran: 45 frames in 2 min | 2026-11-29 |
| otp_info.py / DTB-from-FIT extract (python) | NOR OTP / check images | router / PC | ENOTSUP / both DTBs verified | 2026-11-29 |
| tftpd-hpa in Docker | TFTP for UART day | PC Docker | FAILED (router timeout: replies from random port not forwarded by Docker Desktop) | 2026-11-29 |
| tftp_ro_server.py (own) | TFTP for UART day | PC Docker, port 69 | OK: router fetched 15.8 MB in 50 s, sha256 match | 2026-11-29 |
| bootconfig.sh (OpenWrt main) dry-run | slot switch F2 | Alpine armv7 BusyBox 1.36 ash | OK: byte-identical to prepared file | 2026-11-29 |
| Capstone 5.0.7 + uboot_disasm.py (own) | U-Boot handlers bootipq/ipqgpio/bootrecovery + caller scan | PC python | OK: secure-boot SCM check path, recovery only by console | 2026-11-29 |
| pyelftools + Capstone ko_disasm.py (own) | stock rtl8367s_gsw.ko: init_gsw, dal_rtl8367d ext-port functions | PC python | OK: both ext ports HSGMII 2500 forced; SDS1 regs listed | 2026-11-29 |
| gpio_watch.py (own) | live button/LED press test | router toolbox python3, /dev/mem read-only | OK: LIGHT = GPIO 23, toggles LED blue (5G logo) | 2026-11-29 |
| signal_logger.py (own) | 24 h signal/temperature log, read-only | PC → router SSH every 10 min | running from 2026-11-29 19:03 | 2026-11-29 |
| uart_assistant.py (own, pyserial 3.5) | UART day: auto-catch 1 s autoboot, read-only U-Boot commands, full logging, write blocklist | PC + USB-serial adapter | selftest OK with simulated U-Boot (10 cmds, blocklist) | 2026-11-29 |
| QEMU U-Boot 2023.01 test bench (Docker) | test UART tools without hardware | Docker debian + qemu-system-arm + u-boot-qemu, TCP serial | OK | 2026-11-29 |
| Depthcharge 0.6.0 | U-Boot console automation, read-only memory readers | Linux container + socat PTY (Windows pyserial URL not supported) | inspect OK: md/mm/itest/setexpr/crc32 readers, no deploy/reboot | 2026-11-29 |

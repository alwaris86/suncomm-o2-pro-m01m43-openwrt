# Pre-flash checklist — Suncomm O2 Pro (M01M43) → OpenWrt (kept up to date)

Status: ✅ done · ⏳ in progress · ❌ not done yet · 🔧 needs hardware (UART adapter / programmer) · 👤 needs the owner · 🚫 blocked
Rule: **no OpenWrt install until every item in sections A–F is ✅** (the owner's rule). Each write step needs the owner's explicit yes. Approved test writes so far (2026-11-30): mtd10 0:APPSBLENV (P5, P6, N2, W, N4-auto runs 1–6, U-Boot capture; zeros restored each time, mtd0–15 md5 = backup) and the spare slot mtd16 (N3 + ramtest2 images for runs 1–6; restore = N5). Last live test: N4-auto run 6, 2026-11-30 23:05–23:50.

## A. Backups and recovery material
| # | Item | Status | Evidence / where |
|---|---|---|---|
| A1 | Full flash backup mtd0–17, md5 vs router | ✅ | `recon/suncomm_recon_20261128_221106/mtd_backup/` |
| A2 | Backup re-verified block-by-block twice, bad page repaired | ✅ | `backup_log.txt` REPAIR note, `extra/peb_md5_*` |
| A3 | Copies of `mtd_backup/` in **2 other places** (USB + cloud) | ✅ the owner 2026-11-29: "i have backup mtd_backup". 2026-12-01: PC copy re-verified 21/21 (MD5SUMS.txt; mtd17 = repaired file 3a3304d4…); checker `notes/tools/backup_check/VERIFY_BACKUP.bat`: the owner copy #1 and copy #2 both GOOD 20/20 (2026-12-01; nor_full_4MB.bin not in them - optional, rebuildable from mtd0-15) → **A3 DONE** | The owner |
| A4 | Official signed stock image 3.4.2 (matches active slot) | ✅ | `M01M43-3.4.2-241121-162157-sysupgrade.bin` |
| A5 | ART (WiFi calibration) and ledeinfo (MAC/identity) kept separately | ✅ | `mtd13_0_ART.bin`, `mtd14_ledeinfo.bin` |
| A6 | Tailscale + ZeroTier identities, live configs | ✅ current identity backed up 2026-11-30 16:25 (2758 B, md5 7178aaee… = router /overlay copy; private, git-ignored) | `recon/tailscale_state_20261130/` (current), `live_config/tailscale_backup/` (old), `zerotier_backup/` (secrets) |
| A7 | Written stock-restore procedure (4 levels: slot switch, NAND restore, signed image, NOR programmer) | ✅ proven live without UART (2026-12-01): slot switch both ways (C10), U-Boot env fallback (install rehearsals v1+v2), N5 restore ×7; UART/TFTP levels remain optional extras — recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md | `openwrt-port/RESTORE_STOCK.md` **2026-11-29 test: stock sysupgrade -T → signature OK but platform check refuses the same 3.4.2 → Level 3 not usable for identical version; use Level 2. Never run sysupgrade -T on stock (can reboot).** |
| A9 | Full 4 MB NOR image for a programmer, assembled from the backup | ✅ | `recon/flash_images/nor_full_4MB.bin` (sha256 f6490584…; 0x3b0000–end = 0xFF — **confirmed by U-Boot read 2026-11-30**: real tail is 100 % 0xFF, `recon/ubcapture/`) |
| A8 | Unbrick insurance for NOR boot chain — SPI programmer + clip | 🔧 optional (not needed for the proven install method; extra insurance only) | **NOR = GD25LQ32 = 1.8 V chip: CH341A needs a 1.8 V adapter (plain 3.3 V can damage it)**; guide `tools/hardware_to_buy.md` |

## B. Hardware access
| # | Item | Status | Evidence / where |
|---|---|---|---|
| B1 | USB-serial adapter (never 5 V) | 🔧 optional (cable-free method proven: test runs + install rehearsals ran without UART) | **must support 1.8 V and 3.3 V** (UART bank voltage unknown; NOR is 1.8 V) — measure J45 TX first; `tools/hardware_to_buy.md` |
| B2 | UART pads found on PCB | ✅ likely: **J45** 3-pin through-hole header near SoC (square pad = pin 1) — confirm pinout with multimeter (GND/TX ~3.3 V/RX) before connecting | photos 173806/173812/173819; pin-order procedure `openwrt-port/final-image/uart_j45.md` (no public pinout; sibling AlwayLink M01K43 = 3.3 V 115200 TX/RX/GND) |
| B3 | Serial terminal settings + wiring + logging plan | ✅ written | `tools/uart_day.md` |
| B4 | TFTP server on PC | ✅ tested 2026-11-29 | own read-only server `tools/tftp_ro_server.py` in Docker (standard tftpd fails behind Docker Desktop). Router `busybox tftp` fetched the 15.8 MB .itb over WiFi in 50 s, sha256 matches; local test: fallback found by name, 512-byte blocks without options OK, missing file → error 1. Steps in `tools/uart_day.md` §2 |
| B5 | PC connected to a LAN port by cable | 🔧 optional (all router work runs over Wi-Fi/Tailscale; a USB-Ethernet adapter is only needed for TFTP recovery) | — (day checklist: `tools/uart_day.md` §0) |
| B6 | PCB photos | ✅ 20 photos (photos/): switch RTL8367SC, NAND GD5F1GQ5REYIG, WAN transformer MC-Tech NT24301S, UART J45; 2.5G PHY under thermal pad near crystal X2 (marking hidden) | findings "PCB photos" |

## C. Boot-chain facts
| # | Item | Status | Evidence / where |
|---|---|---|---|
| C1 | Secure boot fuse off | ✅ | qfprom `authenticate = 0`; U-Boot `bootipq` asks TZ `SCM_SVC_FUSE/QFPROM_IS_AUTHENTICATE` and only uses the signed path if it returns 1 (disassembly 2026-11-29) |
| C2 | U-Boot config name `config@mp03.5-c1` = OpenWrt GL-B3000/AX830 | ✅ | FIT parse, U-Boot DT dtb_11 |
| C3 | U-Boot can boot an **ARM64** FIT | ✅ live (N4-auto runs 2–6, 2026-11-30: 32-bit U-Boot → TZ monitor → arm64 OpenWrt 6.18.64 boots from the spare slot every time) | our APPSBL contains "Jumping to AARCH64 kernel via monitor" = QSDK 64-bit handoff through TrustZone; live: `recon/ramtest2/run6/tar/n4/checkpoints.txt`, `recon/ramtest2/run3/nor_summary.txt` |
| C4 | Unpack limit ≥ kernel size (main build: 24.7 MB unpacked, gzip) | ✅ source / ✅ live (ramtest2 kernel unpacked and ran, runs 2–6) | QSDK 11.5 `CONFIG_SYS_BOOTM_LEN 0x4000000` (64 MB); gzip on in non-TINY build, our APPSBL = full build (see D14) |
| C5 | Load addresses OK (kernel 0x41000000, FIT at 0x44000000, no overlap) | ✅ | measured |
| C6 | Key stop at `bootdelay=1`, `tftpboot`/`bootm` allowed | ✅ binary + ✅ live `bootdelay=1` (U-Boot env export) / 🔧 optional: key stop itself needs UART — not needed: U-Boot is controlled through its env (proven 30+ boots) | `recon/research_refs/appsbl_strings.txt`, `recon/ubcapture/uboot_env_export.txt` |
| C7 | Slot fallback after failed boot | ✅ answered from binary: **no automatic fallback** — U-Boot has no bootcount/altbootcmd/bootlimit; slot chosen only from BOOTCONFIG primaryboot (rootfsname=rootfs/rootfs_1 + swapped mtdparts). A failed OpenWrt boot = UART needed to switch back (rule: no flash without working UART) | findings "U-Boot has no automatic slot fallback"; live `env export` 2026-11-30 also has no bootcount/altbootcmd (`recon/ubcapture/uboot_env_export.txt`) |
| C8 | Recovery trigger | ✅ solved by disassembly: `bootrecovery` (TFTP `lede-firmware.bin` from 192.168.2.88, then flashes u-boot + ubi) runs **only when typed on the UART console**; no button or automatic path calls it (only caller = its command handler). Reset-button watch test not needed. **Never type `bootrecovery`** (it rewrites U-Boot) | `recon/research_refs/uboot_recovery_callers.txt` |
| C9 | Slot rule: OpenWrt in "rootfs" @0x80000 (slot A) + primaryboot 0; U-Boot does not rename our partitions | ✅ by source + DT | QSDK `cmd_bootqca.c`, `fdt_fixup.c`; final check on boot 🔧 |
| C10 | BOOTCONFIG write procedure (primaryboot 1→0) designed | ✅ design + ✅ **rehearsal live 2026-12-01** (3.4.2 → 1.5.2 → 3.4.2 unattended; both copies read back) — recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md §C10 | `openwrt-port/BOOTCONFIG_SWITCH.md`; prepared file `recon/bootconfig/bootconfig_primaryboot0.bin` (byte 0x80 only); rehearsal 3.4.2 ↔ 1.5.2 needs the owner 👤 |

## D. OpenWrt image and device tree
| # | Item | Status | Evidence / where |
|---|---|---|---|
| D0 | OpenWrt branch = **main** (kernel 6.18). 25.12 (kernel 6.12) lacks the rtl8365mb SGMII/HSGMII backports the RTL8367S CPU port needs; build on 25.12 stopped 2026-11-29 | ✅ decided | `upstream-main/`, patches 942-xx / 943-01/02 |
| D1 | DTS draft compiles (0 errors) | ✅ | **draft 3** (AX55-style gmac1 → uniphy0 → switch@1d) vs main + v6.18: 0 errors / 6 warnings (AX55 control 6) |
| D2 | Board files (mk, 02_network, caldata, platform.sh) | ✅ | `notes/openwrt-port/`; inserts dry-run tested on main copies (02_network first `case`; platform.sh before `liteon,wpx8324)`) |
| D3 | WiFi board data board-2 (IPQ5018 + QCN6122) | ✅ | `recon/bdf/out/` |
| D4 | Full image build (initramfs `.itb` + sysupgrade) | ✅ build 5 (images/, 5bdbfae2…) + RAM-test (images_ramtest/, 769b2f25…) + final-test (images_final_test/, SHA256SUMS 2026-11-30 15:49: itb dabab2b6…) | `recon/openwrt_build_main/images/` + SHA256SUMS (build 5 itb 27.6 MB, sha 5bdbfae2…); contents verified on build 2 (itb 24.2 MB, sha 22978a54…): rtl8365mb 0x6642, modem patch 952, tailscale 1.104.6 + kmod-tun, luci-proto-mbim, 10-suncomm-ttl.nft, both BDFs. Build 1 kept in `images_build1/` |
| D8 | Switch reset GPIO (history: 2026-11-29 registers → GPIO 39 out HIGH, GPIO 33 input pulled high; guess was 33). **Live answer 2026-11-30 (E3b, run 6): GPIO 39 resets the switch** (marker cleared), GPIO 33 does not; GPIO 39 is also the WAN-PHY reset on mdio@90000 (shared line) | ✅ answered live (run 6 marker test) + ✅ in DTS (`reset-gpios = <&tlmm 39 GPIO_ACTIVE_LOW>`) + ✅ validated (run 8: switch found, DSA ports up) | `recon/ramtest2/run6/tar/n4/e3b_reset.txt`, `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md` (run 6) |
| D11 | **Switch = RTL8367S-VB family D (0x6642)** — mainline rejects it; family-D patches 950/951 (kuncy7 fork, EX511 v2-tested at 1G) apply cleanly on main and are in the build. **Live (run 4): our chip = id 0x6642 revision 0x0050** (table knew 0x0010) → patch **955** (match by id) → runs 5–6 "found an RTL8367S-VB switch" | ✅ facts / ✅ build / ✅ live (patch 955) | findings "Switch chip is RTL8367S-VB"; `patches-family-d/`, `patches-switch-ver/`; `recon/ramtest2/run5/tar/n4/dmesg_full.txt` |
| D12 | Fallback DTS ready: CPU link 1G SGMII + uniphy 25 MHz (if 2.5G HSGMII fails) | ✅ file / ✅ image | `dts/ipq5018-suncomm-o2.fallback-1g-sgmii.dts` |
| D13 | No `ethernet0` alias (avoid U-Boot fake MAC 00:11:22:33:44:55); `bootargs-append` used | ✅ | DTS |
| D14 | Stock U-Boot can load it: BOOTM_LEN 64 MB (QSDK 11.5 ipq5018.h) ≥ 33.2 MB unpacked kernel (build 2); gzip present (full non-TINY build: bootz/GUNZIP strings in APPSBL); RAM: kernel 0x41000000–~0x42FA5000, file 0x44000000–~0x45712000, no overlap. AArch64 FIT boot from this U-Boot proven live (N4-auto runs 2–6) | ✅ source / ✅ live | `recon/research_refs/`, `recon/ramtest2/run6/tar/n4/checkpoints.txt` |
| D15 | Modem PCI-ID patch 952 (17cb:0308 sub 17cb:5201 → Quectel RM5xx profile, data channel IP_HW0_MBIM); without it build 1 had no PCIe data path for MBIM | ✅ patch / ✅ build 2 (entry present in compiled tree) | `openwrt-port/patches-modem/`, findings "Modem driver profile" |
| D16 | **WAN socket = switch extint 1 (port 7), HSGMII 2.5G on SerDes 1** (**PHY = RTL8221B-VB-CG, ID 0x001cc849**; stock Linux saw it at mdio@90000 addr 0, stock driver uses 6. **OpenWrt mdio scan (runs 5–6): ID answers at 0x00 and 0x06 → address 6; 0x00 = RTL8221B broadcast address**). Patches 953/954 in the build; DTS port@7 "wan" fixed-link 2500; 02_network lan1 lan2 wan. Interim if it fails: ASUS on LAN1/LAN2 (the owner OK) | ✅ live (runs 13–24b, 2026-12-01/02): RTL8221B-VB-CG at mdio1 addr 6, Linux PHY driver via DTS, 2500/full with the ASUS RT-AX86U 2.5G port (1000 on its 1G port); headerless CPU port (patch 956) → ASUS DHCP lease from OpenWrt | findings "R9: WAN driver patch 953"; `recon/ramtest2/run6/tar/n4/p7_wan.txt` |
| D9 | GPIO polarity check vs hardware: buttons 38/29/23 active-low ✅, modem PERST 18 active-low ✅, all 8 LEDs on=high ✅ (kernel state = pin level); LIGHT button = GPIO 23, logo LED = status-blue/GPIO 40 (the owner test ✅); front panel given (MESH btn, power, WiFi, 4G, 5G LEDs; blue = good, orange = weak) — LED mapping ✅ confirmed by eye + registers (5G 24/28, 4G 46/45, WiFi 30/31, logo 40/44) | ✅ LEDs (the owner + registers), all three buttons active-low proven by live presses on OpenWrt (run 12c) + idle levels (run 9); modem PERST 18, power 27 proven (runs 6–12) | same file Buttons (stock DT + rc.button): 38 = side Reset (KEY_RESTART), 29 = front MESH (stock "wps" -> mesh pairing; KEY_WPS_BUTTON, harmless on OpenWrt: wpad-basic has no WPS), 23 = LIGHT (BTN_0) - draft DTS already matches ✅ |
| D10 | `ws223` = Suncomm anti-clone "encrypt" chip (bit-banged I2C GPIO 25/26); only the stock kernel uses it — not U-Boot/NOR/userland → **not a flash blocker** | ✅ | `recon/router_tools/ws223_driver_20261129.txt`, stock kernel strings |
| D5 | UBI parameters: 128k block, 2048 page, VID header 2048 | ✅ | mtdinfo |
| D6 | Image fits slot (≤ ~58 MB) | ✅ | build 2: factory.ubi 25.4 MB, sysupgrade 24.3 MB |
| D7 | Tailscale in image (kernel tun) | ✅ build 2 (tailscale 1.104.6, kmod-tun); identity restore = F5 | manifest |

## E. RAM-boot verification (initramfs via UART, or NAND one-shot N4 — no write to the active slot/boot chain)
| # | Check | Status |
|---|---|---|
| E1 | Kernel boots, console works | ✅ kernel boots from RAM (runs 1–11) **and from flash** (install rehearsals v1+v2); boot log saved to flash every run (replaces the serial console) |
| E2 | NOR + NAND partitions as expected; `rootfs` = slot A @0x80000 | ✅ offline (all 18 DTS partitions = stock /proc/mtd offsets/sizes) + ✅ live (run 3: 18/18 partitions with designed names/offsets/flags; NAND + NOR drivers probe) — `recon/ramtest2/run3/nor_summary.txt` |
| E3 | Realtek switch probes: dmesg "found an RTL8367S-VB" (chip id **0x6642 / ver 0x0050** on this unit → patch 955), MDIO addr 29; CPU link 2500base-x passes traffic (ping, iperf3, no CRC errors) — else boot the 1G fallback image | ✅ live: switch found, CPU port 2.5G, DSA ports + br-lan (runs 5–11). **Correction (runs 18–22):** the run 9b "12/12 frames" were switch counters only — the RTL8367S-VB hands frames to the CPU without the Realtek tag, so DSA dropped them. ✅ fixed: headerless CPU port (patch 956) → ASUS DHCP lease over the WAN socket + LAN loopback frames reach the host (run 24b) |
| E3b | Switch reset line: marker test (write switch reg 0x12C2, pulse GPIO 33, then 39, see which clears it) → put the right one in DTS (`GPIO_ACTIVE_LOW`) | ✅ live (run 6): GPIO 39 = switch reset + ✅ in DTS + ✅ validated (run 8) |
| E3c | MAC on lan ports / br-lan = 58:48:xx:xx:xx:xx (not 00:11:22:33:44:55) | ✅ offline (no ethernet0 alias; macaddr@18 in ledeinfo) + ✅ live (run 3: eth0 has the ledeinfo base MAC 58:48:xx:xx:xx:xx) — `recon/ramtest2/run3/nor_summary.txt` |
| E4 | Sockets: 3 RJ45. **LAN1 = switch port 1, LAN2 = port 0** (cable test 2026-11-29, DTS updated); ports 2–4 no socket; WAN = ext port 7 via patch 953. On RAM boot: both LAN sockets and WAN link + pass traffic | ✅ mapping / ✅ live: WAN socket passes traffic (ASUS lease, run 24b); LAN1/LAN2 link 1000/full (run 12) and LAN frames reach the host in PHY loopback with the headerless CPU port (run 24b) / 🔧 post-flash: real device on LAN1/LAN2 |
| E5 | MACs correct (base 58:48:xx:xx:xx:xx, WiFi +1/+2) | ✅ offline + ✅ live: eth0 = base (run 3), 5 GHz AP = base +2 (run 6), **2.4 GHz AP = base +1 (run 8f)** |
| E6 | Modem on PCIe binds **quectel-rm5xx** profile (patch 952; dmesg `mhi-pci-generic … quectel-rm5xx`), `/dev/wwan0mbim0` + MBIM data session, APN `yes`, 5G SA. Fallback: USB QMI (qmi_wwan/uqmi) | ✅ live (run 6): after **GPIO 27 modem-power fix** (run 5 finding: modem unpowered) PCIe link up `17cb:0308`, `MHI PCI device found: quectel-rm5xx`, wwan0mbim0 + wwan0at0 + wwan0qcdm0; ModemManager simple-connect APN `yes` rc=0 → wwan0 IPv4 /30 + IPv6 /64, ping 1.1.1.1 OK; disconnect OK — `recon/ramtest2/run6/tar/n4/run6_summary.txt`, `e6_modem.txt` (addresses only in private files). Stock facts: USB = 4 serial ports only, data over PCIe |
| E6b | ModemManager on this modem (17cb:0308/5201): `mmcli -L` lists ONE modem (not PCIe + USB twice); plugin quectel/generic; `--set-allowed-modes=5g` accepted over MBIM; `--signal-get` after `--signal-setup=10` | ✅ live: one modem object (run 6); `proto modemmanager` with `allowedmode 5g` keeps "allowed: 5g" before/after (runs 9–10); signal-get works (runs 6–8f) |
| E7 | WiFi 2.4 + 5 GHz up with caldata (no "calibration failed"), correct power/country | ✅ live: both radios, no CAL error; **2.4 GHz AP up with `wifi24-late` (run 8f)**; tx power = stock (27 / 24 dBm, T10) |
| E7b | 5 GHz DFS works on QCN6122 (stock uses **ch 128 / 5.640 GHz, 160 MHz, 24 dBm**; 2.4 GHz ch 6 → ch 1 since 2026-11-29, 27 dBm) — radar CAC passes, else fall back to ch 36–48 | ✅ live (run 6): DFS-CAC-START ch 128 → **CAC-COMPLETED success=1** after 60 s, AP phy1-ap0 ENABLED at 5640 MHz HE80 (HE160 not tried) — `recon/ramtest2/run6/tar/n4/e7_wifi.txt` |
| E7c | On OpenWrt: `iw dev phy1-ap0 survey dump` + `iw dev … scan` (allowed there) → neighbour networks and channel busy time. Stock cannot provide them: qcawifi has no survey, and apstats channel utilisation is DISABLED. Pick the 5 GHz channel from this data | ✅ live (runs 9/9b): 5 GHz 20 networks / 7 channels, 2.4 GHz 22 networks (`iw … scan ap-force`) |
| E8 | LEDs/buttons: LIGHT (23→BTN_0) toggles logo, WiFi stays on; Reset (38) short = reboot, ≥5 s = factory reset (harmless on RAM boot); MESH (29) logread shows "wps"; LED sysfs names blue/yellow:wan-5, :wan-4, :wlan, blue/red:status | ✅ live (run 12c, the owner): MESH → `wps`, Reset (short) → `reset` (log only), LIGHT → `BTN_0`, two presses each logged; logo light blue → off → blue; LEDs heartbeat/logo seen in earlier runs |
| E9 | Temperature stable, no throttling issues | ✅ live (run 6, OpenWrt): 60 s full load on both cores → **max 64 °C**, CPU stays 1008 MHz, no throttling (cpu trips 100/120 °C) — `recon/ramtest2/run6/tar/n4/e9_thermal.txt`. Stock reference: max 67 °C |
| E10 | Speed vs stock baseline (≈165–180 Mbit/s; stock CPU peak 15–21 % with NSS). OpenWrt has no NSS offload → watch `mpstat` | ✅ measured (run 10, same method as stock): OpenWrt 76–82 Mbit/s CPU 61 % vs stock 96–100 Mbit/s CPU 55 % → ~20 % gap tracked as T14 (tuning); software flow offloading works on wwan0 (run 9c) |
| E11 | IPv6 for LAN devices - order: **1. carrier /64 on LAN** (`lan.ip6assign 64`, odhcpd server; MM/umbim protos publish the /64 as prefix) → 2. relay → 3. NAT66 (with MM needs `sourcefilter 0`). Check client routes + ping6 + ipv6.google.com. Details `openwrt-port/final-image/ipv6.md` | ✅ live (runs 9–9c): carrier /64 on br-lan (method 1), LAN client gets prefix + default route by RA, forwarded hop limit 64 / ✅ **final NSS image 2026-12-08 (check b):** LAN device gets a public 2402:… /64 address by SLAAC, uses it as source, ping6 + ipv6.google.com OK, no NAT66 (recon/checkb1/v6detail_1.txt) / 👤 a real phone (the owner) |
| E11b | TTL rule active on the modem netdev: `nft list chain inet fw4 suncomm_ttl`; check the real modem netdev name (wwan0?) and adjust `oifname` if different; tcpdump on the modem link shows TTL 64 / HL 64 for LAN-client traffic | ✅ live (runs 9 + 9c): forwarded TCP leaves wwan0 with TTL 64 (IPv4) and hop limit 64 (IPv6) although the client sent 100; ICMP excluded like stock |
| E12 | `sysupgrade -T` image check passes | ✅ offline (fwtool metadata suncomm,o2) / ⏳ live `sysupgrade -T` on installed OpenWrt (post-flash test 20; never on stock) |

## F. Install procedure — design v2 "env boot" (BOOTCONFIG never written; rehearsed live 2026-12-01)
| # | Step | Status |
|---|---|---|
| F1 | From stock 3.4.2: write the final squashfs factory UBI into slot A (physical 0x80000) with guards + read-back | ✅ **rehearsed** (install rehearsals v1+v2: guarded `ubiformat /dev/mtd16`, kernel read-back = build) / ⏳ real install (final image) |
| F2 | Write the start-up setting `env_install_v2` to 0:APPSBLENV (the only NOR write; BOOTCONFIG stays primaryboot 1 = stock) | ✅ **rehearsed** (v2: env written + read back; counter, modem power, slot-A load, fallback all worked) / ⏳ real install |
| F3 | Reboot: OpenWrt starts from flash, confirms the boot; stock 3.4.2 untouched in slot B | ✅ **rehearsed** (v2: 4 starts from flash, modem found, overlay persists, `fw_setenv fb_count 0` confirmation works) / ✅ **final image in place 2026-12-08 13:10 (check b):** started from flash, boot confirmed (fb_count 1 → 0), Tailscale reaches it remotely / ⏳ owner's keep decision (notes/openwrt-port/REAL_INSTALL_PLAN.md) |
| F4 | Rollback: automatic after 3 unconfirmed starts or a damaged env (bootipq = stock); manual from OpenWrt: `fw_setenv fb_fell yes` + reboot | ✅ **proven live** (v1: BOOTCONFIG fallback; v2: env fallback to stock after 3 unconfirmed starts, no boot-table write) |
| F5 | Restore settings (Wi-Fi, Tailscale state, IPv6 method 1, TTL, flow offloading, 5G-only via `allowedmode 5g`) | ✅ **live 2026-12-08 (final image, check b):** Wi-Fi names/password, Tailscale identity (same node suncomm-o2, 192.168.100.0/24), IPv6 method 1, TTL rule, flow offloading 0 (NSS), 5G-only, ASUS .73 — feature check 45 PASS (recon/checkb1/featurecheck_1.txt) |
| F6 | After the install (the owner's yes): put the "Start OpenWrt" button on Suncomm (`python notes/tools/install_stock_switch.py --yes`, records the installed kernel fingerprint), then test both buttons once (OpenWrt → Suncomm → OpenWrt) | ⏳ prepared + tested on the PC (notes/openwrt-port/FIRMWARE_SWITCH.md) |
| F7 | Before the first public release: rehearse an update with **sysupgrade** on the installed OpenWrt (slot A only; Suncomm slot B + U-Boot settings unchanged afterwards; settings kept) | ✅ **PASS 2026-12-13 21:46–21:53** (owner yes): live OpenWrt (private p12d) → clean public image c1b0aba4 with `sysupgrade` keep-settings; boot confirmed (fb_count 0 at 5 min), settings + Tailscale identity kept, 17 flash areas outside slot A md5-identical before/after, selftest 21 PASS / 3 WARN / 0 FAIL. Fixes found first: first-start scripts made update-safe (marker /etc/suncomm/installed, keep.d/suncomm) |

## H. Settings to carry over (collect from stock before flashing; secrets stay local)
| # | Item | Status | Source |
|---|---|---|---|
| H1 | Wi-Fi SSIDs, passwords, security, channels (2.4 ch 1 HE20 since 2026-11-29 stock change B; 5 GHz ch 128 HE160) | ✅ captured | `live_config/wireless` (secret) |
| H2 | LAN IP 192.168.100.1/24, DHCP pool 10–249 (limit 240), lease 12 h, static leases | ✅ captured | `live_config/dhcp`, `network` |
| H3 | Guest network 192.168.101.1/24 (br-guest, eth1.6) | ✅ captured | `network` |
| H4 | APN `yes` (IPv4v6), auth none; IMS `ims`, `sos` contexts | ✅ captured | `AT+CGDCONT?` |
| H5 | Modem preferences stored **inside the modem** (survive the router flash): NR5G only, nr5g_band 28:78, nsa off | ✅ captured | `cell_survey*.txt` |
| H6 | DMZ 192.168.100.73: **The owner 2026-11-29: not used → drop** (do not carry over to OpenWrt; stock left unchanged) | ✅ decided | `live_config/firewall` |
| H7 | TTL/HL mangling: **The owner 2026-11-29: KEEP (hide tethering)**. Stock live rule: mangle POSTROUTING `-o rmnet_mhi0.1 ! -p icmp -j TTL --ttl-set 64`; uci `valv6 64` configured but **not applied** on stock (no ip6tables rule). OpenWrt: `files/etc/nftables.d/10-suncomm-ttl.nft` (oifname wwan*, IPv4 TTL 64 except ICMP, IPv6 hop limit 64 except ICMPv6 so neighbour discovery keeps 255); nft 1.1.6 syntax + kernel load checked; **live run 6: chain loaded, wwan0 matches** | ✅ decided / ✅ in build 2 / ✅ live (E11b) | `live_config/ttl`, router `iptables -t mangle -S` |
| H8 | Time zone Asia/Kuala_Lumpur, NTP servers | ✅ captured | `live_config/system` |
| H9 | Root/admin password (new strong one for OpenWrt) | ✅ decided 2026-12-01 (the owner): temporary `admin` in the final image (LAN/Wi-Fi only; firewall blocks WAN) — **change after install** (post-flash test 23, selftest warns while it is the default) | — (day checklist: `tools/uart_day.md` §0) |
| H10 | Tailscale node identity (restore `tailscaled.state` to keep the node) | ✅ current identity backed up 2026-11-30 16:25 (2758 B, md5 7178aaee… = router /overlay copy; private, git-ignored) | `recon/tailscale_state_20261130/tailscaled.state` |
| H11 | List of LAN devices / static IPs | ✅ captured 2026-11-29 (`recon/live_config_20261129/lan_devices.txt`, private): **no static leases on stock**; ASUS router fc:34:xx:xx:xx:xx = 192.168.100.73 by DHCP. Plan: OpenWrt static lease ASUS → .73 (keeps anything that points to it). Re-export leases on the day (list was reset by the 18:15 reboot) | The owner: add any device she wants fixed |
| H12 | The owner's final-image features → `openwrt-port/final-image/features.config` (≈ +6 MB, names verified in main feeds; collectd-mod-iwinfo instead of -wireless) | ✅ prepared **Final-image TEST build OK 2026-11-30: all feature packages present, sysupgrade 29.2 MB** |

## I. Modem and radio facts to preserve / check after flash
| # | Item | Status |
|---|---|---|
| I1 | Modem firmware RM520NGLAAR01A06M4G unchanged (do not update in the same session) | ✅ rule |
| I2 | SIM slot 1, SIM READY, MBN ROW_Commercial | ✅ captured |
| I3 | After flash: same cell (gNB 1702561, PCI 364), RSRP ≈ −102 dBm, SINR ≈ 16 dB, n78 + n28 CA | ❌ |
| I4 | IMEI/ICCID never posted publicly (stay in local notes) | ✅ rule |
| I5 | Wi-Fi country code (MY) and power limits | ✅ live: country MY on both radios; **OpenWrt tx power = stock** (2.4 GHz 27 dBm, 5 GHz 24 dBm; T10, run 8d + stock `iwconfig`) | `recon/live_config_20261129/wifi_country_power.txt`, `recon/research_refs/wireless-regdb_db.txt` |

## J. Image and tool verification (on the day)
| # | Item | Status |
|---|---|---|
| J1 | Image files built from a recorded OpenWrt commit; sha256 recorded | ✅ | `recon/openwrt_build_main/build.log` (commit line), `images/SHA256SUMS`, `images_fallback1g/SHA256SUMS` |
| J2 | Image re-checked on the router with `sha256sum` before writing (curl/OpenSSL 3 toolbox works) | ✅ tested 2026-11-30: 29.4 MB .itb to /tmp over Tailscale, sha256 matches, deleted |
| J3 | `sysupgrade -T` (test) passes in the RAM-booted OpenWrt | ✅ offline image structure + metadata / ⏳ live `sysupgrade -T` on installed OpenWrt (post-flash test 20) |
| J4 | Second copy of the initramfs `.itb` for recovery | ✅ `%USERPROFILE%/Documents/suncomm_rescue_kit/` (main + 1G fallback .itb, stock signed image, BOOTCONFIG files, guides, TFTP server, KIT_SHA256SUMS) — holds build 5 + ramboot_no_uart/ (P-method); add env_once_test.bin, env_nand_ramtest.bin, ramtest.ubi, mtd16_rootfs_1.bin (N5) and the current plan/RESTORE files |
| J5 | Stock 3.4.2 signed image + full mtd backup reachable offline | ✅ stock image in rescue kit on C: + project on F:; mtd backup on F: + the owner's copies (A3) — no internet needed |

## K. Environment and people on the day
| # | Item | Status |
|---|---|---|
| K1 | Stable power during the ~15 min install (no planned outage) | 👤 the owner (install day) |
| K2 | The owner present for every write; Claude explains each command first | ✅ rule in force (every router write explained + approved; done this way for all tests) |
| K3 | Time window ~1 h; home internet down for ~15 min | 👤 the owner (install day) |
| K4 | PC connection to the router | ✅ not needed for design v2 (install runs over Wi-Fi/Tailscale like all rehearsals) |
| K5 | Phone hotspot or other internet available (to read docs if the router is down) | 👤 the owner (install day) |

## L. Abort / rollback criteria (stop and go back to stock if any happens) — rules, built into the method
| # | Trigger | Status |
|---|---|---|
| L1 | Image check fails on the PC (hashes, partitions, DTB flags, FIT config) | ✅ rule in force — nothing is written (`check_irehearsal_image.sh`-style check before every write) |
| L2 | Any guard fails or a read-back md5 differs | ✅ rule in force — scripts stop before writing / restore that partition; proven in every run |
| L3 | OpenWrt from flash does not confirm its start (crash, hang, wrong config) | ✅ automatic — U-Boot env falls back to stock after 3 starts; watchdog turns hangs into restarts (proven, install rehearsals v1+v2) |
| L4 | Env damaged (bad CRC) | ✅ automatic — U-Boot defaults = `bootipq` = stock (BOOTCONFIG untouched) |
| L5 | Unexpected NOR change | ✅ rule in force — mtd0–15 md5 compared with the backup after every NOR write (16/16 each time); last resort: SPI programmer + `nor_full_4MB.bin` |

## M. After the flash (configuration, from `enhancements.md`)
| # | Item |
|---|---|
| M1 | Modem WAN: proto modemmanager (final image) **with `option allowedmode '5g'`** (empty → MM sets "any" and could undo the 5G-only lock; modemmanager.sh 678-679) + `signalrate 10`; umbim/uqmi kept as rescue path; APN `yes` |
| M2 | IPv6: method 1 = carrier /64 on LAN (`lan.ip6assign 64`, odhcpd server); relay 2nd, NAT66 3rd (E11, ipv6.md) |
| M3 | Wi-Fi: WPA2/WPA3 + PMF, same SSIDs; 5 GHz HE160 if DFS stable |
| M4 | Tailscale (kernel tun), restore identity, own firewall zone |
| M5 | SSH: Ed25519 key, no SHA-1; strong root password (replace the temporary `admin`, H9); LuCI over HTTPS |
| M6 | SQM (cake) on the modem link; BBR; conntrack 32k–64k |
| M7 | LED triggers + `openwrt-port/final-image/signal-leds.sh` (stock rule decoded: 5G blue ≥ -89 dBm else orange; 4G = internet up; set 2026-11-29: blue = RSRP ≥ -105 dBm AND SINR ≥ 10 dB, else orange (tested)), buttons |
| M8 | Backups: `sysupgrade -b` config archive kept off-device |
| M9 | Measure: speed/CPU vs stock baseline, temperature, signal |

## G. Never (unless the owner explicitly decides otherwise)
- Write NOR boot chain (SBL1, MIBIB, BOOTCONFIG outside F2, QSEE, DEVCFG, CDT, APPSBL, ART, ledeinfo) — no spare copies. (APPSBLENV = settings only; approved exception with guards, see header.)
- Use stock web upgrade with an OpenWrt image (RSA check will reject it anyway).
- Flash while on battery/unstable power; power off during a write.
- Update modem firmware in the same session as the router flash.

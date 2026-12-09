# Project overview — Suncomm O2 Pro (M01M43) → OpenWrt

Status as of **2026-12-01 ~10:30** (after N4-auto run 8f; status map 87 %, see [../README.md](../README.md)). Sources: [../notes/findings.md](../notes/findings.md),
[../notes/software_ramboot_plan.md](../notes/software_ramboot_plan.md), [../notes/software_checks.md](../notes/software_checks.md),
[../notes/PREFLASH_CHECKLIST.md](../notes/PREFLASH_CHECKLIST.md), `git log`. Evidence audit: [AUDIT.md](AUDIT.md). Methods: [METHODS.md](METHODS.md).

---

# Part 1 — Plain English (for the owner)

### What the device is
The Suncomm O2 Pro is your 5G home router: a SIM card goes in, and it shares the 5G internet over Wi-Fi and
cable. Inside it has a Qualcomm processor, 512 MB of memory, two small memory chips that hold its software,
a network switch chip, a 5G modem card and two Wi-Fi radios.

### The goal
Replace Suncomm's old software (based on OpenWrt from 2015, with an old, fragile Tailscale setup) with
**modern OpenWrt** — the free, open router software — without ever losing the ability to go back to the
original. Rule: **nothing is flashed until every open question has been answered** (your rule).

### What is done
- **Full backup** of both memory chips, checked twice. You also made copies in two other places (not yet checked with a fingerprint — checklist A3).
- **Almost everything about the hardware is known** from the backup, the running router and your photos: which
  chips, which pins, which lights and buttons, which socket is which.
- **OpenWrt for this router is built.** It needed three new driver fixes (for the switch chip and the WAN
  socket) and one for the modem. The software was tested on the PC in emulators: all tests passed.
- **We found a way to test OpenWrt without the cable adapter.** The router's own start-up program
  (U-Boot) reads a small "settings" area. We proved, on the real router, that we can put a temporary
  setting there, that the router always comes back to the normal Suncomm software, and that we can put
  everything back exactly as it was (checked byte for byte against the backup).
- **The test copy of OpenWrt is already sitting in the spare half of the router's memory** (the half that
  held an old 2023 Suncomm version, which is backed up). The normal Suncomm software in the other half
  was not touched and is what runs now.

### Where we are now (2026-11-30, late evening)
**OpenWrt has now run on your real router six times**, each time by itself while nobody was at home, and
each time the router went back to the normal Suncomm software on its own. It writes a short report that we
read back afterwards. What the reports prove:

- **Memory chip (NAND): fixed.** OpenWrt first read the memory with errors. One setting ("error correction
  strength 8") fixed it: OpenWrt now reads what Suncomm wrote, and Suncomm reads what OpenWrt wrote, byte for
  byte. This was the biggest worry for a real install.
- **Network switch: working.** It needed one more small driver fix (our chip is a newer revision). The fast
  2.5 Gbit link inside the router comes up, and the LAN1, LAN2 and WAN ports appear. Not yet tested with a
  cable plugged in (nobody was home).
- **5G modem: working.** OpenWrt first left the modem switched off; one pin (GPIO 27) fixed that. The modem
  connected to your carrier (APN "yes"), got IPv4 and IPv6 addresses, and pings to the internet worked.
  Run 7 measured the download speed: **25 Mbit/s on one connection** (after setting the clock). Run 8
  measures 4 connections at once (stock reaches 160–240 Mbit/s that way).
- **Wi-Fi: 5 GHz works**, including the radar check (DFS) on channel 128. The 2.4 GHz radio starts without
  errors; its test network was not broadcast because OpenWrt switches new Wi-Fi networks off by default.
  Fixed in run 8.
- **Temperature: fine** — at most 64 °C under full load, no slowing down.
- **Reset pin of the switch found** (GPIO 39), now in the device file (run 8 checks it), and the unused ends
  of both memory chips were read: empty.
- The router now runs its normal Suncomm software again. The settings area is back to empty. The OpenWrt
  test copy still sits in the spare half.

### What is next
- **One more test run with you at home** (about 15 minutes): press the three buttons once each, plug a
  cable into LAN1, LAN2 and WAN (on hold until you say so). The 2.4 GHz Wi-Fi and speed checks run
  automatically in run 8.
- **N5:** put the old 2023 Suncomm copy back into the spare half (from the backup) when the tests are done.
- Still open before a real install: a new root password (you choose), and ideally the UART cable adapter and a
  USB-Ethernet adapter for the PC (safety net if a real install ever fails to start).

---

# Part 2 — Technical reference

### Evidence classes used below
| Class | Meaning |
|---|---|
| **PROVEN-LIVE** | Observed on the real router (read-only command, or an approved test with read-back) |
| **PROVEN-OFFLINE** | Proven on the PC: backup analysis, disassembly, emulation (QEMU/containers), compile/build checks |
| **INFERRED** | Strong conclusion from several facts, not directly observed |
| **ASSUMED** | Taken from a similar board or a default; not yet checked for this unit |
| **OPEN** | Unknown; needs the RAM test (N4) or the UART adapter |

`R/` below = `recon/` (local only, not in git).

## 2.1 Hardware

| Part | Value | Class | Evidence |
|---|---|---|---|
| Board | Suncomm O2 Pro, PCB "M01M43 V1.2"; Qualcomm reference `IPQ5018/AP-MP03.5-C1`, compatible `qcom,ipq5018-mp03.5-c1`; U-Boot FIT config `config@mp03.5-c1` | PROVEN-LIVE | `R/suncomm_recon_20261128_221106/recon.txt`, `device_tree.dts`; photos; findings "Phase 1" |
| SoC | Qualcomm IPQ5018 (U18), 2× Cortex-A53 @ 1008 MHz (no scaling seen) | PROVEN-LIVE | findings "Research G" |
| RAM | 512 MB DDR (U2); stock Linux sees ~404 MB (reserved regions) | PROVEN-LIVE | findings "Second audit" (Tailscale section), photos |
| NOR flash (boot) | GigaDevice **GD25LQ32**, 4 MB SPI NOR, **1.8 V** (U15) — mtd0–14 | PROVEN-LIVE (part name, dmesg) / 1.8 V INFERRED (datasheet family; VCC not measured) | findings "Voltage facts", [../notes/tools/hardware_to_buy.md](../notes/tools/hardware_to_buy.md) |
| NAND flash (system) | GigaDevice **GD5F1GQ5REYIG**, 128 MB SPI NAND SLC, 2 KiB page, 128 KiB block, 128 B OOB, 0 bad blocks (U16) — mtd15–17 | PROVEN-LIVE | findings "Phase 1"; photos |
| Switch | Realtek **RTL8367S-VB** (marking RTL8367SC, U808), chip id **0x6642 = "family D"**, revision **0x0050**; mainline rejects it → patches 950/951 + 955 (any revision) | PROVEN-LIVE (chip-id register read by OpenWrt, runs 4–6) + photo | `R/ramtest2/run5/tar/n4/dmesg_full.txt` |
| CPU ↔ switch link | GMAC2 (dp2) → uniphy → switch port 6, HSGMII 2.5G (`switch_mac_mode 0xC` = SGMII_PLUS, forced 2500) | PROVEN-LIVE (stock DT) + PROVEN-OFFLINE (qca-ssdk source) | findings "R6" |
| LAN sockets | LAN1 = switch port 1, LAN2 = port 0 (ports 2–4 have no socket) | PROVEN-LIVE (cable test with the owner) | findings "Socket mapping test" |
| WAN socket | Switch ext. interface 1 = **port 7**, HSGMII 2.5G on SerDes 1 → **RTL8221B-VB-CG** 2.5G PHY (ID 0x001cc849) on `mdio@90000` | PHY ID PROVEN-LIVE (sysfs); port 7 / SerDes 1 INFERRED (stock driver disassembly + MIB counters) | findings "WAN PHY identified", "WAN socket = … port 7" |
| WAN PHY MDIO address | **6** (OpenWrt mdio scan: ID at 0x06 and at 0x00 = RTL8221B broadcast address; stock driver uses 6) | PROVEN-LIVE | `R/ramtest2/run6/tar/n4/p7_wan.txt` |
| Switch reset GPIO | **39** (marker test: GPIO 39 clears the switch, 33 does not); same line resets the WAN PHY on mdio@90000 | PROVEN-LIVE | `R/ramtest2/run6/tar/n4/e3b_reset.txt` |
| Modem | Quectel **RM520N-GL**, fw RM520NGLAAR01A06M4G; PCIe `17cb:0308` sub `17cb:5201`, Gen2 ×1; data over PCIe (`data_interface 1,0`), USB = AT/DIAG only | PROVEN-LIVE | findings "Phase 1", "Helper agent 2" |
| Modem on OpenWrt | Needs **GPIO 27 high** (modem power; stock U-Boot drives it low). Then PCIe link, patch 952 `quectel-rm5xx`, `wwan0mbim0`, ModemManager 1 modem, MBIM data on `wwan0` (IPv4 + IPv6 /64, ping OK) | PROVEN-LIVE (run 6) | `R/ramtest2/run6/tar/n4/run6_summary.txt`, `e6_modem.txt` |
| Wi-Fi 2.4 GHz | IPQ5018 internal radio; caldata ART @0x1000 | PROVEN-LIVE + PROVEN-OFFLINE | findings "ART / WiFi calibration layout", "Offline pre-checks" |
| Wi-Fi 5 GHz | **QCN6122** (Q6 user-PD, owns pcie0); caldata ART @0x4c000 | PROVEN-LIVE + PROVEN-OFFLINE | same |
| Wi-Fi under ath11k | Both radios: q6 firmware + caldata + board-2.bin load without errors; 5 GHz AP on ch 128 HE80 after DFS CAC; 2.4 GHz AP not started yet (disabled in test image) | PROVEN-LIVE (run 6) | `R/ramtest2/run6/tar/n4/e7_wifi.txt` |
| LEDs | 5G 24 blue/28 orange · 4G 46 blue/45 orange · WiFi 30 blue/31 orange · logo 40 blue/44 red · power hard-wired | PROVEN-LIVE (registers + the owner's eyes) | findings "LED mapping confirmed" |
| Buttons | LIGHT GPIO 23 (→ `BTN_0`), MESH GPIO 29 (`KEY_WPS_BUTTON`), Reset GPIO 38 — all active-low | PROVEN-LIVE (23) / INFERRED (29, 38 from stock DT + `rc.button`; not press-tested) | findings "LIGHT button test", "Helper agent" |
| UART console | `ttyMSM0` 115200 8N1, SoC GPIO 20 (RX) / 21 (TX); header **J45** (3-pin, square pad = pin 1) | PROVEN-OFFLINE (U-Boot DT) / J45 pinout **OPEN** | [../notes/openwrt-port/final-image/uart_j45.md](../notes/openwrt-port/final-image/uart_j45.md) |
| UART voltage | 3.3 V expected (sister board), but the IPQ5018 has 1.8 V banks → adapter should do 1.8/3.3 V | ASSUMED | [../notes/tools/hardware_to_buy.md](../notes/tools/hardware_to_buy.md) |
| Other | `ws223` on GPIO 25/26 = Suncomm anti-clone "encrypt" chip (stock kernel only; not a blocker) | PROVEN-OFFLINE | findings "GPIO hardware registers + ws223" |
| Secure boot | Fuse **off** (`qfprom authenticate = 0`); U-Boot `bootipq` takes the unsigned path | PROVEN-LIVE + PROVEN-OFFLINE | checklist C1 |

## 2.2 Partition map (stock Linux view)

NOR = 4 MB SPI NOR, NAND = 128 MB SPI NAND. Sizes/offsets from the DTS (all 18 entries match live
`/proc/mtd`, checklist E2 — **PROVEN-LIVE**).

| mtd | Name | Chip | Offset | Size | Notes |
|---|---|---|---|---|---|
| 0 | 0:SBL1 | NOR | 0x000000 | 0x030000 (192 KB) | Secondary bootloader (signed ARM32 ELF) — **no spare** |
| 1 | 0:MIBIB | NOR | 0x030000 | 0x010000 | Partition table (msm v4, 18 entries) |
| 2 | 0:BOOTCONFIG | NOR | 0x040000 | 0x010000 | Slot table; `rootfs.primaryboot` @0x80 = 1 |
| 3 | 0:BOOTCONFIG1 | NOR | 0x050000 | 0x010000 | Identical copy |
| 4 | 0:QSEE | NOR | 0x060000 | 0x0a0000 | TrustZone (64-bit ELF) |
| 5 | 0:QSEE_1 | NOR | 0x100000 | 0x0a0000 | **empty (all 0x00)** |
| 6 | 0:DEVCFG | NOR | 0x1a0000 | 0x010000 | Device config |
| 7 | 0:DEVCFG_1 | NOR | 0x1b0000 | 0x010000 | **empty** |
| 8 | 0:CDT | NOR | 0x1c0000 | 0x010000 | Config data table (DDR/board) |
| 9 | 0:CDT_1 | NOR | 0x1d0000 | 0x010000 | **empty** |
| 10 | 0:APPSBLENV | NOR | 0x1e0000 | 0x010000 | U-Boot settings; normally all 0x00 (md5 `fcd6bcb5…`) → "bad CRC" → built-in defaults |
| 11 | 0:APPSBL | NOR | 0x1f0000 | 0x0a0000 | U-Boot 2016.01 |
| 12 | 0:APPSBL_1 | NOR | 0x290000 | 0x0a0000 | **empty (all 0xFF)** |
| 13 | 0:ART | NOR | 0x330000 | 0x070000 | **Wi-Fi calibration — cannot be recreated** |
| 14 | ledeinfo | NOR | 0x3a0000 | 0x010000 | **Identity: base MAC @0x18, keys — cannot be recreated** |
| — | (no partition) | NOR | 0x3b0000 | 0x050000 | Not readable from Linux; probably empty |
| 15 | 0:TRAINING | NAND | 0x0000000 | 0x0080000 | |
| 16 | rootfs_1 (spare) | NAND | 0x0080000 | 0x3e00000 | Physical slot A. Was stock 1.5.2 (2023); **now holds the RAM-test UBI** (N3) |
| 17 | rootfs (active) | NAND | 0x3e80000 | 0x3e00000 | Physical slot B: stock 3.4.2, UBI volumes kernel, wifi_fw, bt_fw, ubi_rootfs, rootfs_data (mtd18–22) |
| — | (no partition) | NAND | 0x7c80000 | 0x380000 | Probably bad-block table |

Name swap: because `primaryboot = 1`, U-Boot names the **upper** half `rootfs` and the lower half `rootfs_1`.
Our OpenWrt DTS uses the physical names (`rootfs` @0x80000, `rootfs_1` @0x3e80000) — see
[../notes/openwrt-port/BOOTCONFIG_SWITCH.md](../notes/openwrt-port/BOOTCONFIG_SWITCH.md).

## 2.3 Boot chain

```
Power on
 └─ PBL (ROM) → SBL1 (mtd0)  ─ loads QSEE/TrustZone (mtd4), DEVCFG (mtd6), CDT (mtd8)
                             ─ copies BOOTCONFIG (mtd2/3) into SMEM
     └─ APPSBL = U-Boot 2016.01 QSDK (mtd11; 32-bit Thumb, load 0x4a920000, built 27 Nov 2022)
         ├─ reads env from APPSBLENV (mtd10); all zeros → "bad CRC" → defaults:
         │     bootcmd=bootipq, bootdelay=1, ipaddr 192.168.2.1, serverip 192.168.2.88
         ├─ "Hit any key to stop autoboot" (1 s) — console on UART only
         └─ bootipq:
              ├─ LEDs on (GPIO 24/28/30/40/44/45/46), fdt_high=0x4A400000
              ├─ SCM call QFPROM_IS_AUTHENTICATE → 0 → unsigned path
              ├─ rootfs.primaryboot from SMEM → choose NAND slot (1 → upper half)
              ├─ ubi part fs; ubi read 0x44000000 kernel
              └─ bootm 0x44000000#config@mp03.5-c1
                    stock: 32-bit Linux 4.4.60
                    OpenWrt: AArch64 via "Jumping to AARCH64 kernel via monitor"
```

| Fact | Class | Evidence |
|---|---|---|
| U-Boot reads APPSBLENV; bootargs from it reach Linux | PROVEN-LIVE (P5 marker in `/proc/cmdline`) | software_ramboot_plan "P5"; raw: `R/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §P5 |
| U-Boot can run `test` + `saveenv` and writes only APPSBLENV | PROVEN-LIVE (N2: `rb_armed=done`, mtd0–15 16/16 = backup) | software_ramboot_plan "N2"; raw: `R/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §N2 |
| RAM-boot env present, no PC → stock boots by itself | PROVEN-LIVE (P6) | software_ramboot_plan "P6"; raw: `R/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §P6 |
| No automatic slot fallback (no bootcount/altbootcmd) | INFERRED (absence of strings/callers in the binary) | findings "C7" |
| `bootrecovery` only runs when typed on the console | PROVEN-OFFLINE (disassembly) | findings "U-Boot disassembly" |
| Key stop at bootdelay=1, no password string | `bootdelay=1` PROVEN-LIVE (U-Boot `env export`); key stop itself **OPEN** (UART) | `R/ubcapture/uboot_env_export.txt`, checklist C6 |
| U-Boot boots our AArch64 FIT (64 MB BOOTM_LEN, gzip, config@mp03.5-c1) | PROVEN-LIVE (N4-auto runs 2–6 from the spare NAND slot) | `R/ramtest2/run6/tar/n4/checkpoints.txt` |
| U-Boot network (switch init, ping/TFTP) works in our env path | **OPEN** (P6 fell through fast; no console) | software_ramboot_plan "P6" note |

## 2.4 OpenWrt build

All rows in this section are build facts: **PROVEN-OFFLINE** (build logs, SHA256SUMS, image checks). Behaviour on the real board: see 2.5 (N4-auto runs 1–6).

| Item | Value | Evidence |
|---|---|---|
| Branch / target | OpenWrt **main** (r38618), `qualcommax/ipq50xx`, aarch64 | findings "OpenWrt branch switch" |
| Kernel | Linux **6.18.64** | findings "First OpenWrt image" |
| Why main, not 25.12 | rtl8365mb SGMII/HSGMII backports exist only in main (6.18) | same |
| DTS | `notes/dts/ipq5018-suncomm-o2.dts` (draft 3; 2500base-x, uniphy 50 MHz, port@7 wan fixed-link 2500, lan1/lan2, BOOTCONFIG/APPSBLENV/rootfs_1 read-only) + `.fallback-1g-sgmii.dts` + `.ramtest.dts` (all 18 partitions read-only, 4G LED heartbeat) | [../notes/dts/](../notes/dts/) |
| Patch 950/951 | RTL8367D family support + VLAN (from kuncy7 fork PR #2, upstream 946/947) | `notes/openwrt-port/patches-family-d/` |
| Patch 952 | mhi pci_generic: `17cb:0308` sub `17cb:5201` → `quectel_rm5xx` (MBIM data channel) | `notes/openwrt-port/patches-modem/` |
| Patch 953 | RTL8367D SerDes 1 for ext interface 1 (WAN port 7) | `notes/openwrt-port/patches-wan/` |
| Patch 954 | Port 7 rate limits + line-rate bypass | `notes/openwrt-port/patches-wan/` |
| Board files | `Device/suncomm_o2` (FIT + UBI, 128k/2048), 02_network, 11-ath11k-caldata, platform.sh, board-2.bin | [../notes/openwrt-port/README.md](../notes/openwrt-port/README.md) |
| Test packages | rtl8365mb DSA, mhi + MBIM (umbim), ModemManager, Tailscale, mdio-tools, TTL/HL 64 nft rule | findings "Build 2/4" |
| Final-image packages | + SQM, luci-proto-modemmanager, watchcat, https-dns-proxy, nlbwmon, statistics, luci-ssl, adblock (≈ +6 MB) | [../notes/openwrt-port/final-image/README.md](../notes/openwrt-port/final-image/README.md) |

Images (local only, `R/openwrt_build_main/`; sha256 first 8 hex):
| Image | File | Size (B) | sha256 |
|---|---|---|---|
| Build 5 (main) | `images/…-initramfs-uImage.itb` | 27,560,032 | `5bdbfae2…` |
| Build 5 | `images/…-squashfs-factory.ubi` / `…-sysupgrade.bin` | 28,704,768 / 27,443,463 | `066d4716…` / `c1694743…` |
| Build 5, 1G fallback | `images_fallback1g/…-fallback1g-initramfs-uImage.itb` | 27,560,024 | `a489e2fc…` |
| **RAM-test** (P4) | `images_ramtest/…-initramfs-uImage.itb` | 29,398,704 | **`769b2f25…`** |
| RAM-test in UBI (N1) | `R/ramtest/nand/ramtest.ubi` | 30,670,848 | md5 `a653a36d…` |
| Final test build | `images_final_test/` (itb 29.4 MB, factory 30.4 MB, sysupgrade 29.2 MB; SHA256SUMS written 2026-11-30 15:49) | — | itb `dabab2b6…` / factory `7e7506b5…` / sysupgrade `196e460b…` (= S2) |

Slot capacity ≈ 58 MB → every image fits (PROVEN-OFFLINE).

## 2.5 Test results so far

| Test | What it proved | Result | Class | Evidence |
|---|---|---|---|---|
| dtc / dt-schema (S1) | DTS compiles; no real binding error (switch `mdio` child required by driver) | 0 errors | PROVEN-OFFLINE | software_checks S1 |
| QEMU OpenWrt add-ons | First-boot settings, fw4 TTL/HL rule, signal-leds script on real OpenWrt arm64 | **19/19 PASS** | PROVEN-OFFLINE | findings "QEMU software test" |
| S0 kexec | Start OpenWrt from stock Linux | impossible (KEXEC off, 32→64-bit) | PROVEN-LIVE | software_checks S0; raw: `R/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §S0 |
| S2 rootfs smoke | Our rootfs boots under arm64 emulation; board `suncomm,o2` → lan1 lan2 wan; LuCI, ModemManager, Tailscale start | PASS (+1 watchcat fix) | PROVEN-OFFLINE | software_checks S2 |
| S3 kernel in QEMU | Our 64-bit kernel decompresses, 2 CPUs, runs `/init` | PASS | PROVEN-OFFLINE | software_checks S3 |
| S4 U-Boot FIT | Stock-like U-Boot loads our `.itb`, `config@mp03.5-c1`, hashes OK, "Starting kernel" | **11/11** | PROVEN-OFFLINE | software_checks S4 |
| S7 modem QMI | Not run (QMI port held by stock quectel-CM) | closed | PROVEN-LIVE (fd scan) | software_checks S7; raw: `R/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §S7 |
| P2 env blocks | Marker / RAM-boot / original blocks built and parsed by libubootenv | PASS | PROVEN-OFFLINE | ramboot plan P2 |
| P3 / P3b rehearsal | QEMU U-Boot: TFTP on → boots; off → falls back to bootipq (20 s no-host) | **9/9** + no-server | PROVEN-OFFLINE | ramboot plan P3 |
| P4 RAM-test image | 18/18 partitions read-only, heartbeat, test Wi-Fi | PASS | PROVEN-OFFLINE | ramboot plan P4 |
| P5 marker on router | U-Boot reads APPSBLENV; marker reached `/proc/cmdline`; zeros restored | PASS | PROVEN-LIVE | ramboot plan P5; `R/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §P5 |
| P6 RAM-boot env, no PC | Stock comes back by itself; zeros restored | PASS | PROVEN-LIVE | ramboot plan P6; `R/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §P6 |
| NOR integrity | mtd0–15 md5 = backup (16/16 = 15 NOR parts + NAND TRAINING) after P5/P6, again after N2 | PASS | PROVEN-LIVE | ramboot plan "Extra checks", N2; `R/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §"Flash integrity after P6" (summary only), §N2 (full SAME list) |
| J2 transfer | RAM-test .itb to router /tmp, sha256 match | PASS | PROVEN-LIVE | ramboot plan "Extra checks"; `R/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §J2 |
| N1 UBI image | `ramtest.ubi` volume sha256 = .itb sha256 | PASS | PROVEN-OFFLINE | ramboot plan N1 |
| N1b one-shot rehearsal | QEMU: blocks import; if saveenv fails → nothing loaded → bootipq | **6/6** | PROVEN-OFFLINE | ramboot plan (PC results, "N1b ✅ 6/6") |
| N2 one-shot on router | Real U-Boot ran `test`, cleared flag, **saveenv itself**; stock back; zeros restored; NOR 16/16 | PASS | PROVEN-LIVE | ramboot plan N2; `R/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §N2 |
| N3 spare slot write | `ubiformat /dev/mtd16` with ramtest.ubi; read-back volume sha256 = `769b2f25…` | PASS | PROVEN-LIVE | ramboot plan N3; `R/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §N3 |
| TFTP path | Own read-only TFTP server; router fetched .itb, sha256 match | PASS | PROVEN-LIVE | findings "TFTP path" |
| BOOTCONFIG helper | OpenWrt helper output = our prepared file (only byte 0x80) | PASS | PROVEN-OFFLINE | findings "slot-switch helper" |
| W watchdog proof | Watchdog armed from U-Boot resets the board (~28 s) | PASS | PROVEN-LIVE | `R/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §W |
| N4-auto runs 1–3 | OpenWrt 6.18.64 (arm64) boots from the spare slot; 18/18 partitions; stock returns by itself | PASS (found: NAND ECC mismatch, no switch) | PROVEN-LIVE | §runs 1–3; `R/ramtest2/run3/nor_summary.txt` |
| N4-auto run 4 | NAND ECC strength 8: 5/5 stock-written PEBs byte-identical, 0 ECC errors; switch seen at MDIO 29 as rev 0x0050 | PASS (ECC) / switch rejected → patch 955 | PROVEN-LIVE | §run 4; `R/ramtest2/run4/nor_summary.txt` |
| N4-auto run 5 | Patch 955: RTL8367S-VB found, CPU port 2.5G up, lan1/lan2/wan + br-lan; OpenWrt-written NAND log read by stock (sha256 OK); both Wi-Fi q6 firmwares boot | PASS (found: modem unpowered, 5 GHz caldata name) | PROVEN-LIVE | §run 5; `R/ramtest2/run5/` |
| U-Boot capture | NOR tail + NAND tail = 100 % 0xFF; live env `bootdelay=1` | PASS | PROVEN-LIVE | §U-Boot capture; `R/ubcapture/` |
| N4-auto run 6 | GPIO 27 → modem on PCIe, quectel-rm5xx, MM 1 modem, MBIM connect APN yes, IPv4 + IPv6 /64, ping v4/v6, TTL chain on wwan0; 5 GHz AP ch 128 HE80 after DFS CAC; max 64 °C under load, no throttle; GPIO 39 = switch reset | PASS (speed not measured; buttons not pressed; no cables in LAN/WAN; 2.4 GHz AP not enabled) | PROVEN-LIVE | §run 6; `R/ramtest2/run6/tar/n4/run6_summary.txt` |
| N4-auto run 7 | ntpd clock sync; HTTPS 10 MB in 3.35 s = 25.0 Mbit/s (loop avg 25.9); plain HTTP EPERM; 63 °C; 5 GHz ch 128 again OK; 2.4 GHz AP disabled by OpenWrt default | PARTIAL | PROVEN-LIVE | `R/ramtest2/run7/` |

## 2.6 Current router state (2026-12-01 ~10:32, after N5)

| Item | State | Class | Evidence |
|---|---|---|---|
| Running firmware | Stock 3.4.2 from mtd17 (physical slot B), `primaryboot = 1` | PROVEN-LIVE | `R/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §"Spare-slot facts" (primaryboot 1, ubi0 on mtd17) |
| Spare slot mtd16 | **stock 1.5.2 again** (N5 2026-12-01 10:29: 5/5 volumes = backup `mtd_backup/mtd16_rootfs_1.bin`); used for test runs 1–8f before | PROVEN-LIVE | `R/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §run 8 |
| APPSBLENV mtd10 | All zeros, md5 `fcd6bcb5…` = backup (restored after run 8f) | PROVEN-LIVE | `R/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §run 6 |
| mtd0–15 (NOR mtd0–14 + NAND TRAINING) | md5 = backup, 16/16 (last check after N2) | PROVEN-LIVE | `R/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §N2 |
| Remote access | Tailscale 1.104.7 autostart (`/etc/init.d/tailscale`, state in `/overlay`, sha256-verified download, `GOMEMLIMIT=40MiB GOGC=50`, CLI deleted after up) | PROVEN-LIVE | findings "Tailscale 1.104.7 autostart", "RAM stability" |
| RAM monitor | `/tmp/memwatch.sh` restarted after run 7 (RAM-only; restarted again after run 8) | PROVEN-LIVE | `R/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §run 6 |
| Stock changes kept | Tailscale/ZeroTier removed then Tailscale re-added; quagga, ledetools, breakpad disabled; port 8080 firmware server removed; LTE watchdog removed; 2.4 GHz channel 1 | PROVEN-LIVE | findings "Router clean-up", "Stock changes approved" |
| RAM toolbox | Not loaded (gone after reboots) | INFERRED | CLAUDE.md |

## 2.7 Open items

| Item | Class | Answered by |
|---|---|---|
| LAN1/LAN2 and WAN link + traffic with real cables (E3, E4, D16) | OPEN (ports exist, no cable plugged) | next run with the owner at home |
| Buttons Reset/MESH/LIGHT on OpenWrt (E8) | OPEN (logger armed, nobody pressed) | next run with the owner |
| 5G speed and CPU load on OpenWrt (E10) | DONE (runs 8d/8e: 4 streams 77–84 Mbit/s, single 26.5–27.1; plain HTTP works, one test host refuses) | optional: iperf3/mpstat on the final image |
| 2.4 GHz AP broadcast (E7) | DONE (run 8f: `wifi24-late` starts it at ~130 s; 12.7 min stable; early start → silent reset, T9b) | client test optional |
| IPv6 /64 and TTL for LAN clients (E11, E11b) | OPEN (router side proven) | next run with a LAN client |
| ModemManager allowedmode 5g + signal (E6b) | OPEN | next run |
| DTS: switch/WAN-PHY reset GPIO 39 | DONE (run 8: switch found with reset-gpios) | — |
| N5 restore of the spare slot | OPEN (prepared) | after the test series |
| Real NAND install (sysupgrade into a slot) | OPEN (NAND path proven both ways) | after A–E ✅ |
| What happens if OpenWrt dies before network (no console) | OPEN | UART adapter |
| J45 pin order and voltage | OPEN | multimeter (uart_j45.md) |
| BOOTCONFIG slot-switch live rehearsal (C10) | OPEN | at home |
| Root password (H9) | OPEN | The owner |
| cve-bin-tool full scan (K2) | OPEN (PC RAM) | [../notes/unfinished_jobs.md](../notes/unfinished_jobs.md) |

Full list: [../notes/PREFLASH_CHECKLIST.md](../notes/PREFLASH_CHECKLIST.md) sections C–F and [../notes/unfinished_jobs.md](../notes/unfinished_jobs.md).

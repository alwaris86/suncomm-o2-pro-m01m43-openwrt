# Changelog

All notable changes of the Suncomm O2 Pro → OpenWrt port. Dates are Malaysia time (UTC+8).
Details and evidence: [docs/TIMELINE.md](docs/TIMELINE.md), [notes/findings.md](notes/findings.md).

## [Unreleased] — for v1.0.0-rc1

- **Own app store**: 494 packages built from the same sources as the firmware (branch `app-store`), used automatically.
- **System parts locked**: "upgrade all" cannot replace the kernel or system parts; the lock repairs itself after every install.
- **New page System → App store**: shows the app sources and the lock; switches OpenWrt's daily store on or off (default off; choice kept over updates).

## [0.2.0] — 2026-12-13 — pre-release: OpenWrt in daily use (no flashable firmware yet)

### Proven on the real router
- **Installed and in daily use since 13 Dec 2026**: OpenWrt in one half of the NAND, Suncomm 3.4.2 kept in the other; U-Boot environment boot with automatic confirm after 5 minutes and automatic return to Suncomm after 3 failed starts or repeated data freezes (proven live).
- **Qualcomm NSS network accelerator** (community NSS build): ~500 Mbit/s at ≤ 57 % CPU; 5G on a phone over Wi-Fi 469–585 Mbit/s (Suncomm: 425, same place and SIM).
- WAN socket at 2.5 Gbit/s with a second router; IPv6 for every home device (SLAAC /64); CPU speed tuning up to 1296 MHz (1392 MHz freezes the chip).
- Remote work over Tailscale only (autostart, memory-capped), compressed swap in RAM (zram).

### New web pages (LuCI)
- **Modem menu:** 5G info (bands in use, carrier aggregation table, modem firmware), Bands (all hardware bands, grouped 5G / 4G), Mode and APN, Cell lock, **5G frequency lock list** (Lock / Prefer / Off, up to 32 frequencies), **optional auto best-frequency finder** (Normal / Auto at a chosen hour; keeps a list only if ≥ 10 % faster than no lock), Antenna aim (RSRP / SINR / RSRQ cards in green / yellow / red, sound follows a chosen value), Monitor (watchdog, SMS / Telegram / ntfy alerts), speed test. Every modem change has a 3-minute automatic undo when the internet is lost.
- Speed tuning, firmware switch (one click back to Suncomm), Tailscale, **Blocking categories** (ads, trackers, phishing, malware, fake news, gambling, adult, social, smart-TV, mining on/off).
- Torrent-friendly IPv6 firewall rule (port 51413).

### Packages and drivers
- **Signed driver store online** (branch `driver-store`, one folder per kernel fingerprint; 1,164 kmods for the live kernel) — *System → Software* works without warnings.
- Next image: Material and Footstrap themes.

### Fixes
- Windows "IPv6 internet" check no longer blocked by DNS rebind protection.
- Download SQM (ingress shaping) stops all data on the NSS build: documented, never enable it.

### Not done yet
- Firmware images and one-click installer (v1.0.0-rc1), update rehearsal from OpenWrt's own *Flash firmware* page, move to an OpenWrt stable branch, LAN socket cable tests, 2.4 GHz speed.

## [0.1.0] — 2026-12-01 — research snapshot (no flashable firmware)

### Proven on the real router (OpenWrt started from RAM via the spare NAND slot, stock always restored)
- OpenWrt main (Linux 6.18, aarch64) boots from the stock U-Boot 2016.01; one-shot boot + hardware watchdog return to stock (runs 1–9c).
- NAND: QPIC ECC strength 8 (OpenWrt ↔ stock read each other's UBI byte-identical).
- Switch RTL8367S-VB (family D, revision 0x0050, patch 955), CPU link 2.5G HSGMII, DSA ports lan1/lan2/wan; LAN and WAN data paths proven by PHY loopback; switch reset GPIO 39.
- WAN PHY RTL8221B-VB-CG identified by software (ID 0x001cc849); WAN SerDes path (patches 953/954) carries traffic.
- 5G modem RM520N-GL on PCIe/MHI (patch 952, power GPIO 27): ModemManager connect, IPv4 + IPv6 /64, `proto modemmanager` keeps the 5G-only setting; 4-stream download 77–84 Mbit/s at low CPU load.
- IPv6 for LAN clients (carrier /64 on the LAN), hop limit 64 on forwarded IPv6 traffic.
- Wi-Fi: 5 GHz QCN6122 incl. DFS channel 128 (caldata `b00a040`), 2.4 GHz with a late-start script (`wifi24-late`, avoids a silent reset when started early in boot); neighbour scan on both radios; tx power equal to stock.
- Boot-slot switch (BOOTCONFIG) rehearsed both ways (3.4.2 → 1.5.2 → 3.4.2) without UART.

### Tools and documents
- Cable-free test method ("N4-auto"): self-test image in the spare slot, results saved to flash, flight recorder.
- Guarded router tools, backup checker, U-Boot environment generator, QEMU tests for U-Boot logic (one-shot, dead-man, A/B fallback counter).
- Documentation set in `docs/` (overview, audit, methods, safety, timeline, glossary) and status dashboard.
- NSS hardware-offload compatibility report (`notes/openwrt-port/NSS_OFFLOAD.md`).

### Not done yet
- Installing OpenWrt to flash (install rehearsal + A/B fallback test planned), cable tests on the sockets, button presses, root password.

## [0.0.x] — 2026-11-28 … 2026-11-30
- Recon of the stock firmware, full verified flash backup, hardware identification from PCB photos.
- Device tree, kernel patches 950–955, Docker OpenWrt builds, QEMU software tests, U-Boot facts by disassembly.

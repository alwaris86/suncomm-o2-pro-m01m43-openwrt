# Changelog

All notable changes of the Suncomm O2 Pro → OpenWrt port. Dates are Malaysia time (UTC+8).
Details and evidence: [docs/TIMELINE.md](docs/TIMELINE.md), [notes/findings.md](notes/findings.md).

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

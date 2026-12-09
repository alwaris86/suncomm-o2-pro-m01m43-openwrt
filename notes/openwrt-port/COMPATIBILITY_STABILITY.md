# Compatibility and stability per part — Suncomm O2 Pro (M01M43) on OpenWrt (status 2026-12-01)

Evidence base: 12 OpenWrt sessions on the real router (runs 5–9c, each 8–15 min, ~2.5 h in total), full kernel log of
every session scanned for errors, plus the tests listed per part. "Compatible" = the part is fully driven by official
OpenWrt drivers (+ our patches); "stable" = no errors in all sessions. Long-term stability (days) can only be proven
after the install → [POSTFLASH_TESTS.md](POSTFLASH_TESTS.md).

## Error scan of all sessions (runs 5–9c)
| Class | Result |
|---|---|
| Kernel warnings / call traces | **0** |
| Oops / BUG / crashes | **0** |
| Out of memory / allocation failures | **0** |
| Wi-Fi or modem firmware crashes (coredump, q6 fatal, watchdog bite) | **0** |
| UBI / UBIFS errors, corrupted or bad flash blocks | **0** (every session: "bad PEBs 0, corrupted PEBs 0") |
| PCIe AER errors, MHI errors, I/O timeouts | **0** |
| Unexpected resets | 2 (runs 8, 8b) — 2.4 GHz started early in boot → **fixed** by `wifi24-late` (runs 8e, 8f: none) |

## Per part
| Part | Chip | Compatibility | Stability evidence | Open / risk | Post-flash check |
|---|---|---|---|---|---|
| **CPU** | IPQ5018 2× A53 1.0 GHz | **full** (official target `qualcommax/ipq50xx`) | 0 errors; 1008 MHz; load ≤ 0.3 at 84 Mbit/s 5G | none | 1 h CPU + network load |
| **RAM** | 512 MB DDR | **full** | 431 MB usable (vs 395 MB stock), free memory steady 154–170 MB over 15 min, 0 OOM | no RAM pattern test yet | `memtester` 64 MB × 3 passes; 72 h free-memory trend |
| **Flash — boot chip (NOR)** | 4 MB SPI NOR | **full** (read; writes only where planned) | 16/16 partitions = backup after every test; BOOTCONFIG written + read back 6× | U-Boot `sf write` not yet used live (step 0 of the install plan) | md5 of mtd0–15 after install |
| **Flash — storage (NAND)** | 128 MB SPI NAND | **full** (ECC strength 8) | dozens of UBI writes, every read-back checksum matched; OpenWrt ↔ stock read each other's data; 0 bad blocks | ECC-corrected-bit counters not yet logged | `ecc_failures` / `corrected_bits` 0 after 72 h; overlay survives reboots + power cut |
| **Thermal** | SoC sensors | **full** | max 62–66 °C under 60 s full load (stock 58–67 °C) | longer load untested | 1 h load ≤ 75 °C |
| **Watchdog** | APSS WDT | **full** | bites as designed (W test), Linux takes it over in every session | — | `ubus call system watchdog` shows running |
| **LAN switch** | RTL8367S-VB (family D) | **full with our patches** 950/951/955 (not yet in official OpenWrt) | 2.5G CPU link up every session; LAN1/LAN2 data path 12/12 frames in loopback | real cable link + speed not yet | cables in LAN1/LAN2: link 1 Gbit/s, `iperf3` ≥ 900 Mbit/s |
| **WAN port** | RTL8221B-VB-CG 2.5G | **full with our patches** 953/954 | path switch → SerDes1 → PHY carries frames (loopback) | cable link not yet | cable: link up, DHCP, `iperf3` |
| **5G modem** | Quectel RM520N-GL (PCIe/MHI) | **full** (official MHI + ModemManager, patch 952) | connect every session, IPv4 + IPv6 /64, 0 MHI/PCIe errors, 5G-only kept | reconnect after carrier drop untested | 72 h: reconnects, `mmcli` signal log |
| **Wi-Fi 5 GHz** | QCN6122 (ath11k) | **full** | AP + DFS ch 128 every session, 0 firmware crashes | client throughput untested | phone/laptop speed + 24 h stable |
| **Wi-Fi 2.4 GHz** | IPQ5018 internal (ath11k) | **full with `wifi24-late`** | 13 min stable when started ≥ 126 s after boot; early start → reset (root cause unknown) | root cause open (workaround proven) | 20 reboots: no reset; 24 h stable |
| **Buttons** | GPIO 23/29/38 | **full** | idle levels + driver correct | presses (the owner) | press each, see the log |
| **LEDs** | GPIO lights | **full** (heartbeat seen in tests) | — | 5G/4G signal colours = final-image script | check colours |
| **Hardware offload (NSS)** | Qualcomm NSS core | **partial**: software flow offloading only (works on 5G, CPU −25 %); NSS core not in official OpenWrt | — | see [NSS_OFFLOAD.md](NSS_OFFLOAD.md) | CPU at full 5G speed |
| **Boot / recovery** | U-Boot 2016.01 | **full** (stock U-Boot boots OpenWrt; one-shot, slot switch both ways) | 20+ one-shot boots, 2 slot switches | A/B fallback counter not yet live | fallback test during the install rehearsal |

## Speed compared with stock (run 10, 2026-12-01, same method, 40 min apart)
| | Stock 3.4.2 | OpenWrt |
|---|---|---|
| 4 × 10 MB HTTPS over 5G (router itself) | 96–100 Mbit/s, CPU 55 % | 76–82 Mbit/s, CPU 61 % |
| WireGuard (both ends on this CPU) | — | 127 Mbit/s |
OpenWrt is currently ~20 % slower on 5G downloads (T14): stock uses Qualcomm's rmnet path + NSS, OpenWrt the standard
MBIM driver without NSS. Ideas to test: software flow offloading (CPU −25 % in run 9c), MBIM receive-buffer size
(NTB), QMI + rmnet/QMAP aggregation (`mhi_net`) instead of MBIM, TCP BBR, and a forwarded-traffic test with a real device.

## Summary
- **Compatible:** every hardware part works in OpenWrt. Two need our own kernel patches (switch, WAN), one needs a
  small start-up script (2.4 GHz). Only the Qualcomm NSS core is not usable (affects CPU load, not function).
- **Stable so far:** 0 errors of any class in ~2.5 h of sessions; the one instability found is fixed.
- **Not yet proven:** days of continuous running, real cables, RAM pattern test, flash wear counters → post-flash tests.

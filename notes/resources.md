# Suncomm O2 Pro (M01M43) — hardware limits vs OpenWrt (2026-11-28)

## CPU
| Fact | Value | Source |
|---|---|---|
| Cores | 2 × Arm Cortex-A53-class (CPU part 0x801), **1008 MHz** fixed | /proc/cpuinfo, cpufreq |
| Crypto extensions | aes, pmull, sha1, sha2, crc32, neon | /proc/cpuinfo Features |
| Stock mode | 32-bit (ARMv7) | uname |
| OpenWrt mode | 64-bit (ARM64) — same cores, can use ARMv8 crypto | official 25.12.6 image |
| Idle CPU now | 91 % idle (load avg 2.0 = kernel threads in wait, not real work) | top |
| Measured crypto (stock, 32-bit OpenSSL 1.1.1g, 1 core, 1350-byte packets) | ChaCha20-Poly1305 **21.6 MB/s ≈ 173 Mbit/s**; AES-128-GCM 8.7 MB/s ≈ 70 Mbit/s | `openssl speed` on router |
| Temperature | 65–66 °C | thermal zones |

Notes:
- Tailscale/WireGuard use ChaCha20-Poly1305. 173 Mbit/s per core is a floor measured in userspace on the 32-bit system; 64-bit kernel WireGuard is normally faster. Real Tailscale throughput under OpenWrt is **not measured yet**.
- **No Qualcomm NSS hardware offload in official OpenWrt** for ipq50xx (kmods list has only `kmod-qca-nss-dp`, the basic Ethernet driver; no `qca-nss-drv`/`ecm`). Stock firmware uses NSS. Under OpenWrt all routing/NAT is done by the CPU (software flow offloading available). Expected to be enough for typical 5G speeds, but **not measured**.

## RAM
| Fact | Value |
|---|---|
| Physical RAM | 512 MB (0x40000000–0x5fffffff) |
| Visible to stock Linux | 404 MB (MemTotal 404768 kB) |
| Stock reservations | NSS 16 MB @0x40000000; WiFi Q6 regions 0x4b000000–0x50400000 (84 MB); smem/TZ/tzapp/bootloader |
| OpenWrt reservations (ipq5018.dtsi + ipq5018-qcn6122.dtsi) | bootloader 2 MB, SBL 1 MB, smem 1 MB, TZ 2 MB, WiFi Q6 **48 MB** (0x4b000000 +0x3000000), tz_apps (patch). **No NSS 16 MB.** |
| Expected visible under OpenWrt | roughly 440–455 MB (estimate from the reservation list; confirm on first RAM boot) |
| Used now (stock) | 347 MB used, 57 MB free, 132 MB cache, ~150 MB available |
| Tailscale on stock | ~29 MB binaries in /tmp (RAM) + daemon |

## Flash
| Fact | Value |
|---|---|
| One system slot | 62 MB raw NAND, **60.1 MB usable UBI** |
| OpenWrt 25.12.6 GL-B3000 sysupgrade | kernel 5.3 MB + rootfs 8.9 MB ≈ **14.2 MB** |
| Left for settings/packages (rootfs_data) | ≈ 40–45 MB |
| Tailscale package (OpenWrt 25.12.6, v1.104.1) | **10.6 MB** download (apk, compressed); unpacked size larger |
| ZeroTier package (v1.16.2) | 0.46 MB |
| Recommendation | build Tailscale **into** the image (squashfs xz-compressed) instead of installing afterwards; fits easily. No more re-download into RAM at every boot. |

## Drivers present in official OpenWrt 25.12.6 for ipq50xx (kmods 6.12.112)
- `kmod-ath11k`, `kmod-ath11k-ahb`, `kmod-ath11k-pci` (IPQ5018 + QCN6122 WiFi)
- `kmod-mhi-bus`, `kmod-mhi-pci-generic`, `kmod-mhi-net`, `kmod-mhi-wwan-ctrl`, `kmod-mhi-wwan-mbim` (5G modem over PCIe)
- `kmod-dsa-rtl8365mb` (Realtek RTL8365MB / RTL8367S / RTL8367SB / RTL8367RB-VB switch family) — **package exists**; whether our exact chip revision is in its table is still unproven
- `kmod-switch-rtl8367b` (older swconfig driver, alternative)
- `kmod-qca-nss-dp` (Ethernet data plane)

## Verdict
- CPU, RAM and flash are **sufficient** for OpenWrt + Tailscale + ZeroTier, with more free RAM than stock.
- Open performance questions (5G routing speed without NSS, Tailscale speed) can only be measured once OpenWrt runs — first from RAM over UART, with no flash write.

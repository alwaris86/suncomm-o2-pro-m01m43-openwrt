# Component matrix: stock QSDK drivers vs OpenWrt drivers (updated 2026-12-05)

Every software component that makes a hardware part work, stock (Suncomm 3.4.2, QSDK, Linux 4.4 32-bit) next to the final OpenWrt image (main, Linux 6.18.64 arm64), with test status and a compatibility score.

Sources:
- stock: `lsmod` and processes in `recon/suncomm_recon_20261128_221106/recon.txt`;
- OpenWrt: `recon/openwrt_build_main/images_final/*.manifest` and the N4-auto runs, install rehearsals and dress rehearsals 1–8b (black-box evidence in `recon/dr5…dr8b/`, see docs/METHODS.md Part 3b).

**Score (compatibility %):**

| Score | Meaning |
|---|---|
| 100 | proven on the router under real load |
| 90 | proven live; one small check left |
| 70 | works live at idle, not yet proven under load |
| 50 | driver present / starts, but its real function is untested or broken under load |
| 30 | available in OpenWrt, not set up |
| 0 | not ported |

The **weight** says how important the component is for this router (3 = critical, 2 = important, 1 = useful, 0 = optional). The category and overall % are weighted averages, computed from the rows (2026-12-05: all categories recomputed; E and F had been under-stated).

## A. Platform and boot — 100 %

| Component | Stock | OpenWrt | Status / evidence | % | W |
|---|---|---|---|---|---|
| Bootloader | U-Boot 2016.01 (QSDK) | same U-Boot, unchanged; env boot `env_install_v2` | 30+ boots, fallback, slot switch (rehearsal v2, C10) | 100 | 3 |
| Kernel | Linux 4.4.60, 32-bit | Linux 6.18.64, 64-bit | boots from RAM and flash (runs 2–27, DR 1–2) | 100 | 3 |
| Device tree | QSDK DT | own DTS (ECC 8, GPIO 27/39, WAN PHY, headerless) | builds, dt-schema clean, runs on hardware | 100 | 3 |
| NOR flash | spi-nor | spi-nor, only APPSBLENV writable | read-back md5 = backup | 100 | 3 |
| NAND + UBI | qcom spi-nand, ECC 8 | spi-nand + UBI/ubiblock, ECC 8 | stock PEBs read identical (run 4); overlay persists | 100 | 3 |
| Boot confirmation + fallback | — | uboot-envtools + suncomm-bootok; black box returns to stock on no data / dead freeze | confirmed in DR 2; fallback to stock proven live 7× (3× off/on in DR4–5, automatic in DR6–8b) | 100 | 3 |
| Watchdog | qcom-wdt | qcom-wdt | bite resets the board | 100 | 2 |
| Thermal | tsens | tsens | 64 °C under full load, no throttling | 100 | 1 |
| LEDs | leds_gpio + ledecore | leds-gpio + signal-leds | mapped and driven | 90 | 1 |
| Buttons | gpio_button_hotplug | gpio-button-hotplug | all three pressed and logged (run 12c) | 100 | 1 |
| USB controller | dwc3 / xhci | kmod-usb-dwc3 / xhci | driver present; no USB device tested | 50 | 0 |

## B. 5G modem data path — 88 % (**one freeze case open**)

| Component | Stock | OpenWrt | Status / evidence | % | W |
|---|---|---|---|---|---|
| Modem firmware | RM520NGLAAR01A06M4G | same (unchanged) | 5G SA + CA n78+n28 on both | 100 | 3 |
| PCIe controller + PHY | QSDK pcie | mainline pcie-qcom | link up; needs modem power GPIO 27 (T16 solved) | 90 | 3 |
| **MHI bus** (modem ↔ CPU) | `pcie_mhi` (QSDK) | `mhi` + `mhi_pci_generic` (patch 952, own RM5xx config patch 957: 512-buffer downlink ring, 2048 event rings) | 120–320 Mbit/s with no freeze in ~25 min of automatic load (DR6–8b); **one freeze with a real Wi-Fi client + Speedtest (DR5): downlink channel 101 stops** | 80 | 3 |
| **5G data network driver** | `rmnet_nss` (QMAP, NSS-accelerated) | `mhi_wwan_mbim` (MBIM, early RX refill, GRO via patch 958, RPS both cores, IRQs on cpu1) | router-local up to 321, forwarded 135 avg / 212 peak (GRO), 316 peak with offloading, 0 drops (DR6–DR9); stock ~330; plan B (QMI + QMAP, patch 959) prepared | 85 | 3 |
| Modem control | `ledeat` / `lmonitor` (AT) | ModemManager 1.24 + libmbim + libqmi | connect, 5G-only lock, APN, IPv4+IPv6 | 90 | 3 |
| Modem AT / DIAG ports | `option`/`usb_wwan` + `diagchar` | `mhi_wwan_ctrl`: wwan0at0, wwan0qcdm0 (ModemManager) **+ USB `option`: ttyUSB0–3, free AT port ttyUSB2 (P7, 2026-12-11)** | AT on ttyUSB2 proven live (rounds p8a–p8e); DIAG logging not set up yet (E-RADIOLOG) | 75 | 1 |
| Modem web pages | stock Vue pages: 5G info, Lock Band, Lock Community, SMS, TTL, AT Cmd | LuCI Modem menu (`hardware/12-luci-modem-diag`, rpcd `modem-diag`) | reads + TTL proven live (rounds p8d/p8e, final image 2026-12-12); band/cell lock apply + SMS send not tested yet | 85 | 1 |
| IPv6 from the carrier | stock prefix handling | odhcpd + method 1 (/64 on LAN) | real device (the owner's PC) got a 2402:… address (DR 1) | 100 | 2 |
| TTL / hop limit 64 | iptables `xt_hl` | nftables rule | proven runs 9/9c | 100 | 1 |
| Connection watchdog | lte-watchdog.sh | watchcat (restart wwan first) | config checked; live trigger not tested | 70 | 1 |

## C. Routing, NAT, QoS, VPN — 72 %

| Component | Stock | OpenWrt | Status / evidence | % | W |
|---|---|---|---|---|---|
| NAT / firewall | iptables + nf_conntrack | nftables / firewall4 + nf_conntrack | forwarded IPv4 (NAT) + IPv6 at 106–233 Mbit/s, no freeze (DR7c, DR8b) | 90 | 3 |
| **Fast path / offload** | **NSS hardware offload** (`qca_nss_drv`, `shortcut_fe`, `rmnet_nss`) | none: software flow offload (`nf_flow`) **causes the T20 stall with wwan0 → OFF**; NSS not in mainline | plain forwarding reaches 233 Mbit/s without offload (DR7c) | 60 | 2 |
| CPU work spreading | NSS + QSDK | RPS both cores + backlog 10000 (run 27) + modem IRQs on cpu1 | 0 drops; both cores used at 90–100 % at the top speed (DR6) | 90 | 2 |
| QoS / Smart QoS | sch_* + `qca_nss_qdisc` | sqm-scripts + CAKE (installed) | not set up yet (S10) | 30 | 1 |
| WireGuard | wireguard | kmod-wireguard (test image) | 127 Mbit/s (run 10); not in the final image list | 70 | 1 |
| Tailscale | userspace (RAM) | tailscale package | in image; identity not restored yet | 50 | 1 |
| ZeroTier | in stock UI | not installed (the owner removed it) | — | 0 | 0 |
| PPPoE / L2TP / PPTP / IPsec | stock modules | pppoe in image; others available | not needed | 30 | 0 |

## D. Switch and Ethernet — 93 %

| Component | Stock | OpenWrt | Status / evidence | % | W |
|---|---|---|---|---|---|
| Ethernet MAC (CPU port) | `qca_nss_dp` | `dwmac-ipq5018` (stmmac) | 2500base-x link; traffic proven (run 24b) | 100 | 3 |
| Uniphy / SerDes | `phy_qca_uniphy` | qcom uniphy PCS | 2.5G HSGMII works; 1G does not on this board | 100 | 3 |
| Switch RTL8367S-VB | `rtl8367s_gsw` + ssdk (swconfig, VLANs) | `rtl8365mb` DSA + patches 950/951/955 + **headerless 956** + `tag_none` | ASUS DHCP lease, LAN loopback (run 24b) | 90 | 3 |
| WAN PHY RTL8221B-VB-CG | init in `rtl8367s_gsw` | `realtek` PHY driver via DTS | 2500/full with the ASUS 2.5G port | 100 | 2 |
| LAN1/LAN2 with a real device | — | same switch path | loopback only; real device = post-flash check | 70 | 2 |

## E. Wi-Fi — 90 %

| Component | Stock | OpenWrt | Status / evidence | % | W |
|---|---|---|---|---|---|
| 2.4 GHz IPQ5018 radio | `qca_ol` / `wifi_3_0` / `umac` (QSDK) | `ath11k-ahb` + firmware 2024.10 | AP up; needs late start (wifi24-late); client data not measured | 70 | 3 |
| 5 GHz QCN6122 radio | QSDK qca-wifi | `ath11k` (QCN6122 user-PD) | PC data on ch 128 HE160 (DR 1–2); speed capped by T20 | 90 | 3 |
| Calibration / board data | ART + BDF (QSDK) | ath11k caldata from ART + board-2.bin | no CAL/board errors (run 6) | 100 | 3 |
| WPA / AP daemon | QSDK hostapd | wpad-basic-mbedtls | your PC joins with the same password (DR 1–2) | 100 | 2 |
| Regulatory MY / DFS | QSDK regdb | wireless-regdb, DFS ch 128 | CAC passes | 100 | 1 |
| Mesh (EasyMesh / MESH button) | `hyfi_bridging`, `emesh_sp` | not ported (button logged only) | — | 0 | 0 |
| Spectral / smart antenna | `qca_spectral`, `smart_antenna` | not needed | — | 0 | 0 |

## F. Services and web UI (stock feature parity, 31 stock pages) — 61 %

| Component | Stock | OpenWrt | Status / evidence | % | W |
|---|---|---|---|---|---|
| Web UI | Suncomm UI ("5G Wireless Data Terminal") | LuCI | runs (S2); not all stock pages have a LuCI page | 60 | 2 |
| DHCP / DNS | dnsmasq | dnsmasq | leases to the ASUS and the PC | 100 | 3 |
| SSH | dropbear 2019.78 | dropbear 2026 | used in DR 1–2 | 100 | 1 |
| Band lock / cell lock pages | stock pages | planned E-BANDTEST (on demand) | — | 20 | 1 |
| SMS page | stock page | ModemManager can do it (no UI) | — | 30 | 1 |
| Guest Wi-Fi | stock page | possible in LuCI, not set up | — | 30 | 1 |
| UPnP | stock page | miniupnpd not installed | — | 0 | 1 |
| DDNS / SNMP / TR069 | stock pages | packages exist, not installed | — | 0 | 0 |
| Parental control / whitelist | stock pages | possible with firewall rules, not set up | — | 30 | 0 |
| IMEI display | shows (and can change) | read-only display planned (no change function) | — | 30 | 0 |
| Signal LEDs | `ledeat` | signal-leds (QEMU-tested rules) | live LED check pending | 70 | 1 |

## Summary

| Category | % | Main gap |
|---|---|---|
| A. Platform and boot | 100 | — |
| **B. 5G modem data path** | **88** | **T20 solved (offload off); speed 120–320 Mbit/s; one freeze case with a real Wi-Fi client open (T21)** |
| C. Routing / NAT / QoS / VPN | 72 | NSS offload not in mainline (not needed so far); SQM not set up |
| D. Switch and Ethernet | 93 | real device on LAN1/LAN2 |
| E. Wi-Fi | 90 | 2.4 GHz client data; mesh not ported |
| F. Services / web UI parity | 61 | band/cell lock, SMS, guest, UPnP pages |
| **Overall (weighted)** | **≈ 87 %** | |

## T20 and T21 in component terms (updated 2026-12-05)
- **T20 (stall under load): solved.** Cause = software flow offloading (`nf_flow`) on the `wwan0` path (DR3). Off in the final image.
- **T21 (speed): largely solved.**
  - patch 957 (bigger MHI rings, early refill) + RPS/IRQ split;
  - result: 120–320 Mbit/s (stock ~330) in automatic tests, router-local and through a "pretend LAN device" (IPv4 NAT + IPv6).
- **Still open:** one freeze seen with the owner's PC on Wi-Fi running Speedtest (DR5).
  - The MHI downlink channel stops with no kernel error, and `ifup` does not help.
  - Not reproduced without a real client.
  - Next: one real-client run with the black box (R1 ifup → R2 rebind `mhi_wwan_mbim` → automatic return to stock).
  - Plan B: `mhi_net` + `rmnet` (QMAP, stock design).

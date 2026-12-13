# 02 · Memory (RAM) — 512 MB

**What it is:** the router's working memory. It holds Linux, the apps, the Wi-Fi firmware and the NSS firmware while the router runs.
Nothing is stored here when the power is off.

| Item | Value | Where it is set |
|---|---|---|
| Size | 512 MB (about 415 MB free for Linux) | detected at start |
| Reserved for the Wi-Fi processor (Q6) | OpenWrt 48 MB layout (as GL-B3000/AX830), not the stock 84 MB | shared `ipq5018.dtsi` + `09-wifi/dts/wifi.dtsi` (`qcom,bdf-addr`) |
| NSS memory profile | medium (`CONFIG_NSS_MEM_PROFILE_MEDIUM`, 512 MB boards) | `11-nss-offload/config/nss.config` |
| DMA buffers | `swiotlb=1 coherent_pool=2M` | `00-board` boot arguments |
| Typical use (image c) | ~220 MB used; ~95 MB still available with the ad-block list (~27 MB) loaded | measured 2026-12-08 |

There are no files in this folder: the memory map comes from OpenWrt's shared IPQ5018 device tree. This page explains
where the memory settings of the other parts are.

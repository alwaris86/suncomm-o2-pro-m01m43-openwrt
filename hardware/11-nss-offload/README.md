# 11 · Network accelerator — Qualcomm NSS

**What it is:** a separate network processor in the IPQ5018 that forwards traffic so the main cores stay free.
Official OpenWrt does not support it; this image uses the community NSS tree (kuncy7/openwrt-nss-edma, commit 413c855).

| Setting | Value |
|---|---|
| NSS firmware | 12.5 |
| Memory profile | medium (512 MB boards) |
| Wi-Fi offload | on (`ATH11K_NSS_SUPPORT`, `MAC80211_NSS_SUPPORT`) |
| RMNET / VLAN support | on |
| Flow offloading / packet steering (OpenWrt software) | **off** (they would take traffic away from NSS) |
| Result | CPU ≤ 57 % at ~500 Mbit/s |
| Side effect | per-device byte counters (Bandwidth Monitor) don't see accelerated traffic |

**Files:** `config/nss.config` (NSS packages and options), `files/nss/etc/config/nss`.
Background: `notes/openwrt-port/PLANC_NSS.md`, `NSS_OFFLOAD.md`.

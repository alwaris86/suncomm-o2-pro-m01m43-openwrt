# Suncomm O2 OpenWrt — driver store

Kernel driver packages (kmod-*) for the Suncomm O2 OpenWrt images, signed with the build key that is inside those images.
The router uses them automatically: System → Software (or `apk add kmod-…`).

| Folder (= kernel fingerprint) | Image | Packages |
|---|---|---|
| `05682bf10a53e90981185937c737c0ac` | build 2026-12-05 (OpenWrt SNAPSHOT r38618-9f5cd5e03c, Linux 6.18.64) | 1261 kmod packages, 46M |
| `c782ae40223f08cac3c8edfc3a0280e1` | NSS build 2026-12-08 "Suncomm O2 NSS 2026-12-08" (kuncy7/openwrt-nss-edma tree 413c855, Linux 6.18.64) | 1164 kmod packages, 45M |

- Official OpenWrt driver packages do not fit these images (different kernel fingerprint); ordinary apps still come from downloads.openwrt.org.
- Each image only looks in the folder of its own fingerprint, so drivers for a different kernel can never be installed.
- Built from the sources and patches in the main branch (notes/openwrt-port/), OpenWrt build system, CONFIG_ALL_KMODS=y.

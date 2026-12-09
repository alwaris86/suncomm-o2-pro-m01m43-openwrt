# Suncomm O2 Pro (M01M43) — every version on the router (2026-11-28)

Raw captures: `recon/suncomm_recon_20261128_221106/extra/versions_live.txt`, `versions_modem.txt`, `packages_installed.txt` (432 packages).

## Firmware and boot chain
| Component | Version on router | Newer available? |
|---|---|---|
| Suncomm firmware | **3.4.2-20241121-161742** (git eca1d75b) | No public newer build found. Official file `M01M43-3.4.2-241121-162157-sysupgrade.bin` = same version. |
| Spare slot firmware | 1.5.2-20230216 (RAM-test images 2026-11-30 → 2026-12-01; **restored by N5 2026-12-01 10:29**, 5/5 volumes = backup) | backup `mtd16_rootfs_1.bin` |
| OpenWrt base | Chaos Calmer 15.05.1, target ipq/ipq50xx, Qualcomm QSDK **11.5 CSU1** | OpenWrt **25.12.6** (qualcommax/ipq50xx) |
| Linux kernel | **4.4.60**, 32-bit ARM, built 21 Nov 2024 | OpenWrt 25.12.6: **6.12.112**, 64-bit |
| U-Boot (APPSBL) | **2016.01**, built 27 Nov 2022 | — (vendor) |
| SBL1 | **BOOT.BF.3.3.1.1-00067** (2021-07-12) | — (vendor) |
| TrustZone (QSEE) | **TZ.WNS.4.0-00107** | — (vendor) |
| SoC revision | soc_version 1.0 | — |
| WiFi firmware | **WLAN.HK.2.6-02451**-QCAHKSWPL_SILICONZ-1 (cnss fw 0x26088993, 2022-01-17) | OpenWrt uses its own ath11k firmware package |
| NSS firmware | qca-nss0-retail.bin (774 KB) | — |

## 5G modem (Quectel RM520N-GL)
| Item | Value |
|---|---|
| Firmware | **RM520NGLAAR01A06M4G_01.001.01.001** |
| Newer (third-party sources, not verified with Quectel) | R01 branch: **RM520NGLAAR01A08M4G_01.206.01.206**; R03 branch: **RM520NGLAAR03A04** |
| Note | Release notes reportedly block downgrade below R01A07 once updated. Modem firmware update is a separate, optional job — not needed for OpenWrt. |
| Active MBN profile | ROW_Commercial (0x0A010809); 29 profiles available |
| SIM | present, READY; slot 1 |
| Interfaces | PCIe data (`data_interface 1,0`), USB `2c7c:0801` |

## Software
| Package | Version | Note |
|---|---|---|
| BusyBox | 1.30.1 | old (2019) |
| Dropbear (SSH) | 2019.78 | old; only `ssh-rsa` host key |
| OpenSSL | **1.1.1g** (Apr 2020) | 1.1.1 series is end-of-life (Sept 2023) |
| curl | 7.66.0 (2019) | old |
| ZeroTier | 1.8.4 | current is **1.16.2** |
| Tailscale | 1.96.2 (downloaded at each boot) | newer stable releases exist (see tailscale.com/changelog) |
| WireGuard | 0.0.20171017 | very old |
| easycwmp (TR-069) | 1.8.6 | disabled |
| LuCI | git-24.305 | Suncomm-patched |
| musl libc | 1.1.16 | old |

## Update channels
- No automatic update server: the upgrade function downloads only from a URL that the web page or a management tool passes to it, and needs a Suncomm-signed file.
- Web UI loads map scripts from Baidu / Amap in the browser (not the router).

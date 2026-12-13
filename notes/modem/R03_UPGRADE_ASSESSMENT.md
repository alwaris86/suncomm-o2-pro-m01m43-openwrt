# Modem firmware R01A06 → R03A03 (A0.301) — assessment (2026-12-07, PC only, router untouched)

Package: `RM520NGLAAR03A03M4G_A0.301.A0.301.zip` (owner, from suncomm.com download center; 135,602,185 bytes,
sha256 8dd505f2…4e7c4e7, copy + unpacked files in recon/modem_fw_r03/, git-ignored). Release notes V0303 dated 2025-06-12.

## Checks done
| Check | Result | Class |
|---|---|---|
| Zip integrity | testzip OK, 34 entries, 175 MB unpacked | PROVEN-OFFLINE |
| File checksums | 29/29 match Quectel md5.txt (only `upgrade/targetfiles.zip`, a DFOTA build input, absent) | PROVEN-OFFLINE |
| Model / variant | RM520N-GL **AA**, project RM520NGL_VC, STD — same as ours (RM520NGLAAR01A06M4G) | PROVEN-OFFLINE |
| Upgrade path | notes [1]: versions ≥ R01A05 may upgrade directly; ours is R01A06 → OK | INFERRED (release notes) |
| What is written | sbl/xbl, mibib, tz, devcfg, apdp, xbl_config/ramdump, multi_image(_qti), aop, qhee, abl, uefi, logfs, misc (erase), ipa_fw, boot, recovery, recoveryfs, **modem, system, usrdata** | PROVEN-OFFLINE (rawprogram vs partition_nand.xml, recon/modem_fw_r03/partmap.py) |
| What is kept | **efs2 (NV: IMEI, RF calibration, network settings)**, rawdata, sys_rev, cust_info, ddr, toolsfv, loader_sti, devinfo, sec, multi_fota, usb_qti | PROVEN-OFFLINE |
| Router path | modem is also on the router's internal USB (2c7c:0801 "RM520N-GL", 480 Mbit/s, ttyUSB0-3); /dev/bus/usb present → QFirehose (Linux, USB) can run on the router, no opening | PROVEN-LIVE (read-only, 2026-12-07) |

## Benefits (from the release notes; nothing promises more download speed)
- Uplink: "Updated the PA gain settings, and optimized the UL throughput" (A0.300).
- 5G SA: "Solved the problem of 5G network registration failure caused by the failure to obtain the SUCI".
- Stability: CFUN 7 lock-up in frequent power cycles fixed; RmNet data-call failure in special cases fixed; CLAT (464XLAT) packet drops / module not working fixed; USB negotiation rate fixed.
- Correct diagnostics: QENG servingcell RSRP/SINR/bandwidth values fixed; new AT queries (rf_band, restore_band, nr5g/lte TDD info, QCAINFO checks).
- Security: Secure Boot / Secure FOTA / Secure Debugging support (Quectel signature included).
- Not mentioned: any fix for MHI/PCIe data-path stalls (our T21) or carrier-aggregation speed gains.

## Risks and how each is handled
| Risk | Size | Handling |
|---|---|---|
| **One-way**: notes [2] "cannot be downgraded to versions released before R01A07 … module will not work" — no return to our R01A06 | certain | accept only if the owner wants R03 permanently |
| Suncomm stock 3.4.2 (built for R01A06) may misread changed AT replies (web 5G info page, ledeat/lmonitor) or need modem settings that the update resets | unknown | record all modem settings first; after the update check stock web pages + data; Suncomm itself publishes R03 for this module |
| Modem settings reset (usrdata erased): e.g. PCIe/data interface, USB config, band/mode prefs stored outside efs2 | likely partial | full read-only AT settings record before; restore the exact values after (each restore = owner-approved AT write) |
| Power loss / crash during flashing | small | stable power, PC on router Wi-Fi/LAN, nothing else running; a half-written modem falls back to EDL (9008) on the same internal USB → re-run QFirehose from the router; last resort = modem out + M.2-USB adapter + QFlash on a PC |
| **Router RAM too small for the files**: 175 MB unpacked vs ~160 MB free in /tmp (stock, 2026-12-07) | blocker today | options to study: stop Tailscale/toolbox + bigger /tmp (OOM risk), run from the OpenWrt test image with services stopped, or a streaming flasher; no flashing until a method with ≥ 40 MB RAM margin is proven |
| QFirehose binary for the router | to do | build Quectel QFirehose (Linux V1.4.x, the version in the release notes' verified environment) statically for ARM in Docker; dry-run (`-h`, device detection only) first |
| IMEI/identity | low (efs2 kept) | verify after by comparing with the recorded value (never printed) |

## Status
Assessment only. Owner decides. Nothing written to the modem or router.

## Update 2026-12-13 — owner asked "inject part by part?"
- **Not over Tailscale, not part by part:** once the modem enters flash mode (EDL) the router has no internet, so Tailscale drops; between parts the modem is unusable (no internet until every part is written); QFirehose writes all partitions in one session.
- **Largest parts:** NON-HLOS.ubi 73.8 MB, sdxlemur-sysfs.ubi 58.0 MB, recoveryfs 13.5 MB, boot 8.7 MB, ~20 small (< 4 MB); total ~175 MB vs ~85 MB free RAM on the live OpenWrt.
- **Chosen method (when the owner is home, PC on the router LAN):** PC shares the unpacked folder (SMB) → router mounts it (kmod-fs-cifs from our driver store, now working) → QFirehose (static ARM build) runs once, reading files over the LAN. No RAM limit.
- **Prep that touches nothing (can be done any time):** build QFirehose for aarch64 in Docker; dry-run device detection on the router (`-h` / list only); test SMB mount from a LAN PC; full read-only record of modem settings (AT queries) to restore after.
- Still one-way (no return to R01A06), stock 3.4.2 compatibility with R03 unknown. Owner decides the day. Also listed in notes/openwrt-port/REFLASH_LIST.md §F.

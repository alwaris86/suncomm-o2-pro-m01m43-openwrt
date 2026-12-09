# Plan B: stock-style QMI + QMAP data path (speed idea 4) — feasibility, 2026-12-05

**Short version (for the owner):** the stock firmware and OpenWrt talk to the 5G modem in two different "languages":
- the stock firmware uses QMI + QMAP;
- our OpenWrt image uses MBIM.

OpenWrt can also use the stock way. The change is small (one patch plus a few settings), so it is **feasible**.
It is **not tested**, and it is **not in the main image**. Today MBIM + patch 958 already reaches 188–217 Mbit/s on average, with a 316 Mbit/s peak. That is close to the ~320 Mbit/s the owner measured on stock, so the extra speed from plan B is uncertain.

Plan B is worth one test at home in two cases:
- the DR5 freeze (real client + Speedtest) comes back with MBIM;
- or the speed with real clients stays clearly below stock.

Evidence class: **INFERRED** (stock recon + OpenWrt source code). Nothing has been run on the router.

## What stock does (PROVEN-LIVE, recon/suncomm_recon_20261128_221106/recon.txt)
| Part | Stock |
|---|---|
| Driver | `Quectel_Linux_PCIE_MHI_Driver_V1.3.8` (`mhi_q`), PCIe Gen2 x1 |
| Control | QMI on MHI channels 14/15 (`/dev/mhi_QMI0`), `quectel-CM -4 -6 -b` |
| Data | channels 100/101 → `rmnet_mhi0` → QMAP mux `rmnet_mhi0.1` (rmnet_vnd, rmnet_nss) |
| Other | DUN 32/33 (ledeat), DTR 18/19 |

## What OpenWrt can do (INFERRED, source code in the build tree)
| Piece | Status in our tree |
|---|---|
| `mhi_wwan_ctrl` knows channel name `"QMI"` → `wwan0qmi0` | yes (drivers/net/wwan/mhi_wwan_ctrl.c:263) |
| `mhi_net` binds `"IP_HW0"` → `mhi_hwip0` | yes (drivers/net/mhi_net.c:391) |
| rmnet (QMAP de-aggregation, uses gro_cells = GRO like our patch 958) | `kmod-rmnet` exists (netdevices.mk:1237) |
| libqmi 1.38 rmnet link management | built with `RMNET_SUPPORT_ENABLED` |
| ModemManager 1.24 + QMI | `CONFIG_MODEMMANAGER_WITH_QMI=y` already. mhi_net supports RAW_IP and MUX_RMNET (mm-port-qmi.c:1178); QMAPv4/v5 checksum flags are passed; downlink aggregation max 32768 bytes |
| **Catch** | MM's default is **no multiplexing** (mm-bearer-qmi.c:2440) → plain raw IP, **without** QMAP aggregation. That would probably be *slower*. QMAP needs `multiplex=requested`. Our netifd `modemmanager.sh` has no `multiplex` option, so use the daemon switch `--test-multiplex-requested` (mm-context.c:303) in `/etc/init.d/modemmanager` |

## What a plan-B test image needs
1. **Kernel patch 959** in `notes/openwrt-port/patches-modem-planb/959-mhi-quectel-rm5xx-planb-qmi-qmap.patch`:
   - channels 12/13 "MBIM" → 14/15 "QMI";
   - channels 100/101 "IP_HW0_MBIM" → "IP_HW0".
   - It applies cleanly on top of 952 + 957 (dry-run: `Hunk #1 succeeded at 471`, no fuzz).
   - It is kept **outside** `patches-modem/` on purpose: the build script refuses unless 950–958 = 9 patches, so the main image cannot pick it up by accident.
2. **Packages:**
   - add `kmod-mhi-net` and `kmod-rmnet`;
   - `kmod-mhi-wwan-mbim` and patch 958 are no longer used. Keep them installed; they do no harm.
3. **ModemManager switch:** add `procd_append_param command --test-multiplex-requested` to the init script, via a files/ overlay copy.
4. **Black box:** suncomm-diag R2 rebinds `mhi_wwan_mbim`. For plan B, R2 must rebind `mhi_net` (`/sys/bus/mhi/drivers/mhi_net/`) instead. The load-test `DEV` becomes the rmnet link name that MM creates; read it from `mmcli` or `ip -br link`. Do not hard-code it.

## Risks
- **The modem may not answer QMI on channel 14/15** while mainline MHI is driving it. Stock proves the firmware has the channel, but with Quectel's own driver.
  - If it fails: no data → the black box falls back to stock automatically (proven in DR4–DR9).
- **MTU / MRU:** QMAP frames up to 32 KB. mhi_net re-assembles oversized buffers (-EOVERFLOW path); not yet measured.
- **QMAPv5 checksum offload:** if MM picks v5 and something goes wrong, there will be checksum drops. MM falls back to v4 / none if WDA refuses.
- **No change to the modem's saved settings:** WDA data format is a per-session setting, not a persistent AT write. Still, report it to the owner before the test.

## Decision / next step
- **Not run now:** the owner asked to stop remote runs until she is home (each costs ~15 min of her internet).
- **When home:** first the real-client test with the main image (MBIM + 958, DR5 freeze hunt + offloading A/B).
- Build and test plan B only if that test shows the freeze again or low real-client speed. Same remote-safe method: spare slot, black box, automatic return to stock.
- The image is not pre-built, because the build tree is shared with the main image. Building plan B would swap the kernel patches; the main image would then have to be rebuilt.

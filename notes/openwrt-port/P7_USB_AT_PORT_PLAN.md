# P7 — second AT port on OpenWrt (modem USB link) — design (2026-12-11)

Owner request 2026-12-11 ("yes, go ahead with P7 design"). Plan item P7 in `notes/enhancements.md` (E-STOCKPARITY).
Status: **BUILT on the PC 2026-12-11 (parts 1-4 + toolkit), router test not done yet.** Router unchanged (stays on stock Suncomm until the owner says).

## Goal (plain English)
On Suncomm you can send AT commands to `/dev/ttyUSB2` because the modem is connected twice: over PCIe (data) and over
USB (extra ports). Our OpenWrt build only uses PCIe, and there ModemManager owns the single AT port.
P7 switches the USB connection on in OpenWrt too, so the modem's USB ports appear (`ttyUSB0`–`ttyUSB3`) and ModemManager is
told to leave them alone. Result: AT commands on OpenWrt work exactly like on Suncomm, without ModemManager debug mode,
and the PCIe data link (`wwan0`) is unchanged.

## Findings (with evidence)
| # | Finding | Evidence | Class |
|---|---|---|---|
| F1 | Stock enables the USB controller in **USB 2.0 host mode only**: `usb3@8A00000` (`qcom,ipq5018-dwc3`, `dr_mode = "host"`) + `hs_m31phy@5b000` "ok"; the USB 3 PHY `ssuniphy@5d000` is **disabled** (its lanes serve PCIe). No VBUS/regulator entry. | `recon/suncomm_recon_20261128_221106/device_tree.dts` lines ~1184–1235 | PROVEN-OFFLINE |
| F2 | On stock the modem shows USB interfaces `1-1:1.0` DIAG, `1.1` NMEA, `1.2` AT (= `ttyUSB2`), `1.3` AT/modem, `1.5` ADB (only when switched on). `ledeat` uses `/dev/mhi_DUN`, not USB. | `recon/modem_r01a06/*.log`; live fd check 2026-12-11 (`notes/suncomm_webui.md`) | PROVEN-LIVE |
| F3 | Our DTS part `hardware/08-modem-5g/dts/modem-5g.dtsi` **already enables** `&usbphy0` + `&usb` (host), but does not say "USB 2.0 only". The controller then waits for the disabled USB 3 PHY forever. | OpenWrt boot log `recon/dr10/ex/diag/boot_1/snap_180s_180s/dmesg.txt`: `platform 8a00000.usb: deferred probe pending: dwc3-qcom: failed to register DWC3 Core` | PROVEN-LIVE |
| F4 | The fix is known: the mainline Exigo D50 5G (same SoC, same modem family) adds `phys = <&usbphy0>; phy-names = "usb2-phy"; qcom,select-utmi-as-pipe-clk;` ("USB 2.0 only: no USB3 PHY, so clock the pipe from UTMI"). The kernel driver supports that property (`dwc3-qcom.c` `dwc3_qcom_select_utmi_clk`). | build tree `openwrt-nss`: `target/linux/qualcommax/dts/ipq5018-exigo-hub-d50-5g.dts`, `linux-6.18.64/drivers/usb/dwc3/dwc3-qcom.c` | PROVEN-OFFLINE |
| F5 | All drivers are already in the image: `kmod-usb-dwc3(-qcom)`, `kmod-usb-xhci-hcd`, `kmod-usb3`, `kmod-usb-serial-option` (knows RM520N `0x2c7c:0x0801`: DIAG 0x30, NMEA 0x40, AT 0/0), M31 PHY built in (`CONFIG_PHY_QCOM_M31_USB=y`). No new package needed for the ports. | `recon/openwrt_build_main/images_nss_public/*.manifest`; kernel `.config`; `option.c` lines 1281–1283 | PROVEN-OFFLINE |
| F6 | The M31 PHY driver asks for a `vdd` supply but falls back to a dummy regulator if none is given; stock gives none → no regulator needed ("VERIFY vbus" note in the dtsi can be closed after the test boot). | `phy-qcom-m31.c` line 306 (`devm_regulator_get`) | INFERRED (confirm on test boot) |
| F7 | **Name risk:** `qmi_wwan` also claims the RM520N on USB (`QMI_MATCH_FF_FF_FF(0x2c7c, 0x0801)`, interface 4 = USB data) and would create a second `wwan` network device. Whichever appears first gets `wwan0`; 15 files/scripts in the build expect `wwan0` = PCIe data link. `qmi_wwan` is in the image only because `uqmi` (rescue tool) depends on it; it is auto-loaded by `/etc/modules.d/usb-net-qmi-wwan`. | `qmi_wwan.c` line 1097; `package/network/utils/uqmi/Makefile` DEPENDS; `grep -rl wwan0 hardware/` | PROVEN-OFFLINE |
| F8 | OpenWrt's ModemManager reads udev-style rule files from `/lib/udev/rules.d` (77-mm-*.rules seen on the router), so a rule can mark the USB modem "ignore" while the PCIe modem stays in use. | router `ls /lib/udev/rules.d` 2026-12-11 | PROVEN-LIVE (rule support for `ID_MM_DEVICE_IGNORE` without udev: INFERRED, check on test boot) |
| F9 | OpenWrt has no `stty`/`microcom` on the router (`which stty` empty, BusyBox applet missing), so a tool to talk to a tty is needed. | router check 2026-12-11 | PROVEN-LIVE |

## Changes (4 small parts)
1. **DTS** — `hardware/08-modem-5g/dts/modem-5g.dtsi`, `&usb`: add
   ```dts
   phys = <&usbphy0>;
   phy-names = "usb2-phy";
   qcom,select-utmi-as-pipe-clk;
   ```
   and replace the "VERIFY vbus" comment with F1/F6. Run `hardware/assemble.py` + dt-schema check as usual.
2. **Keep `wwan0` for PCIe** — do not auto-load `qmi_wwan`: ship an empty `/etc/modules.d/usb-net-qmi-wwan` in
   `hardware/08-modem-5g/files/main/` (image files override package files). `uqmi` stays installed; for a USB-QMI rescue the
   driver can still be loaded by hand (`modprobe qmi_wwan`). Alternative if this is not enough: drop `uqmi` from the image.
3. **ModemManager ignores the USB side** — new file `hardware/08-modem-5g/files/main/lib/udev/rules.d/78-mm-suncomm-usb-ignore.rules`:
   ```
   ACTION!="add|change|move|bind", GOTO="mm_suncomm_end"
   SUBSYSTEMS=="usb", ATTRS{idVendor}=="2c7c", ATTRS{idProduct}=="0801", ENV{ID_MM_DEVICE_IGNORE}="1"
   LABEL="mm_suncomm_end"
   ```
   Only USB devices match; the PCIe modem has no USB parent and is not affected.
4. **Tool to talk to the port** — enable BusyBox `microcom` + `stty` in the image config (a few KB), so `o2 at` uses the same
   command on both firmwares. Toolkit: in `sc_at.py`, OpenWrt prefers `/dev/ttyUSB2` when it exists (mode `tty`), else
   `mmcli --command` (debug mode), else explains.

## Test plan (usual spare-slot loop; router writes only by the approved guarded method)
Build the NSS image with parts 1–4 → spare slot → restart into it → checks from the PC (read-only) → back.
| Check | Pass when |
|---|---|
| USB controller | `dmesg`: no "deferred probe pending" for `8a00000.usb`; `new high-speed USB device ... 2c7c:0801` |
| Ports | `ls /dev/ttyUSB*` shows 0–3; `cat /sys/bus/usb/devices/1-1:1.2/ttyUSB*` exists |
| Data link unchanged | `lsmod` has no `qmi_wwan`; `ip link` shows only `wwan0` from MHI; `mmcli -L` lists **one** modem with the same ports as before (`wwan0mbim0`, `wwan0at0`); 5G connected; speed test as before |
| AT on USB | `printf 'ATI\r' | microcom -t 2000 /dev/ttyUSB2` → `Quectel RM520N-GL`; `o2 at "AT+CSQ"` works **without** debug mode |
| Stability | 30 min soak (signal logger, ping), one restart; no new kernel warnings, CPU/IRQ load unchanged |
| Rollback | back to stock as usual; nothing in the modem is changed by P7 (no `usbcfg`/NV change) |

## Risks and what protects against them
| Risk | Protection |
|---|---|
| USB data device steals `wwan0` | part 2 (no `qmi_wwan` auto-load); check "only wwan0 from MHI" |
| ModemManager takes the USB modem as a second modem | part 3 (ignore rule); check `mmcli -L` = 1 modem |
| USB does not start (PHY/clock) | same lines as the mainline Exigo D50 board; failure = only no ttyUSB, data path unaffected |
| Shared modem state | the USB AT port and the PCIe link are two doors to the same modem: settings sent by AT apply to the data link too (same as on stock) |

## Later, made possible by P7 (not part of it)
- P1/P2/P3/P6 LuCI pages can use `/dev/ttyUSB2` instead of ModemManager debug mode.
- Modem ADB (interface 1.5) needs the modem's `usbcfg` ADB flag; that is a modem setting change → separate owner decision.
- DIAG on `ttyUSB0` as a second route for QCSuper (MHI `wwan0qcdm0` already works).

## Result: round p8a, 2026-12-11 23:13–23:25 (owner-approved auto test, guarded spare-slot method)
Image `images_nss_public` built 2026-12-11 23:11 (sysupgrade sha256 5a043e8c…), output `recon/p8a/` (private).
| Check | Result | Evidence |
|---|---|---|
| USB controller starts (no "deferred probe") | `xhci-hcd … io mem 0x08a00000`, `usb 1-1: new high-speed USB device` at 8.3 s | `recon/p8a/extra_before.txt` — PROVEN-LIVE |
| Modem USB serial ports | `/dev/ttyUSB0`–`ttyUSB3` (option driver, interfaces 1.0–1.3); `ttyUSB2` = interface 1.2 (AT) | same — PROVEN-LIVE |
| `qmi_wwan` stays out, `wwan0` stays PCIe | `lsmod`: option/usb_wwan/usbserial only, no qmi_wwan; `ip link`: only `wwan0` (MHI) | same — PROVEN-LIVE |
| ModemManager sees one modem | `mmcli -L`: one `[quectel] RM520N-GL` (closes F8 "INFERRED") | same — PROVEN-LIVE |
| 5G data | DATA OK 63 s after boot; ping 1.1.1.1 0 % loss | `recon/p8a/round.txt`, black box `ex/diag/boot_1` |
| Diagnostic page backend (P8) | rpcd object `modem-diag` registered, script 755, bad command refused; **bug:** every AT call answered "AT port busy" — BusyBox `flock` has no `-w`. Fixed (retry `flock -n`, 5 s), PC-tested; real-modem check = round p8b | — |
Pre-round: boot settings (APPSBLENV) were not zeros (`d41a16b4`, install env with fb_fell=yes left from the 01:31 visit) → the round's preflight stopped with nothing written; zeros restored with the guarded method (read-back fcd6bcb5), round re-run. Router back on stock, zeros env at 23:24:36.

## Result: round p8b, 2026-12-11 23:27–23:38 (fixed P8 backend run from RAM `/tmp/md` on OpenWrt)
| Check | Result |
|---|---|
| `info` | port `/dev/ttyUSB2`, Quectel / RM520N-GL / RM520NGLAAR01A06M4G, serial read (kept in `recon/p8b/` only) — PASS |
| `exec ATI` | full reply + OK — PASS |
| `exec AT+CSQ` | `+CSQ: 99,99` = normal on 5G SA (CSQ only reports LTE/3G; use AT+QENG="servingcell" for NR signal) |
| `exec AT+QNWINFO` | `"FDD NR5G","502152","NR5G BAND 28"` — PASS |
| `exec AT;id` | refused "invalid characters" — PASS |
| page file over HTTPS | served — PASS |
| ModemManager / data | still one modem; ping OK while the AT port was in use — PASS |
Evidence: `recon/p8b/extra_before.txt`, `round.txt` — PROVEN-LIVE. Router back on stock, zeros env 23:37:51. Remaining: rebuild with the fixed backend, then check the page through LuCI itself (rpcd-registered object).

## Result: round p8d, 2026-12-12 02:01–02:12 (final image with the Modem menu, guarded spare-slot method)
Image `images_nss_public` built 2026-12-12 02:00 (sysupgrade 30,822,656 bytes; sha256 begins `0d5406357ee515af`); image check `recon/p8d/verify.txt`: all 12 P7/P8/Modem files present, rpcd script 755, microcom/stty/flock/jshn present. Output `recon/p8d/` (private) — PROVEN-LIVE.
| Check | Result |
|---|---|
| rpcd object `modem-diag` | registered with all 14 methods (read: info, status, bands_get, cell_get, sms_list, ttl_get; write: exec, bands_set, bands_restore, cell_set, cell_clear, sms_send, sms_delete, ttl_set) — PASS |
| `info` | `/dev/ttyUSB2`, Quectel RM520N-GL, RM520NGLAAR01A06M4G — PASS |
| `status` (5G info page) | real replies captured: QENG servingcell (NR5G-SA TDD, band n78, ARFCN 627360, PCI 364, RSRP -102, SINR 17, SCS 30 kHz), QCAINFO (PCC n78 + SCC n28), QNWINFO, QTEMP (17 sensors) — PASS; page parser checked against these exact replies on the PC |
| `bands_get` | LTE 31 bands, 5G SA n28:n78, NSA list = `0` (modem reports no NSA bands); current = capability (nothing locked) — PASS |
| `cell_get` | `QNWLOCK common/4g,0` and `common/5g,0` (no lock) — PASS |
| `sms_list` | works (0 messages) — PASS |
| `ttl_get` / `ttl_set` same value | on, 64, active in nft; saving 64 again → ok, still active — PASS |
| Input refusals | bad band list, non-numeric ARFCN, bad SMS path, EGMR — all refused — PASS |
| Two AT commands at the same time | both answered correctly (lock waits in turn) — PASS |
| Pages + menu | all 6 page files served over HTTPS; menu Modem → 5G info, Band lock, Cell lock, SMS, TTL, AT console — PASS |
| Modem / data | one ModemManager modem; ping 18–24 ms — PASS |
Router back on stock, boot settings zeros (read-back fcd6bcb5) at 02:12:09.
Display fixes made after this round (PC only, next build): 5G "DL bandwidth" code shown in MHz (12 → 100 MHz); temperature sensors that read 0 hidden; NSA group with list `0` shows "no bands" instead of a box "n0".
Still to test with the owner at home: applying a band lock / restore, a cell lock (incl. the 3-min auto-unlock), sending and deleting an SMS.

## Result: round p8e, 2026-12-12 04:02–04:14 (rebuild with the display fixes)
Image built 2026-12-12 04:01 (sysupgrade 30,822,656 bytes; sha256 begins `222cfe659fa2ef1e`); image check `recon/p8e/verify.txt` all present. Same checks as p8d, all PASS with identical results (only the order of the two simultaneous AT replies differed). Router back on stock, zeros env (read-back fcd6bcb5) 04:13:31. This is the current final image — PROVEN-LIVE (`recon/p8e/`).

# Final (flashed) image — features, buttons, lights, IPv6, UART

Prepared 2026-11-29 (evening, helper agent, PC-only work, nothing installed on the router). The RAM-test image stays minimal. Everything here goes into the image that gets flashed **after** the RAM test passes.

| File | What it is |
|---|---|
| `features.config` | ready `.config` fragment with the owner's chosen features |
| `signal-leds.sh` | script for the front 5G / 4G lights (draft, tested on the PC with fake lights) |
| `ipv6.md` | IPv6 for LAN devices: 3 methods with exact commands and tests |
| `uart_j45.md` | how to find the J45 serial pins safely with a multimeter |
| `files/etc/uci-defaults/99-suncomm-firstboot` | first-boot settings template (`__SSID24__`, `__SSID5__`, `__WIFIKEY__` are filled in at packaging time, never in git); tx power note (stock = 27/24 dBm) |
| `files/etc/init.d/signal-leds` | procd service for `signal-leds.sh` |
| `files/usr/sbin/suncomm-selftest` | read-only health check of the installed system (PASS/WARN/FAIL per part) — used by [POSTFLASH_TESTS.md](../POSTFLASH_TESTS.md) |
| `files/etc/init.d/wifi24-late` | **required**: starts the 2.4 GHz Wi-Fi at 130 s uptime. Proven 2026-12-01: an early 2.4 GHz start resets the board silently (runs 8/8b); with this script the AP came up at 137 s and ran stable (run 8f). Must be executable (chmod 755); the image build enables it automatically |

**Packaging note (2026-12-01):** `openwrt_build_final.sh` adds `features.config` only. Before the real install build, copy `final-image/files/.` into the build tree `files/` (fill the placeholders from the owner's private values, `chmod 755 files/etc/init.d/*`), like `openwrt_build_ramtest2.sh` does for the test files.

---

## 1. Features (`features.config`)
All package names were checked on 2026-11-29 in our own OpenWrt **main** build tree (feeds indexes of volume `openwrt-main`). Every name exists. Evidence: `recon/agent_20261129/pkgcheck_result.txt` and `pkgdeps_result.txt`.

| The owner's feature | Packages | Extra flash (approx.) | Notes |
|---|---|---|---|
| SQM (no lag under load) | sqm-scripts, luci-app-sqm, kmod-sched-cake, kmod-ifb | 0.4 MB | uses nftables + cake on the modem link (`wwan0`). Set download/upload to ~85–90 % of measured speed |
| Modem page | modemmanager, luci-proto-modemmanager (+ glib2, dbus, libmbim, libqmi) | **4.0 MB** (the biggest) | see §2: **must set `allowedmode 5g`** |
| Auto-reconnect | watchcat, luci-app-watchcat | 0.01 MB | use mode "restart interface" (wwan) first, "reboot" only as a last step |
| Encrypted DNS | https-dns-proxy, luci-app-https-dns-proxy (+ libcurl, c-ares) | 0.5 MB | works with the normal dnsmasq; pick Cloudflare or Quad9 |
| Data usage per device | nlbwmon, luci-app-nlbwmon, kmod-nf-conntrack-netlink | 0.1 MB | stores the database in RAM by default (lost on reboot); can be pointed at flash later |
| Graphs | luci-app-statistics, collectd + modules rrdtool, interface, cpu, load, memory, thermal, iwinfo, uptime | 0.35 MB | WiFi graphs use **iwinfo**. `collectd-mod-wireless` left out: it reads the old `/proc/net/wireless`, normally empty on OpenWrt. Temperature graph needs the IPQ5018 thermal sensor in the kernel: check on the RAM boot (E9) |
| HTTPS web login | luci-ssl, px5g-mbedtls | 0.01 MB | makes a self-signed certificate; the browser warns once |
| Ad blocking | adblock, luci-app-adblock (+ gawk, coreutils-sort) | 0.7 MB | works with dnsmasq; blocklists live in RAM (a few MB to tens of MB, OK with 512 MB) |
| **Total** | | **≈ 6 MB** | build 2 sysupgrade = 24.3 MB, slot limit ≈ 58 MB → **fits, ≈ 30 MB** |

Sizes come from the OpenWrt 24.10.4 aarch64_cortex-a53 package lists (compressed size ≈ flash cost), minus what build 2 already has (`size_estimate_result.txt`). OpenWrt main may differ by ±10 %.

RAM use when running (estimate): ModemManager ~8–12 MB, collectd ~3 MB, adblock + dnsmasq lists ~10–50 MB, nlbwmon ~2 MB. That is fine with 512 MB.

Known interactions:
- **https-dns-proxy + adblock:** both plug into dnsmasq. That is supported: adblock filters, then dnsmasq forwards to the encrypted proxy. Turn on one at a time and test.
- **SQM + no hardware offload:** OpenWrt has no Qualcomm NSS here. cake at ~200 Mbit/s costs some CPU on 2× A53. Measure with `mpstat` (E10).
- **sqm-scripts on main uses nftables.** The 24.10 package needed iptables; that is not needed here.

## 2. Modem: one manager only (ModemManager vs umbim/uqmi)
Build 2 drives the modem with **umbim** (`proto mbim`). The final image adds **ModemManager**, which brings the LuCI modem page, signal readings and SMS.
- **Rule: only one of them may use the modem at a time.** ModemManager opens every modem port (`/dev/wwan0mbim0`, `/dev/wwan0at0`, also USB `ttyUSB*`/`cdc-wdm*` if the USB side shows up). A second `proto mbim` interface or a script sending AT commands would fight with it.
- **Recommendation:** in the final image, the WAN interface = `proto modemmanager`. Keep `umbim`/`uqmi`/`luci-proto-mbim` installed but unused (≈ 100 KB) as a rescue path: `service modemmanager stop`, then a `proto mbim` interface.
- **Critical setting:** in our build tree, `modemmanager.sh` (lines 678–679) runs `mmcli --set-allowed-modes=any` when `allowedmode` is **empty**. That could undo your 5G-only lock stored in the modem. Always set:
  ```
  config interface 'wwan'
      option proto 'modemmanager'
      option device '/sys/devices/…/<modem PCI path>'   # from `mmcli -m any | grep device` on the day
      option apn 'yes'
      option iptype 'ipv4v6'
      option allowedmode '5g'      # keeps NR only; never leave empty
      option signalrate '10'       # lets the signal page / signal-leds.sh read values
      option lowpower '0'
  ```
  Evidence: `recon/agent_20261129/mm_proto_allowedmode.txt`. MM does not touch the band lock (`nr5g_band 28:78`) or the "NSA off" setting.
- **To check on a RAM boot before flashing (new item):** our modem shows up on PCIe with **Qualcomm** IDs (17cb:0308/5201), not Quectel's (1eac). ModemManager 1.24's Quectel plugin matches vendor IDs 2c7c/1eac **or** the vendor string "quectel" from an AT probe (`mm-plugin-quectel.c`). So it should still be picked via the AT port `wwan0at0` (DUN channel, present with patch 952). If not, the generic MBIM plugin is used (data works, fewer extras). Also check that `--set-allowed-modes=5g` is accepted over MBIM. If it fails, the interface stops with `MM_INVALID_ALLOWED_MODES_LIST`.
- If the modem also appears on **USB** (stock had `ttyUSB0/2`), ModemManager may see it twice. Watch `mmcli -L` on the RAM boot.

## 3. Buttons (proposal; the DTS belongs to the main session, not edited here)
| Button | GPIO | Stock (DT + `/etc/rc.button`) | OpenWrt key (proposal) | What it does on OpenWrt |
|---|---|---|---|---|
| Side **Reset** | **38** | `reset`, KEY_RESTART; held > 4 s → factory reset | **KEY_RESTART** (as in draft) | short press = reboot, hold ≥ 5 s = factory reset (`/etc/rc.button/reset`) |
| Front **MESH** | **29** | `wps`, KEY_WPS_BUTTON; script starts Qualcomm mesh pairing (`iwpriv … meshing 1` for 120 s / `ledemesh`) | **KEY_WPS_BUTTON** (as in draft), label "wps" (or "mesh", cosmetic) | runs `/etc/rc.wps/*`. Our `wpad-basic-mbedtls` has WPS compiled out (`#CONFIG_WPS=y` in hostapd-basic.config), so it **does nothing harmful**. Same choice as the sibling AlwayLink M01K43 port. Alternative: `BTN_1` + own `/etc/rc.button/BTN_1` if the owner wants it for something else (e.g. switch the front lights off) |
| Back **LIGHT** | **23** | `rfkill`, KEY_RFKILL; toggles logo blue/red | **BTN_0** (already, proven by press test) | toggles the logo light (`files/etc/rc.button/BTN_0`) |

**Conclusion: the draft DTS is already correct** (38 = reset, 29 = wps/MESH, 23 = BTN_0). No change needed. Evidence: stock DT lines 2523–2548; stock `rc.button/wps` = mesh pairing. Note: the stock *pinmux* node names swap 23/29 ("wps_button" = gpio23, "rfkill_button" = gpio29), but the key nodes, which the kernel uses, say 29 = wps and 23 = rfkill. The LIGHT press test (GPIO 23 → rfkill event) confirms that the key nodes are right. Reset and MESH are still not press-tested (E8, on the RAM boot).

## 4. Front lights (`signal-leds.sh`)
**Stock logic (decoded 2026-11-29 from stock `/usr/sbin/ledeat`, ARM disassembly):**
- 5G light: from `AT+QENG="servingcell"`, **RSRP ≥ −89 dBm → blue, below → orange**, no 5G cell → off.
- 4G light: from `AT+CSQ`, value > 1 → blue, ≤ 1 → orange. In 5G-SA, CSQ answers `99,99` ("unknown"), and 99 > 1, so the 4G light is simply **always blue**. That explains what the owner saw.
- Logo light: blue = internet online, red = offline (lmonitor events), unless switched off with LIGHT.
- Your RSRP is about −102 to −105 dBm, so stock shows **orange** for 5G almost all the time, even when SINR (17–21 dB) and speed are good.

**OpenWrt script behaviour:**
- 5G light: RSRP from ModemManager (`mmcli -m any --signal-get -K`, keys `modem.signal.5g.rsrp` / `.snr`). Blue if RSRP ≥ `RSRP_GOOD` (default −89 = stock) and, optionally, SINR ≥ `SINR_GOOD`. Orange otherwise, off with no 5G.
  - Suggestion: `RSRP_GOOD=-100`, `SINR_GOOD=10` (the M01K43 OpenWrt fork uses −100). Then blue means "this link is fine", which matches your speeds.
- 4G light (the owner's wish): **blue = internet works** (ping 1.1.1.1 / 8.8.8.8 every 30 s), orange = modem present but no internet, off = no modem.
- Logo: left to the LIGHT button by default (`LOGO=0`). `LOGO=1` copies stock (blue online / red offline) and respects a flag file `/tmp/logo_off`. The BTN_0 script would need to create/remove that file. That is a suggestion for the main session.
- Fallback without ModemManager: one read-only `AT+QENG="servingcell"` on `/dev/wwan0at0`, used **only when ModemManager is not running** (never both).
- Writes a light only when it changes; logs only colour changes (`logread -e signal-leds`).
- LED names follow Linux's rule color:function-enumerator from our DTS: `blue:wan-5`/`yellow:wan-5` (5G), `blue:wan-4`/`yellow:wan-4` (4G), `blue:status`/`red:status` (logo). A glob fallback is included. **Check with `ls /sys/class/leds` on the RAM boot.**
- PC test (BusyBox ash, fake lights + fake mmcli): RSRP −104 → 5G orange; −85 → blue; none → off; no internet → 4G orange. QENG parsing tested on a real capture (SA RSRP −104, SINR 17). Output: `recon/agent_20261129/signal_leds_test/result.txt`.

To install later (final image, not now): copy it to `files/usr/bin/signal-leds.sh` (chmod 755) plus a procd service:
```sh
#!/bin/sh /etc/rc.common
# /etc/init.d/signal-leds
START=99
USE_PROCD=1
start_service() {
	procd_open_instance
	procd_set_param command /usr/bin/signal-leds.sh
	procd_set_param respawn
	procd_close_instance
}
```
Then turn off any `linux,default-trigger` on these 4 LEDs (the DTS has none today) and on any `/etc/config/system` LED sections for them.

## 5. IPv6 → `ipv6.md`; UART → `uart_j45.md`

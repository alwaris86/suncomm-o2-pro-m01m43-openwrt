# N4-auto run 6: plan for the added tests

**Script:** `notes/tools/n4auto/n4auto.sh`. Run 5's script is kept unchanged. Run 6 adds steps between the existing
"extras" block and the final checkpoint, plus a button log that is installed at boot.

**Status:** prepared on the PC only. Checked with `sh -n` in dash and BusyBox ash, plus mock runs in WSL. The mock
runs used stub tools (`mmcli`, `ip`, `uci`, `ubus`, `mdio`, a fake GPIO sysfs) inside an empty network namespace. Not
yet run on the router.

## Optional switches (files in the RAM image, so the coordinator decides at build time)
| File | Effect |
|---|---|
| `/etc/n4/n4auto.conf` | Only plain `N4_*=value` lines are read (parsed with `grep` + `eval`, so a broken file cannot stop the script). Known names: `N4_RESETTEST=1` (runs E3b), `N4_TS_KEEP` (seconds, default 300), `N4_SETTLE`, `N4_NAND`, `N4_DL_URL1/2`, `N4_LIMIT` (1100), `N4_RESERVE` (90). |
| `/etc/n4/tailscaled.state` | Turns on the Tailscale live-access window. Without this file the step is skipped and logged. |

If neither file is in the image, run 6 does E6, E9, E7 and E8, skips E3b and skips Tailscale.

## Timeline (seconds after the script starts)
| t | Step | Typical | Limit used by the budget check |
|---|---|---|---|
| 0 | hard guard (1200 s), boot checkpoint, E8 button log armed | 15 | - |
| 15 | settle | 150 | fixed |
| 165 | p7 parts ×7 (+ a checkpoint after each) | 100 | 7×180 (no budget check, same as run 5) |
| ~270 | extras (iw per interface, crypto, system), then the new **checkpoint extras** | 100 | 130 per interface + 150 |
| ~385 | **E6** modem: wait for ModemManager, info, signal, connect, IP setup, pings, DNS, download, TTL check | 170 | checked in pieces (170 / 200 / 70 / 70 / 50) |
| ~555 | Tailscale start (optional) | 20 | 120 |
| ~575 | **E9** thermal + load 60 s | 70 | 75 |
| ~645 | **E7** Wi-Fi 5 GHz ch 128 HE80 + DFS wait (CAC) | 150 | 200 |
| ~795 | Tailscale window: hold until 300 s after "up" (shortened if time runs short) | ~60 | capped at limit − reserve − 60 (− 70 if E3b) |
| ~855 | disconnect + checkpoint | 20 | 60 |
| ~875 | **E3b** reset GPIO test (optional) | 40 | 70 |
| ~915 | final checkpoint, reboot | 30 | reserve 90 |

**Budget rule:** a run-6 step starts only if elapsed + its limit + 90 s ≤ 1100 s. Otherwise it is skipped, and the
skip is written to `run6_summary.txt`. The 1200 s hard guard is unchanged.

If the old parts use their worst-case times, the run-6 steps are skipped rather than overrunning.

## What each step proves, and which status-matrix items it closes
| Step | Output files | Proves | Matrix item(s) (box.part) / checklist |
|---|---|---|---|
| E8 buttons (armed at boot) | `buttons.txt`, `e8_buttons_setup.txt` | Every press of reset, MESH/wps and LIGHT/BTN_0 is logged with uptime and press length. `reset` and `wps` only log (no reboot, no factory reset). BTN_0 also runs its normal script (toggles the logo light). | leds.btnreset, leds.btnmesh / E8 (the owner must press each button during the run) |
| E6 / E6b | `e6_modem.txt`, `e6_bearer_kv.txt` | How many modem objects ModemManager shows (1 or 2), the modem itself, signal levels, and a simple-connect with APN `yes` and ip-type ipv4v6 | modem.mbim, modem.mm, modem.mhi952 / E6, E6b |
| E11 | `e6_net.txt` | The bearer's IPv6 address, plus `accept_ra=2` and `ip -6 addr/route`: does the carrier send a /64 (router advertisement) | modem.ipv6 (OpenWrt side) / E11 (step 1 only; LAN delegation is a later test) |
| E11b | `e6_net.txt`, summary line | The real data netdev name (bearer `interface`), whether it matches `oifname "wwan*"`, and that the `suncomm_ttl` chain is loaded after `fw4 reload` | modem.ttl / E11b (the TTL value on the wire still needs tcpdump) |
| E10 | `e6_download.txt`, summary | A timed 10 MB HTTP download (HTTPS fallback): bytes, seconds, Mbit/s. A second rate is measured from rx_bytes during the 60 s load. | soc.perf (partial: one stream, no NSS) / E10 |
| Tailscale (optional) | `ts.txt`, `ts_daemon_tail.txt` | Live remote access to the RAM-test OpenWrt over 5G (the coordinator can SSH in for ~5 min) | sw.tailscale (live) |
| E9 | `e9_thermal.txt` | All thermal zones every 5 s for 60 s with 2 busy loops plus a download loop; cpufreq governor, frequencies and time_in_state; trip points | soc.thermal / E9 |
| E7 / E7b / E7c | `e7_wifi.txt` | Which radios exist and the `wifi status` (keys masked). 5 GHz AP on ch 128 HE80 country MY, WPA2 with the same test key as the 2.4 GHz test AP. hostapd status is polled every 5 s up to 90 s (DFS → ENABLED = CAC passed). Also logged: DFS/radar log lines, `iw phy channels` (DFS state per channel), `iw survey dump` | wifi.w24, wifi.w5, wifi.dfs, wifi.survey, wifi.caldata, wifi.bdf, wifi.wmac (MAC visible in `iw dev`) / E7, E7b, E7c |
| E3b (optional) | `e3b_reset.txt` | Which GPIO (33 or 39) resets the RTL8367S, using a marker register. Also checks that the WAN PHY is still visible after the GPIO 39 pulse. | eth.swreset (+ eth.wanaddr evidence) / E3b |

All new results go into the NOR summary before the long dmesg sections: `run6_summary.txt` comes right after
"checkpoints", and the first 12 KB of each run-6 file come before the dmesg greps. The existing size cut removes text
from the end, so the run-6 results survive inside 64 KiB.

## Method choices
- **Manual 5G setup instead of the netifd `modemmanager` protocol.** That protocol can call `--set-allowed-modes`,
  and changing the modem's settings is forbidden. The manual path is: simple-connect, read the bearer data with
  `mmcli -b <path> -K`, run `ip addr add` and `ip route replace default dev <netdev>` (a raw-IP link needs no
  gateway), and point resolv.conf at the bearer DNS for the duration of the test. Everything is undone before
  `--simple-disconnect`. The netifd path is tested later on the final image.
- **Masking.** IMEI, own number, ICCID and IMSI, any 14–20 digit number, and JSON `"key"` values are masked in every
  run-6 output. The test Wi-Fi key is only read from uci and is never written to a result file.
- **Download.** The first URL is plain HTTP (`speedtest.tele2.net/10MB.zip`): it needs no certificate and no correct
  clock. The fallback is `https://proof.ovh.net/files/10Mb.dat` (ca-bundle and libustream-mbedtls are in the image).
- **Tailscale.** A separate `tailscaled` is started in userspace-networking mode with its own socket, after the image's
  own service is stopped. The command is `up --reset --accept-dns=false --hostname=suncomm-o2-ramtest`. The script
  never runs `tailscale logout`.
- **E3b marker (no guessing about scratch registers).** The test unbinds the switch driver first, so it cannot use the
  bus at the same time. It then talks to the switch through MDIO address 0x1d with the Realtek indirect protocol (the
  same one realtek-mdio and the vendor driver use). Safety gate: the driver's own chip-ID sequence must return
  0x6642, otherwise there are no writes and no pulses.
  - **Read-only markers:** registers the driver programmed (MAC_FORCE(6), FORCE_EN(6/7), SDS0_MISC). A chip reset
    returns them to their defaults.
  - **Written marker:** 0x12C2 (MAC_FORCE of port 2) is set to 0x0046, only if FORCE_EN(2) reads 0. Port 2 has no
    socket, and a force value without its enable bit does nothing. The original value is restored if no reset
    happened.
  - **GPIO pulse:** only if the line reads high. Set output-high (no glitch), low for ~50 ms, high again, then restore
    the original direction.

## Risks
1. **ModemManager connect.** The only modem-side action is an MBIM connect/disconnect on APN `yes`, which is the same
   APN the modem already uses. No modes, bands or AT writes. Low risk: MM's enable step turns the radio on, which
   stock does anyway.
2. **Tailscale identity.** If the state file is a copy of stock's identity, the RAM test uses the same node key while
   stock is not running. The tailnet name changes to `suncomm-o2-ramtest` until stock logs in again.
   - On the ramtest the device keeps its usual Tailscale IP (<tailscale-ip>).
   - `--reset` drops the advertised routes only in the RAM copy.
   - The image has tailscale 1.104.6 and stock state comes from 1.104.7 (a small downgrade, not expected to matter).
   - SSH over the tunnel needs dropbear listening on all interfaces and a root password set in the image (the
     coordinator should check both).
3. **`wifi reload`** restarts the 2.4 GHz test AP for a few seconds.
4. **E3b**
   - Unbinding the DSA switch could hit a kernel bug. `PANIC_ON_OOPS` would then reboot to stock after 1 s, losing
     only the E3b result (checkpoint e6_down/e7_wifi was written before).
   - Pulsing GPIO 33 low for 50 ms could fight an external driver on that line. The stock reading suggests a pull-up,
     not a driver.
   - The `mdio … phy <addr> raw <reg> [val]` syntax has not been checked on the device's mdio-tools 1.3.2. If it is
     wrong, the chip-ID gate fails and nothing is written. `mdio -h` is recorded for the next run.
5. **Old parts can eat the time.** p7 parts and the extras have no budget check. On a slow run, the later run-6 steps
   (E3b first, then Wi-Fi) are skipped rather than the guard cutting the run off.
6. **Tool differences from the brief.** The image **does** contain `iperf3` (3.22.1), but there is no server to test
   against. It has **no `iwinfo` CLI** (only rpcd-mod-iwinfo, so `ubus call iwinfo …` is used), no `gpioset` (the
   legacy `/sys/class/gpio` is used if the kernel has GPIO_SYSFS, else E3b records "no pulses"), and no openssl.

## Before building run 6
- Copy `notes/tools/n4auto/n4auto.sh` to `recon/ramtest2/files/usr/sbin/n4auto.sh` (the private build input). This was
  not done, so run 5 is not disturbed.
- If wanted, add `recon/ramtest2/files/etc/n4/n4auto.conf` (e.g. `N4_RESETTEST=1`) and/or `etc/n4/tailscaled.state`.
  `openwrt_build_ramtest2.sh` copies any file under `files/`. It does not chmod them, which is fine for both.
- Tell the owner the window for button presses: any time after boot. Press LIGHT once, then MESH once, then reset
  short (<1 s) and long (~6 s). In this image the reset button only logs.

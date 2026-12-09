# Post-flash verification — "100 % compatible" checklist (after OpenWrt is installed in slot A)

Goal: prove every part works **from flash, for days**, before calling the port finished. Stock 3.4.2 stays in slot B
and the A/B fallback counter is armed during this whole period (3 failed starts → back to stock by itself).
Tools in the image: `suncomm-selftest` (one-shot check, read-only, prints PASS/FAIL per part) and
`suncomm-soaklog` (every 5 min to RAM, hourly summary to flash).

## Day 0 — first boot (about 1 hour, owner present for the physical items)
| # | Test | Pass when | Who |
|---|---|---|---|
| 1 | Boots from flash, `suncomm-selftest` | all PASS; `fb_count` reset to 0 (boot confirmed) | auto |
| 2 | Settings survive a reboot | a test file in `/etc` and a uci change still there after `reboot` | auto |
| 3 | 20 reboots in a row | 20/20 back on OpenWrt, 0 fallbacks, 2.4 GHz up every time (`wifi24-late`) | auto |
| 4 | LAN1 / LAN2 / WAN with cables | link up (1 G / 2.5 G as the partner allows), DHCP, `iperf3` ≥ 900 Mbit/s LAN↔LAN | owner + auto |
| 5 | Buttons Reset (short) / MESH / LIGHT | each press appears in `logread` (Reset short = no factory reset) | owner |
| 6 | LEDs | power, Wi-Fi, 4G/5G colours as designed | owner |
| 7 | Wi-Fi clients | phone on 2.4 + 5 GHz: internet, speed test, IPv6 address `2402:…` + test-ipv6.com 10/10 | owner |
| 8 | 5G | connected, 5G-only kept (`AT+QNWPREFCFG="mode_pref"` = NR5G), signal LEDs | auto |
| 9 | TTL / hop limit | forwarded TCP leaves with 64 (tcpdump) | auto |
| 10 | Speed A/B | same hour as a stock measurement; CPU with software flow offloading | auto |
| 11 | RAM | `memtester 64M 3` → all ok | auto |
| 12 | Tailscale | same node identity as on stock, remote access works | auto |

## Day 1–3 — soak (no one needs to be present)
| # | Watch | Pass when |
|---|---|---|
| 13 | uptime | no unplanned reboot in 72 h |
| 14 | free memory | no downward trend (< 10 MB drift) |
| 15 | temperature | max ≤ 75 °C |
| 16 | 5G | reconnects automatically after any drop; total downtime logged |
| 17 | NAND | `ecc_failures` 0, `bad_blocks` 0, corrected bits not growing fast |
| 18 | Wi-Fi | 0 firmware crashes, clients stay connected |
| 19 | kernel log | 0 warnings / oops / firmware crashes |

## Recovery drills (prove the safety net on the installed system)
| # | Drill | Pass when |
|---|---|---|
| 20 | `sysupgrade` to the same image, keep settings | boots, settings kept |
| 21 | Fallback: block confirmation 3 boots in a row | U-Boot switches to stock 3.4.2 by itself; switch back to OpenWrt afterwards |
| 22 | Power cut during normal use (pull the plug 3×) | boots OpenWrt each time, overlay intact |
| 23 | Change the temporary root password `admin` (LuCI → System → Administration, or `passwd`) | `suncomm-selftest` no longer warns |

When 1–23 pass: mark the port **"fully compatible"** in the status page and in the GitHub release notes.

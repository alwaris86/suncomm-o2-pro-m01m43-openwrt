# 10 · Lights and buttons

| LED | GPIO | Meaning in OpenWrt |
|---|---|---|
| Logo blue / red (status) | 40 / 44 | boot, running / failsafe, upgrade |
| Wi-Fi blue / yellow | 30 / 31 | Wi-Fi |
| 5G blue / yellow | 24 / 28 | 5G signal: blue = good, yellow = weak (`signal-leds`) |
| 4G blue / yellow | 46 / 45 | internet up |

| Button | GPIO | Action |
|---|---|---|
| Reset | 38 (active low) | short = restart, ≥ 5 s = factory reset |
| MESH / WPS | 29 | WPS key (logged) |
| LIGHT | 23 | toggles the logo light (`/etc/rc.button/BTN_0`); not rfkill, so Wi-Fi stays on |

All proven by the owner's press test (run 12c, 2026-12-01).

**Files:** `dts/leds-buttons.dtsi`, `files/base/etc/rc.button/BTN_0`, `files/main/etc/init.d/signal-leds`, `signal-leds.sh`.

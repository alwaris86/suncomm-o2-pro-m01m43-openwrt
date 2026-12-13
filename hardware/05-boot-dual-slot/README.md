# 05 · Start-up and the two slots (U-Boot 2016.01)

**What it is:** how the router chooses between OpenWrt and Suncomm. The boot chain is **never written**; only the
64 KB U-Boot settings block (NOR `0:APPSBLENV`) holds our start-up setting.

| Piece | What it does |
|---|---|
| Start-up setting `env_install_v2` (md5 7fdf7589…) | start OpenWrt from slot A; count each start (`fb_count`); after 3 starts without confirmation start Suncomm (`fb_fell=yes`) |
| `suncomm-bootok` | after 5 minutes with LAN, Wi-Fi and 5G up, writes `fb_count 0` (= "this start was good") |
| `suncomm-switch` + *System → Firmware switch* page | "Start Suncomm": sets `fb_fell=yes` and restarts |
| `uboot-envtools` (`fw_printenv`/`fw_setenv`) | reads/writes the settings block (64 KB sectors) |
| Original settings block | all zeros (md5 fcd6bcb5…) = router exactly as bought |

**Files:** `files/main/…` (bootok, switch script, web page), `config/main.config` (uboot-envtools).
Suncomm-side "Start OpenWrt" button: `notes/openwrt-port/stock-switch/`. Procedures: `notes/openwrt-port/FIRMWARE_SWITCH.md`,
`RESTORE_STOCK.md`, `REAL_INSTALL_PLAN.md`.

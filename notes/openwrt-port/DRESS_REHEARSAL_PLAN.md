# Dress rehearsal: the FINAL OpenWrt image from flash, then back to stock (2026-12-02)

**For the owner, in short:** we start the real final OpenWrt once from the spare flash slot, test everything with your own devices (Wi-Fi speed, internet, IPv6, the ASUS on the WAN socket), and then switch back to the normal Suncomm software. Stock 3.4.2 is not touched. The OpenWrt slot keeps the final image afterwards, so the real install later only needs the start-up setting written again.

This is the same method as install rehearsal v2 (proven 2026-12-01: 4 starts from flash, boot confirmation, fallback to stock), now with the real final image and your real settings.

## What is written

| Where | What | Undo |
|---|---|---|
| NAND slot A (physical 0x80000, stock name `rootfs_1`, the spare slot) | final factory UBI (`images_final/…squashfs-factory.ubi`), guarded `ubiformat`, kernel read-back = build | N5 (stock 1.5.2 back) whenever wanted |
| NOR `0:APPSBLENV` (64 KiB) | `env_install_v2` (md5 7fdf7589…), guarded write + read-back | zeros (md5 fcd6bcb5…) = original |
| Nothing else | BOOTCONFIG, U-Boot, ART, ledeinfo and stock slot B (3.4.2) stay untouched | — |

## Steps
1. **Before:** stock speed test on your PC (same spot, Speedtest + fast.com, 2 runs each), sent to me.
2. I write the image + start-up setting (guarded, read-back) and restart the router (+90 s, after you have the instructions).
3. OpenWrt starts from flash (start counter 1), applies the first-boot settings (same Wi-Fi name + password, LAN 192.168.100.1, 5G only, ASUS keeps 192.168.100.73), and confirms the boot (counter back to 0) only when LAN, Wi-Fi and 5G are all up, not before 5 min.
4. Your PC rejoins the Wi-Fi by itself (2–4 min after the restart; 5 GHz channel 128 needs a 60 s radar check).
5. **Tests:** you repeat the speed tests; I check over SSH: self-test, 5G link, IPv6 on the PC, the ASUS lease on the WAN socket, Wi-Fi details, temperature, memory.
6. **Back to stock:** I set `fb_fell yes` from OpenWrt and restart → U-Boot starts stock 3.4.2. On stock I write the zeros back (as after every test).

## If something goes wrong
- **OpenWrt starts but no Wi-Fi / no access:** switch the router **off and on 3 times, each time within 5 minutes of switching on** (the boot is only confirmed after 5 min AND when LAN, Wi-Fi and 5G are all up). The counter reaches 3 → stock starts by itself. Proven in rehearsal v2 (fallback after 3 failed starts).
- **OpenWrt does not start at all:** U-Boot counts each attempt; after 3 → stock.
- **Broken start-up setting:** U-Boot uses its defaults → stock.
- **Last resort:** rescue kit + NAND/NOR backups (never needed so far).

## Checks done on the PC before the rehearsal
- Final build OK, 0 packages missing; patches 950–956; DTS: headerless CPU port, RTL8221B WAN PHY, `0:APPSBLENV` the only writable NOR partition, stock slot B read-only.
- Packages: uboot-envtools (boot confirmation), kmod-dsa-notag, ModemManager, LuCI, Tailscale, watchcat, ath11k.
- First-boot files: suncomm-bootok, wifi24-late, signal-leds, suncomm-selftest, switch-port setup, settings (private copy).
- Temporary root password `admin` (H9): change it after the real install.

## Dress rehearsal 1 result (2026-12-02 20:09–21:54)
- Final image started from flash; ASUS internet over the WAN socket; IPv6 on the owner's PC; LAN 192.168.100.1. **Wi-Fi networks were disabled** (OpenWrt main default_radioN disabled=1) → fixed in the first-boot settings. **3× off/on did not return to stock** (old 120 s confirmation) → confirmation now ≥ 5 min and conditional. The owner pressed Reset (OpenWrt factory reset; settings re-applied). Speed on OpenWrt 66–72 vs stock 265–410 Mbit/s → wwan0 backlog drops (run 27) → sysctl + RPS in the image. Return to stock via `fw_setenv fb_fell yes` worked.
- **On OpenWrt the Reset button = factory reset** (hold) — do not press it during tests.

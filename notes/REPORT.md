# Suncomm O2 Pro (M01M43) → OpenWrt: project report

Status on **1 December 2026, early morning** (after the cable-free OpenWrt test runs 1–8f). Written for the owner. Plain English; the technical evidence is in `findings.md`, `software_ramboot_plan.md`, `PREFLASH_CHECKLIST.md` and `recon/`.

---

## 1. Short answer

- **OpenWrt is not installed. Stock 3.4.2 runs from slot B as before**, and it came back by itself after every test.
- **OpenWrt has already started on your real router, without any cable.** We put a test copy in the spare slot (slot A), set the bootloader to use it **once**, and the router restarts into OpenWrt. Any power cut, crash or freeze → the router goes back to stock automatically (proven 7+ times, and the hardware "watchdog" timer was proven to force a restart).
- **What works on OpenWrt (measured on the router, runs 3–7):**
  - flash memory (NAND) read and write, also readable by stock afterwards;
  - the LAN switch (newer chip model, fixed with our patch 955), 2.5 Gbit/s link to the main chip, ports LAN1, LAN2 and WAN created;
  - the 5G modem: switched on (pin 27), connected to the operator, **IPv4 + IPv6 /64** internet, TTL rule active;
  - 5G download **77–84 Mbit/s with 4 connections** (26–27 Mbit/s on one; stock does 160–240 Mbit/s with many connections), CPU almost idle; plain HTTP and HTTPS both work;
  - 5 GHz WiFi on radar-check channel 128 (the required 60 s radar check passed);
  - temperature max 63–64 °C under full load;
  - a 64-bit kernel starts from this 2016 bootloader (was an open question).
- **2.4 GHz WiFi:** works and stays stable when it starts about 2 minutes after power-on (run 8e: 13 minutes with everything else running). Starting it in the first 30 seconds made the router restart (runs 8, 8b), so the final image starts it at 130 seconds (small script, **proven in run 8f**: up at 137 s, then stable); cables in LAN/WAN and button presses (these need your hands; on hold as you asked), multi-connection speed.
- **A complete flash backup exists, has been checked twice, and you have copied it** (please confirm it is in two places, see §6).
- **No blocker has been found.** Secure boot is off (proven by the fuse and by the bootloader code).
- **The serial (UART) adapter is no longer needed for testing.** It is still recommended as a safety tool before the final install.

## 2. What the router is (confirmed facts)

| Part | Fact |
|---|---|
| Main chip | Qualcomm IPQ5018, 2 cores at 1.0 GHz, 512 MB RAM. Board "M01M43 V1.2", type `AP-MP03.5-C1` (same as GL.iNet B3000 / Yuncore AX830) |
| Maker | Very likely built by **AlwayLink** (Shenzhen), who make the M01K43 5G CPE. OpenWrt already supports that one (different main chip). Same `ledeinfo` partition, same 192.168.100.1, same recovery server address 192.168.2.88, same 3 buttons |
| Flash | 4 MB NOR (boot chain, **no spare copy**) + 128 MB NAND (GigaDevice GD5F1GQ5REYIG, photo ✓) with two firmware slots: slot A (old stock 1.5.2 until 30 Nov; now the OpenWrt RAM-test image, to be restored) and slot B (current stock 3.4.2, active) |
| Bootloader | U-Boot 2016.01, full build, 1-second key stop, can start a 64-bit kernel (code present), **secure boot off** |
| Sockets (back, left → right) | LIGHT button, **LAN2** (switch port 0), **LAN1** (switch port 1), **WAN** (switch extension port 7, **2.5 Gbit/s** via a separate Realtek 2.5G chip at address 6: **RTL8221B-VB-CG**, identified by software (ID 0x001cc849, read on stock and on OpenWrt) although its marking is hidden under a thermal pad), 12 V. Switch ports 2–4 have no socket. Cable tests 2026-11-29 |
| LAN switch | Realtek **RTL8367S-VB** ("RTL8367SC" marking, "family D", chip ID 0x6642), linked to the main chip at 2.5 Gbit/s |
| Front panel | MESH button, power light, WiFi, 4G and 5G lights (blue = good, orange = weak). Top 5G logo light (blue/red) |
| Lights → chip pins | 5G: 24 blue / 28 orange · 4G: 46 / 45 · WiFi: 30 / 31 · logo: 40 blue / 44 red · power: fixed. Confirmed by your eyes + registers |
| Buttons → chip pins | side **Reset = 38**, front **MESH = 29**, back **LIGHT = 23** (LIGHT proven by your press test; Reset/MESH from the stock files) |
| WiFi | 2.4 GHz built into the IPQ5018 + 5 GHz QCN6122. Stock: 5 GHz on channel 128 (radar-check channel), 160 MHz |
| 5G modem | Quectel RM520N-GL on PCIe (+ USB), firmware RM520NGLAAR01A06M4G, **locked to 5G only (your choice, kept)** |
| Operator | Yes (502/152), 5G SA, n78 + n28. The operator moves the router between two n78 carriers (normal load-balancing) |
| Signal | RSRP −101 to −105 dBm, SINR 17–21 dB |
| Speed / CPU | Downloads 160–210 Mbit/s; stock CPU peak only 15–21 % (Qualcomm hardware acceleration) |
| Temperature | Router 58–67 °C, modem 53–56 °C. First thermal limit 70 °C |
| Open network ports | Only SSH (22), DNS (53), web (80) |
| Security of stock | Old software (2015–2016 base, kernel 4.4), many known CVEs, old SSH ciphers |

## 3. The important discoveries of this project

1. **Switch chip is family D (RTL8367S-VB).** Standard OpenWrt rejects it, which would mean dead LAN sockets. Fixed with patches by gusfm (kuncy7 fork, tested on the sister board TP-Link EX511 v2). They are in our build.
2. **OpenWrt branch must be "main" (kernel 6.18).** The stable branch lacks the switch-link support this chip needs.
3. **The WAN socket is special.** It is a 2.5 Gbit/s port behind a second link of the switch, which the patch did not support.
   - The stock driver was taken apart: it sets up the link on "SerDes 1", and the 2.5G chip sits at address 6.
   - New patch 953 adds this (compiles cleanly); patch 954 adds the matching speed-limit and bypass settings (written, compile test after build 3). Neither is tested on the router yet (RAM test).
4. **Modem driver fix (patch 952).** Our modem reports Qualcomm IDs instead of Quectel's. Without the fix, OpenWrt would have had no PCIe data path for the modem. Fixed in build 2.
5. **Bootloader read by disassembly:**
   - It asks the security fuse; ours says "not secured", so it boots unsigned images.
   - Its network recovery (`bootrecovery`) only runs when typed on the serial console. No button triggers it. **Never type it** (it rewrites the bootloader).
6. **Fake-MAC trap avoided.** This U-Boot can force MAC 00:11:22:33:44:55; our device file leaves out the alias that triggers it.
7. **`ws223` is an anti-clone chip.** Only the stock kernel talks to it.
8. **Boot-slot switch is one byte** (BOOTCONFIG byte 0x80: 1 → 0). OpenWrt's own helper was tested on copies and gives the identical result.
9. **TTL / hop-limit 64 kept (your choice)** for IPv4 and IPv6. Stock only did IPv4; OpenWrt will do both.
10. **IPv6 for your devices failed on stock.** Devices got addresses, but the 2016 software never learned where they are, so replies went back to the modem. Three fixes for OpenWrt are written (`final-image/ipv6.md`). A new, simpler one (put the operator's /64 block directly on the LAN) is now the first choice.
11. **How the stock lights decide colours** (decoded from the stock program `ledeat`):
    - 5G is blue only if the signal is **−89 dBm or better**, otherwise orange. With your typical −102 dBm, it shows orange even though the speed is fine.
    - The 4G light is blue almost always, because the modem answers "unknown" for 4G signal and stock counts that as good.
12. **LIGHT button = logo light.** Stock calls it "rfkill". On OpenWrt that name would switch the WiFi off, so we use a neutral key code.
13. **Testing without a cable (30 Nov).** A one-time bootloader setting plus the spare slot lets OpenWrt start once and then fall back to stock. Results are written to the spare slot and to the bootloader settings area, and read back from stock.
14. **Flash error-correction must be level 8** (OpenWrt guessed 4 → read errors in run 3). Fixed; both directions proven (run 4–5).
15. **Switch chip revision 0x0050** was missing from the driver's list → no LAN ports in run 3–4. Patch 955 fixed it (run 5).
16. **The modem is powered by pin 27**, and the stock bootloader turns it off. OpenWrt now turns it on itself (run 6).
17. **5 GHz calibration file name** must be `b00a040` (run 5 finding, fixed in run 6).
18. **Switch reset is pin 39** (pin 33 is not), proven by a marker test in run 6. Now in the device file; run 8 checks it.
19. **Unused flash areas are empty** (the end of both flash chips is erased), read by the bootloader itself without a cable.

## 4. The OpenWrt test images

| File (in `recon/openwrt_build_main/`) | Purpose |
|---|---|
| `images_ramtest2/…-initramfs-uImage.itb` | **the self-running test image** used in runs 3–8: starts from the spare slot once, runs all checks by itself, saves the results, restarts into stock |
| `images/…-suncomm_o2-initramfs-uImage.itb` | RAM test over UART or network (not needed any more, kept) |
| `images_fallback1g/…` | the same with a 1 Gbit/s switch link (not needed: 2.5 Gbit/s works) |
| `…-squashfs-factory.ubi` / `…-sysupgrade.bin` | for the real install **later**. Do not use before the checklist is complete |

Inside the test image: OpenWrt main, Linux 6.18.64, the web page LuCI, our device file, the switch driver with the family-D patches, modem drivers + fix 952, WiFi files from your own router, Tailscale, TTL rule, and test tools (iperf3, tcpdump, ethtool). Checksums are in `SHA256SUMS`.

**Final image (after the RAM test):** your chosen features are prepared as a ready list (`openwrt-port/final-image/features.config`). It adds SQM, modem page (ModemManager), auto-reconnect, encrypted DNS, data use per device, graphs, HTTPS login and ad blocking: about **6 MB** more, so the image is still only about half of the slot. One safety setting was found: the modem-page software must be told "5G only" (`allowedmode 5g`), otherwise it would reset the modem to "any".

## 5. What is still unknown

| Question | How we answer it |
|---|---|
| Does the 2.4 GHz WiFi network start? | **Yes** — solved. The final image starts it about 2 minutes after power-on (proven in run 8f) |
| Why plain-HTTP downloads were refused | **Solved**: only one test website refuses; other HTTP sites work (run 8e) |
| Does the driver use the switch reset pin 39 correctly? | **Yes** (run 8) |
| Does the **WAN socket** work with a cable (patches 953/954)? | A test run with the ASUS cable in WAN (**needs you; on hold**) |
| Do LAN1/LAN2 pass traffic with a cable? | Same, cable in LAN1 then LAN2 (**on hold**) |
| Do Reset / MESH / LIGHT buttons work on OpenWrt? | Press them during a test run (**on hold**) |
| Transmit power vs Malaysian limit | **Same as stock**: 2.4 GHz 27 dBm, 5 GHz 24 dBm on both (set by the WiFi firmware). The general Malaysian table says 26 / 23 dBm; the final image keeps the stock power unless you prefer the lower values |
| ModemManager "5G only" setting live | A later run (needs your OK to explain first) |
| Which IPv6 method for your devices (LAN prefix / relay / NAT66)? | On the final image |

## 6. What the owner needs to do or decide

**Done today (thank you):** PCB photos, light colours, socket count and cable test, LIGHT button test, mtd_backup copied, DMZ decision (drop), TTL decision (keep), feature list, ASUS on LAN1/LAN2 for now.

**To do (no rush, before any flashing):**
1. Confirm the backup folder `mtd_backup/` is in **two** places (e.g. USB stick + cloud) and still opens.
2. When you are home and ready: the cable and button tests (on hold until you say so).
3. Optional photo: a close-up of J45. (The chip under the white pad is already identified by software: RTL8221B-VB-CG.)
4. A new strong admin password for OpenWrt, and the list of devices / fixed IPs you rely on.

**To decide:**
1. A cheap **SPI flash programmer + clip** as insurance for the boot chip (recommended, optional).
2. The **slot-switch rehearsal** (stock 3.4.2 → old 1.5.2 → back) — only after slot A is restored (N5).
3. **5G light rule on OpenWrt:** keep stock's −89 dBm (mostly orange for you), or use −100 dBm + SINR 10 (blue when the link is fine)? The 4G light = "internet works" (your wish) is already the default in the script.
4. **IPv6 order:** try the new "LAN prefix" method first, then relay, then NAT66?

## 7. Risks and how they are handled

| Risk | Handling |
|---|---|
| Damaging the boot chip (NOR) | Boot code never written. Only the settings area 0:APPSBLENV was written (approved, guarded, zeros restored; all NOR md5 = backup afterwards). A full NOR image for a programmer exists |
| Losing WiFi calibration / identity (ART, ledeinfo) | Backed up separately; OpenWrt only reads them |
| OpenWrt fails to boot | Stock 3.4.2 stays in slot B. Switch back by the slot byte or via U-Boot over UART |
| Switch does not work at 2.5G | 1G fallback image ready |
| WAN socket does not work on OpenWrt | ASUS on LAN1/LAN2 meanwhile; driver fixes tested on the RAM boot first |
| Wrong UART wiring | Measure first; adapter set to the measured 1.8 V or 3.3 V; never 5 V; never connect VCC |
| Modem settings lost | The 5G-only lock and bands are stored inside the modem. OpenWrt's modem software must be set to `allowedmode 5g` (written in the final-image notes). Modem firmware is not updated in the same session |
| Power cut during a write | Stable power required (K1); slot table written one copy at a time, checked after each |

## 8. Plan from here

1. **Done:** test runs 1–8f. Bootloader settings are back to zeros.
2. **When you are home:** one test run with cables in LAN1, LAN2 and WAN, and button presses.
3. **N5: done** (1 Dec 10:29) — the spare slot holds the old stock 1.5.2 again, checked against the backup.
4. **Slot-switch rehearsal: done** (1 Dec 11:13–11:35) — the router started the old 1.5.2 from the spare slot and came back to 3.4.2 by itself. The boot selector works both ways.
5. **Build the final image** with your features, the signal-light script and the IPv6 method that works.
6. **Install** into slot A only, with your yes for each step. Stock stays in slot B.
7. **After install:** settings from stock (WiFi, DHCP, guest network, APN, TTL), Tailscale identity, then the improvements one by one.

## 9. Unfinished or postponed jobs (tracked in `unfinished_jobs.md`)

| Job | Why not finished | Next try |
|---|---|---|
| WAN socket with a cable (R9, T4) | needs a cable plugged in | test run with you (on hold) |
| LAN cable test (T3), button test (T1) | needs your hands | on hold |
| cve-bin-tool full scan | needs more memory than the PC can safely give | with you present; CVE data already exists from NVD + Grype |
| NOR OTP read | stock kernel has no support | from OpenWrt, or never (not needed) |

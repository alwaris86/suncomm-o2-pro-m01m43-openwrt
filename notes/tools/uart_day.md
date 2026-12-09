# UART day kit (prepared 2026-11-29)

## 0. Before you start (the owner — checklist K, B5, H9)
- [ ] **Time:** about 3 hours when the internet may drop (K3). Nothing is written to flash on this day, but the router restarts several times.
- [ ] **Power:** no planned outage; the PC on a charger, ideally a power bank or UPS (K1).
- [ ] **Backup internet:** a phone hotspot ready, in case the router is down and we need to look something up (K5).
- [ ] **Cable:** one network cable from the PC to **LAN1** (B5). On the PC, switch WiFi **off** during the test (K4). **This PC has no Ethernet port: use a USB-Ethernet adapter.**
- [ ] **Adapter:** the 1.8 V / 3.3 V switchable USB-serial adapter (never 5 V), 3 jumper wires, and a multimeter for J45 (B1, R11).
- [ ] **Password:** think of a new strong admin password for OpenWrt (H9). You type it yourself on the day; it is never written into these notes.
- [ ] **Rescue kit present:** `%USERPROFILE%/Documents/suncomm_rescue_kit/` (images, stock firmware, guides).
- [ ] **You are there for every write step;** Claude explains each command first (K2). The RAM test itself writes nothing.

## 1. Serial console
- **Easiest:** `python notes/tools/uart_assistant.py --list`, then `python notes/tools/uart_assistant.py --port COMx` and switch the router on. It catches the 1-second pause and runs only the read-only commands of §3, logging to `recon/uart/`. Then continue by hand (PuTTY) for the RAM boot (§4).
- **Connector: J45** (3-pin through-hole header on the top side, next to the IPQ5018; square pad = pin 1). **Measure the pin order first** with a multimeter: `../openwrt-port/final-image/uart_j45.md` (GND = beep to the shield with power off; TX = ~3.3 V or ~1.8 V that wobbles during boot; RX = the remaining pin; stop if any pin shows 5 V; if TX idles at ~1.8 V, set the adapter to 1.8 V).
- Adapter: USB-TTL set to the measured level (3.3 V or 1.8 V), **never 5 V**. Wires: adapter GND → board GND, adapter RX → board TX (SoC GPIO 21), adapter TX → board RX (SoC GPIO 20). Do **not** connect VCC.
- Settings: 115200 baud, 8N1, no flow control.
- Windows: PuTTY → Serial, COMx, 115200; Logging → "All session output" to `F:\p-suncomm\recon\uart\boot_<date>.log`.
- First goal: capture one full **stock boot log** (SBL1 → U-Boot → Linux) without pressing anything. Second boot: press a key during "Hit any key to stop autoboot: 1" (only 1 second).

## 2. TFTP server on the PC (container, serves recon/openwrt_build_main/images)
```
docker run -d --name tftp --rm --memory 128m -p 69:69/udp -v F:/p-suncomm/recon/openwrt_build_main:/srv/tftp:ro -v F:/p-suncomm/notes/tools:/t:ro suncomm-tools python3 -u /t/tftp_ro_server.py /srv/tftp 69
docker logs -f tftp      # shows each request and "done … bytes in … s"
```
- Use **our own read-only server** (`notes/tools/tftp_ro_server.py`). Standard servers (tftpd-hpa, Tftpd64 in Docker) answer from a random port, which Docker Desktop does not forward, so the client times out. That was tested and failed on 2026-11-29.
- It finds both `images/…initramfs….itb` and `images_fallback1g/…fallback1g…itb` by file name alone.
- **Tested 2026-11-29 over WiFi:** the router's `busybox tftp -g -b 1468` fetched the 15,770,484-byte `.itb` in 50 s, and its sha256 `cdb8adec…` matches the build. The Windows firewall rule "Docker Desktop Backend" already allows UDP inbound, so no firewall change is needed.
- On the day: the PC is on cable with IP 192.168.1.10/24, and the WiFi on the PC is off.

## 3. U-Boot commands to run first (read-only)
```
version
printenv
smeminfo
bdinfo
mdio list ; mdio read 29 0x1300   # Realtek chip id? (only if U-Boot has mdio cmd) — VERIFY syntax
sf probe
nand info
ubi part rootfs ; ubi info l       # read-only listing
```
## 4. RAM boot (nothing written)
```
setenv ipaddr 192.168.1.1 ; setenv serverip 192.168.1.10     # RAM only: never type saveenv
tftpboot 0x44000000 openwrt-qualcommax-ipq50xx-suncomm_o2-initramfs-uImage.itb
bootm 0x44000000#config@mp03.5-c1
```
- File: `recon/openwrt_build_main/images/` (**build 5**: switch fix 950/951, modem fix 952, WAN 953/954, Tailscale, TTL rule, LAN1/LAN2/WAN, LIGHT button, mdio-tools, ModemManager, stock slot read-only; sha256 `5bdbfae2…`, see `SHA256SUMS`). TFTP should report `Bytes transferred = 27560032`. Unpacked ~36.5 MB at 0x41000000 → ends ~0x432D6000, below the file at 0x44000000. 1G fallback: `images_fallback1g/` (sha256 `a489e2fc…`).
- Expected: `## Loading kernel from FIT Image … ARM64 OpenWrt Linux-6.18.64`, `Uncompressing Kernel Image (gzip)`, `Starting kernel …`, then the kernel log on ttyMSM0 at 115200.
- If U-Boot says `Image too large` / `Unimplemented compression` / stops after `Starting kernel` with no output: write down the exact text and power-cycle. Nothing was written, so stock boots normally.
- Look for `rtl8365mb … found an RTL8367S-VB switch` (driver line 3657; chip 0x6642) and the link on lan1, lan2 and wan. If the switch does not link at 2.5G, power-cycle and boot the **1G fallback** `recon/openwrt_build_main/images_fallback1g/…-suncomm_o2-fallback1g-initramfs-uImage.itb` the same way.

Then run the checklist section E tests (`notes/PREFLASH_CHECKLIST.md`).

## 5. RAM-boot test list (added 2026-11-29 evening; full list = checklist section E)
Run in the RAM-booted OpenWrt console (nothing is written to flash):
- **Switch + sockets:** `dmesg | grep -i -E 'rtl8365mb|realtek|dsa'` → "found an RTL8367S-VB switch"; `ip -br link` shows lan1, lan2, wan. Plug a cable into LAN1, LAN2 and WAN one at a time (`ip -br link`, `ethtool lan1`).
- **WAN socket (patches 953/954):** with the ASUS cable in WAN: `ethtool wan`, then ping the ASUS. If there is no link, dump the SerDes-1 registers (see findings "R9") and keep the ASUS on LAN1/LAN2 for now.
- **2.5G PHY on mdio1, address 0 or 6 (read-only; mdio-tools is in build 4/5 and the RAM-test image):** `mdio` (lists buses), then scan addresses 0–31 (stock Linux found the PHY at address 0; the stock driver uses "6") and read PHY ID registers 2/3 on the IPQ5018 external MDIO bus. Expect a Realtek ID 0x001cc8xx (RTL8226B/RTL8221B).
- **Switch reset pin (E3b):** marker test 39 vs 33 (checklist E3b).
- **Buttons/lights (E8):** LIGHT toggles the 5G logo (WiFi must stay on); Reset short press = reboot (harmless on RAM boot); MESH → `logread` shows "wps". `ls /sys/class/leds`.
- **Modem (E6/E6b):**
  - `dmesg | grep -i mhi` → quectel-rm5xx profile; `ls /dev/wwan*`.
  - ModemManager is in build 4/5 and the RAM-test image: `mmcli -L` must list ONE modem; check `mmcli -m 0`.
  - **Never** set allowed modes to anything but 5G.
  - Build 4 starts ModemManager automatically. It only reads the modem unless an interface with `proto modemmanager` exists, so it will not change the 5G lock by itself. Before testing plain MBIM (umbim) or uqmi: `/etc/init.d/modemmanager stop`, so only one program drives the modem.
- **WiFi (E7/E7b/E7c):** both radios up, no "calibration failed"; 5 GHz DFS channel; `iw dev … survey dump`.
- **IPv6 (E11):** method 1 (carrier /64 on LAN), then relay, then NAT66: `../openwrt-port/final-image/ipv6.md`.
- **TTL (E11b):** `nft list chain inet fw4 suncomm_ttl`; tcpdump on the modem netdev shows TTL/HL 64.
- **Speed/CPU/temperature (E9/E10):** iperf3 + download test; `top`/`mpstat`; thermal zones.
- Save everything: `dmesg > /tmp/dmesg.txt; logread > /tmp/logread.txt`, then copy it to the PC (scp to the PC or print it on the console log).

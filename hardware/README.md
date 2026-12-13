# Hardware parts — everything per component

Each folder is **one part of the router**. Everything OpenWrt needs for that part lives in its folder: its piece of
the device tree, its kernel patches, its files for the router, its package list and its notes.
**To change one thing, you change one folder.**

| Folder | Part | Main chip | What is inside |
|---|---|---|---|
| [00-board](00-board/) | Whole board | – | the board device tree that includes all parts, image definition, old test DTS copies |
| [01-soc-cpu](01-soc-cpu/) | Processor | Qualcomm IPQ5018 (2× Cortex-A53) | clocks, crypto, fuses; Speed tuning page (CPU speed, core balancing) |
| [02-memory](02-memory/) | RAM | 512 MB DDR | notes only (memory layout comes from the shared IPQ5018 files) |
| [03-flash-nor](03-flash-nor/) | Boot flash | GigaDevice GD25LQ32, 4 MB | partition table, Wi-Fi calibration area, MAC address cell |
| [04-flash-nand](04-flash-nand/) | Firmware flash | GigaDevice GD5F1GQ5REYIG, 128 MB | NAND controller, ECC, the two firmware slots |
| [05-boot-dual-slot](05-boot-dual-slot/) | Start-up / slots | U-Boot 2016.01 | boot confirmation, Firmware switch page, U-Boot tools |
| [06-uart-console](06-uart-console/) | Serial console | – | console settings, J45 pad notes |
| [07-ethernet](07-ethernet/) | Ethernet | Realtek RTL8367S-VB switch + RTL8221B-VB-CG 2.5G PHY | switch + WAN patches, port names, LAN/WAN setup |
| [08-modem-5g](08-modem-5g/) | 5G modem | Quectel RM520N-GL | PCIe/MHI patches, power pin, modem page, data-path tuning, Plan B |
| [09-wifi](09-wifi/) | Wi-Fi | IPQ5018 (2.4 GHz) + QCN6122 (5 GHz) | radio nodes, calibration extraction, late start |
| [10-leds-buttons](10-leds-buttons/) | Lights & buttons | GPIO | LEDs, buttons, signal-light script |
| [11-nss-offload](11-nss-offload/) | Network accelerator | Qualcomm NSS | NSS packages and settings |
| [90-system](90-system/) | Software (not hardware) | – | first-boot settings, self-test, black box, Tailscale, apps |
| [99-tests](99-tests/) | Test tools | – | load test, overclock test, web test, test-only patch |

## What the sub-folders mean (same in every part)

| Sub-folder | Contains | Goes into |
|---|---|---|
| `dts/*.dtsi` | this part's piece of the device tree (the "map" that tells Linux where the chip is and how it is wired) | included by [00-board/dts/ipq5018-suncomm-o2.dts](00-board/dts/ipq5018-suncomm-o2.dts) |
| `patches/` | changes to the Linux kernel (drivers) for this chip | the kernel build |
| `files/base`, `files/main` | files copied into the router's file system (all images) | `/etc`, `/usr`, `/www` on the router |
| `files/nss` | files only for the NSS image | same |
| `config/main.config` | packages and options this part needs (all images) | the OpenWrt `.config` |
| `config/nss.config` | packages and options only for the NSS image | same |
| `openwrt/` | small pieces for OpenWrt's board scripts (network ports, calibration, image format) | OpenWrt target files |
| `README.md` | what the part is, its settings, stock vs OpenWrt, how to change it | documentation only |

## How to change one part (example: an LED)

1. Edit the file in **one** folder, e.g. `10-leds-buttons/dts/leds-buttons.dtsi`.
2. Run `python hardware/assemble.py`. It rebuilds `build/port/` (the build's input) and lists every file with its
   source part in `build/port/MANIFEST.txt`. It stops with `CONFLICT` if two parts try to write the same file.
3. Build: `bash hardware/build_nss.sh`.
4. Record the change and its test in the part's `README.md` and in `notes/findings.md`.

`build/port/` is generated: never edit it and never commit it.

## Private material (not in git)

Stock-firmware drivers, firmware blobs, calibration data and configs, sorted per part, are in
`recon/hardware_stock/<part>/` on the owner's PC (made from the flash backup). They are vendor files or contain
device identity, so they are never published. Each folder has an `INDEX.md` listing the files and their settings.

## Tools to read and learn the details (all free)

| What you want to read | Best tool | Notes |
|---|---|---|
| **All text files here** (device tree, scripts, patches, configs) | **[VS Code](https://code.visualstudio.com/)** | Extensions: *DeviceTree* (colours `.dts/.dtsi`), *Kconfig* (colours `.config`), *Hex Editor*, *GitLens* (who changed what, when) |
| Compare stock vs OpenWrt files side by side | **[WinMerge](https://winmerge.org/)** (Windows) or VS Code "Compare Selected" | also compares whole folders |
| Device tree binary (`.dtb`) from the router | **dtc** (`dtc -I dtb -O dts file.dtb`) in WSL or Docker | turns the binary into readable text |
| Flash dumps, calibration (ART), U-Boot settings block | **[ImHex](https://imhex.werwolv.net/)** | hex editor with structure highlighting; best for learning binary layouts |
| Firmware files (`sysupgrade.bin`, `.ubi`, squashfs) | **[binwalk](https://github.com/ReFirmLabs/binwalk)**, **ubi_reader**, **unsquashfs** (WSL/Docker); **7-Zip** opens squashfs too | shows and unpacks what is inside an image |
| Stock drivers (`.ko`) — how the vendor programs a chip | **[Ghidra](https://ghidra-sre.org/)** | free disassembler (used here to find the switch and WAN settings) |
| Network traffic (switch, WAN, Wi-Fi, 5G) | **[Wireshark](https://www.wireshark.org/)** | open captures made on the router with `tcpdump` |
| 5G modem internal logs | **[QCSuper](https://github.com/P1sec/QCSuper)** + Wireshark | reads the modem's Qualcomm DIAG port |
| 5G modem settings | modem's **AT commands** (Quectel RM520N-GL AT manual) via SSH on the router | e.g. `AT+QNWPREFCFG="mode_pref"` shows the network mode setting |
| Wi-Fi board data (`board-2.bin`) | **ath11k-bdencoder** (qca-swiss-army-knife) | lists the board files inside |
| Kernel options with explanations | `make menuconfig` / `make kernel_menuconfig` in the build container | shows the help text for every option |
| The router itself, live | OpenWrt web page (LuCI) and SSH: `cat /sys/kernel/debug/gpio`, `ethtool`, `iw`, `mmcli -m 0` | read-only commands are safe |

Start with **VS Code**: open the `hardware/` folder, read a part's `README.md`, then its `dts/*.dtsi`.

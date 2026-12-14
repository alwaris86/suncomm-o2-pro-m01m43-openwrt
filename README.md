<div align="center">

# Suncomm O2 Pro → OpenWrt

**Free, open firmware for the Suncomm O2 Pro (M01M43) 5G router, with the original Suncomm firmware kept as a safety net.**

[![License: GPL-2.0](https://img.shields.io/badge/license-GPL--2.0-blue.svg)](LICENSE)
![Status](https://img.shields.io/badge/status-testing-orange.svg)
![OpenWrt](https://img.shields.io/badge/OpenWrt-snapshot%20·%20Linux%206.18-00B5E2.svg)
![Target](https://img.shields.io/badge/target-qualcommax%2Fipq50xx-555.svg)
![5G speed](https://img.shields.io/badge/tested%205G%20on%20a%20phone-up%20to%20585%20Mbit%2Fs*-2ea44f.svg)

**[👉 Step-by-step guide (no coding)](docs/STEP_BY_STEP.md)**

[What it is](#-what-is-this) · [Does it work?](#-what-works-and-what-does-not) · [Pros and cons](#%EF%B8%8F-pros-and-cons) · [Safety](#-how-your-router-stays-safe) · [Install](#-installing) · [First start](#-first-start-checklist) · [Technical details](#-technical-details) · [Disclaimer](#%EF%B8%8F-disclaimer)

</div>

---

> [!IMPORTANT]
> **Status: testing. There is no firmware download yet.**
> OpenWrt is installed and in daily use on one real Suncomm O2 Pro since 13 December 2026 (Suncomm kept in the
> other half of the flash) and passes the project's checks. The first pre-release, **v0.2.0**, contains the source,
> patches, tools and documentation for developers; the firmware images and the one-click installer come with
> **v1.0.0-rc1**. Follow the project (Watch → Releases) to hear when it is out.

## 📖 What is this?

The Suncomm O2 Pro is a 5G home router. Out of the box it runs Suncomm's own firmware (the software inside the router).
That firmware is based on a very old version of **OpenWrt**, the free router software used by millions of routers.

This project makes a **modern OpenWrt** run on the same router:

- 🆕 **Up-to-date software**: Linux 6.18 instead of Linux 4.4 from 2016, with current security fixes.
- 🧩 **Apps**: the normal OpenWrt web page (LuCI) and its app store: ad blocking, VPN, traffic shaping, statistics and more.
- 🚀 **Full speed**: the router's network accelerator (Qualcomm NSS) is used, so the router keeps up with the 5G link.
- 🛟 **Nothing is lost**: the original Suncomm firmware stays in the router, untouched. You can switch back at any time.

**Is it for me?**

| | |
|---|---|
| ✅ | You own a **Suncomm O2 Pro, model code M01M43** (Qualcomm IPQ5018 + Quectel RM520N-GL 5G modem). The code is not on the label; the [check in the guide](docs/STEP_BY_STEP.md#part-3--check-the-router-5-minutes) reads it from the router. |
| ✅ | You are comfortable following step-by-step instructions, and you can wait for the first release. |
| ❌ | **Any other model**, even one that looks the same. A wrong firmware can make a router unusable. |
| ❌ | You need a router that must never be down for an hour (installing takes ~15 minutes plus checks). |

## ✅ What works and what does not

Measured on a real router with real phones and laptops. "Stock" means the original Suncomm firmware on the same router, same SIM, same place.

| Feature | Status | Result |
|---|---|---|
| 5G internet (Quectel RM520N-GL) | ✅ Works | **469–585 Mbit/s** on a phone over Wi-Fi (stock: 425 in the same spot)\* |
| 5G tools (Modem menu) | ✅ Works | Band choice, 5G frequency lock list, cell lock, optional **auto best-frequency finder**, antenna aiming with colours and sound, signal monitor with alerts, SMS, AT console — all with a 3-minute automatic undo |
| IPv6 | ✅ Works | Every home device gets a real public IPv6 address (stock: not possible) |
| Wi-Fi 5 GHz | ✅ Works | Wi-Fi 6, 160 MHz, channel 128 (DFS). Available 1–2 minutes after start (radar check, required by law) |
| Wi-Fi 2.4 GHz | ⚠️ Works, slower | ~44 Mbit/s close to the router in a crowded area; being investigated. Use 5 GHz for speed |
| Network accelerator (Qualcomm NSS) | ✅ Works | CPU ≤ 57 % at ~500 Mbit/s. Uses a community NSS version, not official OpenWrt |
| WAN socket (2.5 Gbit/s) | ✅ Works | Tested with a second router (ASUS) plugged in: 2.5 Gbit/s link, internet through the O2 |
| LAN sockets 1 and 2 | 🔶 Not yet tested with a cable | The switch chip works; a cable test is still to be done |
| Lights and buttons | ✅ Works | Signal lights, logo light button, reset button |
| Web page (LuCI) over HTTPS | ✅ Works | All 58 menu pages checked |
| Apps (System → Software) | ✅ Works | Own app store (494 packages) built together with the firmware; OpenWrt's daily store (~10,000 apps) is an optional switch in *System → App store* |
| Extra drivers (kmod) | ✅ Works | Signed driver store online (1,164 drivers for the current build); *System → Software* installs them |
| Ad blocking, encrypted DNS, traffic shaping (SQM), statistics, watchdog | ✅ Works | Ad blocking: ~331,000 blocked domains |
| Tailscale remote access (with its own web page) | ✅ Works | Reach the router and the home network from anywhere |
| Speed tuning page | ✅ Works | CPU speed (up to 1296 MHz), core balancing, packet bundling; 16/16 tests passed |
| Firmware switch page | ✅ Works | One click to start Suncomm again |
| Bandwidth Monitor (per-device usage) | ❌ Not available | The NSS accelerator bypasses the counters it needs; removed from the image |
| CPU above 1296 MHz | ❌ No | 1392 MHz froze the chip in 3 of 3 tries; 1296 MHz is the safe limit |
| Updating from OpenWrt's own "Flash firmware" page | ✅ Works | Rehearsed 2026-12-13: settings and remote access kept, Suncomm half and boot settings untouched (checked bit for bit) |
| Suncomm firmware updates while OpenWrt is installed | ❌ Don't | A Suncomm update overwrites the OpenWrt slot (see below) |

> \* **About the speed figures:** measured on one router, with one SIM and provider, at one home in Malaysia, in December 2026.
> Your speed depends mostly on your provider and plan, the 5G signal where you live, the time of day (how busy the cell is),
> and your phone or laptop. It can be higher or lower. The fair comparison is **OpenWrt vs Suncomm on your own router,
> same place and time**: in our tests OpenWrt was faster because the router was no longer the bottleneck.

<details>
<summary><b>Long-term checks that passed</b></summary>

- 6 hours of normal family use without a problem, then more than 7 hours on the next image.
- Power unplugged and plugged back in: internet back after ~1 minute; all settings and ad lists reloaded by themselves.
- Temperature: 65–75 °C under full load (the chip's limit is 100 °C).
- Automatic return to Suncomm proven live several times (3 failed starts → Suncomm starts by itself).
- Installed and in daily family use since 13 December 2026 (Suncomm kept in the other half).
- Dozens of test rounds from 2026-11-28 to 2026-12-13; full log in [notes/findings.md](notes/findings.md).

</details>

## ⚖️ Pros and cons

Should you replace Suncomm's firmware with OpenWrt? An honest list.

### 👍 Pros

| | Benefit | Details |
|---|---|---|
| 🚀 | **Faster 5G on your devices** | 469–585 Mbit/s on a phone vs 425 with Suncomm, same place and SIM\* |
| 🌐 | **Real IPv6 for every device** | Not possible with Suncomm's firmware |
| 🔒 | **Current security fixes** | Linux 6.18 and today's OpenWrt instead of a 2016 kernel and OpenWrt 15.05 |
| 🧩 | **Free apps** | Our own store, made to fit this firmware (*System → Software*). Want more? Switch on OpenWrt's daily store with ~10,000 apps, at your own risk (*System → App store*) |
| 📡 | **Control over your 5G** | Choose bands, lock to the best frequencies or let the router find the fastest one by itself; aim the antenna with live colours and sound |
| 🛡️ | **Ad blocking for the whole home** | Adblock: ~331,000 ad and tracking domains blocked |
| 🕵️ | **Private DNS** | Encrypted DNS (DNS over HTTPS) built in |
| 🌍 | **Remote access** | Tailscale with its own page: reach the router and your home network from anywhere |
| 📶 | **Smoother under load** | SQM (cake) traffic shaping keeps calls and games responsive during downloads |
| 📊 | **More insight** | Statistics graphs, Wi-Fi channel analysis, neighbour scan, 5G signal details |
| ⚙️ | **Speed tuning page** | CPU up to 1296 MHz (Suncomm: 1008), core balancing, one click |
| 🧑‍🔧 | **You are in control** | Every setting is visible and changeable; no hidden vendor remote-command service (Suncomm's is not present) |
| 🛟 | **Suncomm kept** | One click back to Suncomm, automatic return if OpenWrt fails |
| 🤝 | **Open and documented** | All code, patches and test results are public (GPL-2.0) |

### 👎 Cons

| | Drawback | Details |
|---|---|---|
| 🧪 | **Still in testing** | In daily use on the developer's router since 13 Dec 2026, but no firmware download yet and few testers |
| 🏢 | **No official support** | Not supported by Suncomm, OpenWrt or your provider; may void the warranty or break your provider's terms |
| 🔄 | **No Suncomm updates while installed** | A Suncomm update would erase OpenWrt (switch to Suncomm only; ask before updating) |
| 🧭 | **Updates come from this project** | Official OpenWrt has no image for this router; the NSS accelerator uses a community version, not official OpenWrt |
| 🐢 | **2.4 GHz Wi-Fi slower than expected** | ~44 Mbit/s close by in a crowded area; under investigation. 5 GHz is fast |
| 🔌 | **LAN sockets not yet tested with a cable** | The switch chip works (proven with the WAN socket); a cable test is pending |
| 📉 | **No per-device data usage page** | Bandwidth Monitor can't count traffic that goes through the NSS accelerator |
| 🔧 | **Drivers only from this project** | Extra kernel drivers must match the exact build; they come from the project's driver store, not from OpenWrt |
| 📝 | **Some setup by hand** | Change the default password, set country and APN yourself; settings don't copy over from Suncomm |
| 🧠 | **Some technical comfort needed** | Following steps, reading messages, keeping backups |
| 📱 | **Suncomm-only features are gone while OpenWrt runs** | Suncomm's own web pages and its mesh pairing button |
| ⚠️ | **Small risk remains** | Every flash carries some risk. The design never writes the boot chain and keeps Suncomm, but a backup is still a must |

## 🛟 How your router stays safe

The router has **two places (slots) for firmware**. The design never touches the part that starts the router.

```
  ┌─────────────────────────────┐      ┌─────────────────────────────┐
  │ Slot 1: SUNCOMM (original)  │      │ Slot 2: OpenWrt             │
  │ never changed               │      │ installed here              │
  └─────────────────────────────┘      └─────────────────────────────┘
                 ▲                                   ▲
                 └────── a small start-up setting ───┘
                   "start OpenWrt; if it fails 3 times, start Suncomm"
```

| Safety feature | What it means for you |
|---|---|
| 🔁 **Firmware switch** | OpenWrt web page → *System → Firmware switch* → "Start Suncomm". Back in ~2 minutes. |
| 🤖 **Automatic return** | If OpenWrt fails to start 3 times in a row, or loses the internet and can't repair it, the router starts Suncomm by itself. |
| 🔌 **Emergency** | Unplug and plug the power 3 times, each within 5 minutes: Suncomm starts. |
| 🧱 **Boot chain untouched** | The boot loader and the Wi-Fi calibration data are never written. |
| 📦 **Black box** | OpenWrt records what went wrong, readable even from Suncomm. |

> [!WARNING]
> **Do not update the Suncomm firmware while OpenWrt is installed.** Suncomm always installs its updates into the
> *other* slot, which is where OpenWrt lives, so OpenWrt would be erased (Suncomm keeps working).

## 🔧 Installing

**➡️ Follow the [step-by-step guide](docs/STEP_BY_STEP.md).** It explains which programs to use, what to click and what you should see.

| Part | What | Available |
|---|---|---|
| 1–3 | Prepare the PC (Python), connect, check the router model | ✅ today |
| 4 | Full backup of the router to your PC (read-only) | ✅ today |
| 5 | Install OpenWrt into the spare slot | ⏳ with the first release |
| 6–7 | First start, switching between OpenWrt and Suncomm | ⏳ with the first release |

**What you need:** a PC with Python 3 (tested on Windows), the router's admin password, about 1 hour, stable power.
**No soldering, no cables, no serial adapter.**

## 🏁 First start checklist

| | Setting | Default | What to do |
|---|---|---|---|
| 1 | Web page | `https://192.168.100.1` | Your browser warns about the certificate (normal for a home router; it is the router's own). Choose "continue". |
| 2 | Login | user **`root`**, password **`admin`** | **Change it at once:** *System → Administration*. The self-test warns until you do. |
| 3 | Wi-Fi | One name on both bands, WPA2/WPA3 | *Network → Wireless*: set your own name and password. |
| 4 | Country | MY (Malaysia) | *Network → Wireless → Advanced*: set **your** country; it decides the legal channels and power. |
| 5 | Mobile data | APN `yes` | *Network → Interfaces → wwan*: set your provider's APN. |
| 6 | Backup | – | *System → Backup*: download a settings backup to your PC. |

The modem keeps its own identity and settings (stored inside the modem). OpenWrt only displays them and does not change them.

## 🧪 Technical details

<details>
<summary><b>Hardware</b></summary>

| Part | Chip | Notes |
|---|---|---|
| SoC | Qualcomm IPQ5018, 2× Cortex-A53 | Stock 1008 MHz; OpenWrt "Automatic" 1008–1296 MHz (schedutil) |
| RAM | 512 MB | ~415 MB usable |
| Flash | 4 MB SPI NOR (GD25LQ32) + 128 MB SPI NAND (GD5F1GQ5REYIG) | NOR = boot chain (never written except the 64 KB U-Boot environment); NAND = 2 firmware slots, UBI, ECC 8 |
| Switch | Realtek RTL8367S-VB (family D, 0x6642) | DSA rtl8365mb + family-D patches; 2.5G HSGMII to the SoC, headerless CPU port |
| WAN PHY | Realtek RTL8221B-VB-CG, 2.5G | switch extint 1, SerDes 1 |
| 5G modem | Quectel RM520N-GL (PCIe, MHI) | PCI 17cb:0308 sub 17cb:5201; MBIM data via ModemManager |
| Wi-Fi | IPQ5018 (2.4 GHz, 2×2) + QCN6122 (5 GHz) | ath11k; calibration from the ART partition |
| Boot | U-Boot 2016.01, secure boot off | boots an arm64 FIT image from the spare slot |
| Console | UART ttyMSM0 115200 8N1 (pads J45) | not needed for the install |

</details>

<details>
<summary><b>Software in the image</b></summary>

- **Base:** OpenWrt snapshot on the community NSS tree (kuncy7/openwrt-nss-edma, commit 413c855), Linux 6.18, target `qualcommax/ipq50xx`, aarch64.
- **Project patches:** RTL8367S family-D support, headerless CPU port, WAN SerDes 1, RM520N-GL PCI ID (Quectel RM5xx profile), MHI ring and modem power fixes. Sorted per hardware part in [hardware/](hardware/) (each folder has a README with that part's settings).
- **Device tree:** [hardware/](hardware/) (one folder per part; board file [hardware/00-board/dts/ipq5018-suncomm-o2.dts](hardware/00-board/dts/ipq5018-suncomm-o2.dts)).
- **Apps included:** LuCI (HTTPS), ModemManager + modem status page, SQM (cake), Adblock, HTTPS DNS proxy, Statistics (collectd), Watchcat, Tailscale + its page, Speed tuning page, Firmware switch page, package manager (apk).
- **Defaults:** GRO off on the modem link, receive work on core 1, flow offloading off (the NSS accelerator does it), 5 GHz channel 128 HE160, 2.4 GHz channel 6 HE20.
- **Self-test:** `suncomm-selftest` checks ~24 items (LAN, Wi-Fi, 5G, IPv6, password, …).
- **Build:** Docker-based, reproducible from a recorded commit: [hardware/build_nss.sh](hardware/build_nss.sh) (assembles the parts, then runs [notes/tools/docker/openwrt_build_nss.sh](notes/tools/docker/openwrt_build_nss.sh)).

</details>

<details>
<summary><b>How it was tested (methods and tools)</b></summary>

| Method | Tools | Where |
|---|---|---|
| Full flash backup with checksums, verified twice | Python + paramiko (SSH), md5 | [suncomm_openwrt_recon.py](suncomm_openwrt_recon.py) |
| Boot chain facts (secure boot, load limits) | disassembly with capstone, U-Boot source | [docs/METHODS.md](docs/METHODS.md) |
| Drivers for the switch and WAN PHY | reading the stock driver + upstream patches | [notes/openwrt-port/](notes/openwrt-port/) |
| Image checks before every test | QEMU, dt-schema, image unpacking | [notes/tools/](notes/tools/) |
| Start-up setting rehearsed in an emulator first | fw_printenv, QEMU | [notes/software_ramboot_plan.md](notes/software_ramboot_plan.md) |
| Live tests from the spare slot (dozens of rounds) | guarded writes + read-back, automatic return to stock | [notes/findings.md](notes/findings.md) |
| Speed and stability | Speedtest on real phones/PCs, router-side load tests, temperature/CPU logging | [notes/openwrt-port/PLANC_NSS.md](notes/openwrt-port/PLANC_NSS.md) |
| Web page tests | scripted logins and Save & Apply through LuCI's own API | [notes/tools/webui_tune_test.py](notes/tools/webui_tune_test.py) |
| Security scan of the stock firmware | Nmap, CVE lookup | [docs/METHODS.md](docs/METHODS.md) |

</details>

<details>
<summary><b>All documents</b></summary>

| Document | For |
|---|---|
| [docs/STEP_BY_STEP.md](docs/STEP_BY_STEP.md) | Step-by-step guide for non-programmers |
| [hardware/README.md](hardware/README.md) | Every hardware part: its settings, files, patches, and the free tools to read them |
| [STATUS.md](STATUS.md) | Progress dashboard and the full pre-install checklist |
| [docs/OVERVIEW.md](docs/OVERVIEW.md) | The project story in plain English, then the technical summary |
| [docs/SAFETY.md](docs/SAFETY.md) | Safety rules and restore procedures |
| [docs/METHODS.md](docs/METHODS.md) | How each problem was solved |
| [docs/GLOSSARY.md](docs/GLOSSARY.md) | Words like UART, NAND, UBI, slot, in simple terms |
| [notes/openwrt-port/RESTORE_STOCK.md](notes/openwrt-port/RESTORE_STOCK.md) | Going back to Suncomm, 4 levels |
| [docs/README.md](docs/README.md) | Map of all documents |

</details>

## 🤝 Help and contributing

- Found a problem or have the same router? [Open an issue](../../issues/new/choose). Please **never post** your IMEI, SIM number, passwords or photos of the router's label.
- Security problem? See [SECURITY.md](SECURITY.md).
- Code and patches: [CONTRIBUTING.md](CONTRIBUTING.md).

## ⚠️ Disclaimer

- This is an **independent community project**. It is **not affiliated with, endorsed or supported by** Suncomm, Qualcomm, Quectel, Realtek or your mobile provider. All names are trademarks of their owners.
- Installing other firmware **may void your warranty** and may break your provider's terms of service. Check first.
- Everything here is provided **"as is", without any warranty** (see the GPL-2.0 licence). You use it at your own risk. The authors are not responsible for damaged devices, lost data, service interruptions or costs.
- **Radio rules:** you are responsible for using the Wi-Fi channels and power allowed in your country. Set your own country code.
- Always make and keep a **full backup** before installing.

## 📜 Licence and credits

- Code, device tree, patches and documents: **[GPL-2.0](LICENSE)**, the same licence as OpenWrt and Linux.
- Built on the work of the OpenWrt project and the community IPQ5018 / NSS ports: kuncy7 (openwrt-nss-edma), gusfm, Julius Bairaktaris, and the GL.iNet GL-B3000, TP-Link EX511 v2 / Archer AX55, Xunison D50 5G and Cudy P4 ports.

# Glossary

Each entry: a plain-English explanation first, then a short **Tech:** note with how the word applies to the
Suncomm O2 Pro. Words are grouped by topic; within a group they are roughly in the order you meet them.

---

## Hardware and memory

**SoC (System on a Chip)** — The router's main brain: processor, memory controller and network parts on one chip.
Tech: Qualcomm IPQ5018, 2× Cortex-A53 at 1008 MHz.

**NOR flash** — A small, very reliable memory chip that holds the first start-up programs. The router reads it before anything else.
Tech: GD25LQ32, 4 MB, 1.8 V, mtd0–14. Holds SBL1, TrustZone, U-Boot, the settings area, ART and ledeinfo. Has **no spare copies** on this board.

**NAND flash** — A bigger memory chip that holds the operating system (Linux) and your settings.
Tech: GD5F1GQ5REYIG, 128 MB SPI NAND, mtd15–17, split into two slots.

**Partition / mtd** — The memory chips are divided into named sections, like rooms in a house. Linux numbers them mtd0, mtd1, … ("Memory Technology Device").
Tech: list in [OVERVIEW.md §2.2](OVERVIEW.md). `/proc/mtd` shows them; `/dev/mtdNro` is the read-only view.

**Slot A / slot B** — The NAND has two halves, each able to hold a complete system. One runs; the other is a spare. This makes it possible to try new software and keep the old one.
Tech: physical slot A @0x80000 (now mtd16 `rootfs_1`), slot B @0x3e80000 (mtd17 `rootfs`, active, stock 3.4.2). U-Boot chooses by BOOTCONFIG.

**UBI / UBIFS** — A management layer for NAND memory that spreads wear and handles bad spots; UBIFS is a file system on top of it.
Tech: each slot is one UBI device with volumes (kernel, wifi_fw, bt_fw, ubi_rootfs, rootfs_data). `ubiformat` writes a whole UBI image while keeping wear counters.

**caldata / ART** — Factory measurements that tune each Wi-Fi radio of this exact unit. If lost, Wi-Fi works badly or not at all, and it cannot be measured again at home.
Tech: partition `0:ART` (mtd13); IPQ5018 data @0x1000, QCN6122 @0x4c000 (0x20000 each). OpenWrt reads it via the `11-ath11k-caldata` hotplug script.

**ledeinfo** — Suncomm's identity partition: the router's MAC address and other unit-specific data.
Tech: mtd14, base MAC at offset 0x18 (Wi-Fi = base +1 / +2). Private; cannot be recreated.

**Switch / DSA** — The switch is the chip that connects the network sockets. DSA ("Distributed Switch Architecture") is how modern Linux shows each socket as its own network port.
Tech: Realtek RTL8367S-VB (family D, id 0x6642), driver `rtl8365mb` + our patches 950/951/953/954.

**PHY** — The small chip (or circuit) that turns digital data into signals on the network cable.
Tech: WAN socket uses a separate Realtek RTL8221B-VB-CG 2.5 Gbit PHY.

**SerDes / HSGMII / SGMII** — Fast serial links between chips. SGMII = 1 Gbit, HSGMII ("2500base-x") = 2.5 Gbit.
Tech: CPU ↔ switch port 6 = HSGMII on SerDes 0; WAN port 7 = HSGMII on SerDes 1. A 1 Gbit SGMII fallback image exists.

**MDIO** — A slow two-wire control bus the processor uses to configure switch and PHY chips.
Tech: switch on `mdio@90000` (mdio1), address 29 (0x1d) taken from sister boards (to confirm on N4); WAN PHY also on that bus (address 0 or 6 — open).

**GPIO** — A single programmable pin on the processor, used for lights, buttons and reset lines.
Tech: LEDs 24/28/30/31/40/44/45/46, buttons 23/29/38, modem reset 18.

**PCIe / MHI** — PCIe is the fast internal slot the 5G modem card sits in. MHI ("Modem Host Interface") is Qualcomm's way of talking to a modem over PCIe.
Tech: modem `17cb:0308` sub `17cb:5201`; OpenWrt driver `mhi-pci-generic` + patch 952.

**MBIM / QMI** — Two "languages" a computer uses to control a mobile modem and get internet from it.
Tech: OpenWrt plan = MBIM over PCIe (umbim or ModemManager). Stock uses QMI (quectel-CM).

**ModemManager** — Standard Linux software that manages mobile modems and gives the web interface a modem page with signal readings.
Tech: in the final image with `allowedmode 5g` (otherwise it could undo the 5G-only lock).

**UART / serial console** — A three-wire text connection (GND, TX, RX) on the circuit board. With a USB-serial adapter, a PC sees the router's start-up text and can type into the bootloader.
Tech: `ttyMSM0`, 115200 8N1, header J45 (pin order to be measured). Adapter must never be 5 V; 1.8/3.3 V capable recommended.

**J45** — The label printed on the circuit board next to a 3-pin header, most likely the UART.
Tech: square pad = pin 1; see [uart_j45.md](../hardware/06-uart-console/uart_j45.md).

## Start-up (boot)

**Bootloader** — The small program that runs when you switch the router on. It prepares the hardware and starts the main system.
Tech: here a chain: PBL (ROM) → SBL1 → TrustZone → U-Boot.

**SBL (Secondary Boot Loader)** — The first program read from the NOR chip; it starts the rest.
Tech: `0:SBL1` (mtd0), signed by Qualcomm; also copies BOOTCONFIG into shared memory (SMEM).

**TrustZone / QSEE** — A protected "secure world" inside the processor that runs Qualcomm's security code.
Tech: `0:QSEE` (mtd4). U-Boot asks it whether secure boot is on (answer: no), and it switches the CPU to 64-bit mode for OpenWrt.

**U-Boot** — The main bootloader: it decides which system to load and from where (memory slot, or network).
Tech: U-Boot 2016.01 QSDK build (mtd11), command `bootipq`, prompt `IPQ5018#`, bootdelay 1 s.

**APPSBLENV / U-Boot environment** — U-Boot's settings area: a small list of name=value settings, protected by a checksum (CRC).
Tech: `0:APPSBLENV` = mtd10, 64 KB, normally all zeros → "bad CRC" → U-Boot uses its built-in defaults.

**saveenv** — The U-Boot command that writes the current settings back into APPSBLENV.
Tech: proven in N2: the real U-Boot saved the env itself and wrote nothing else (NOR 16/16 = backup).

**One-shot** — A setting that works exactly once. Our one-shot first marks itself "used", saves that, and only then loads the test system — so the next restart is always normal.
Tech: `bootcmd = if test "${rb_armed}" = yes; then setenv rb_armed done; if saveenv; then run rb_go; fi; fi; bootipq`.

**BOOTCONFIG / primaryboot** — A small table that tells U-Boot which NAND slot to start.
Tech: `0:BOOTCONFIG` + `0:BOOTCONFIG1` (mtd2/3), entry `rootfs`, byte 0x80: 1 = upper half (now), 0 = lower half. See [BOOTCONFIG_SWITCH.md](../notes/openwrt-port/BOOTCONFIG_SWITCH.md).

**bootrecovery** — A hidden U-Boot command that downloads a file and **rewrites the bootloader**. Never type it.
Tech: TFTPs `lede-firmware.bin` from 192.168.2.88; only runs when typed on the console.

**Secure boot** — A feature that only allows software signed by the maker. If it were on, OpenWrt could not start.
Tech: fuse off (`authenticate = 0`), and U-Boot's code takes the unsigned path.

**FIT image / .itb** — One file that bundles a Linux kernel, its device tree and checksums, in the format U-Boot understands.
Tech: our `…-initramfs-uImage.itb`; U-Boot picks `config@mp03.5-c1` inside it.

**initramfs** — A complete small system packed inside the kernel file, which runs entirely in memory.
Tech: the RAM-test `.itb` contains the whole OpenWrt in an initramfs (zstd, ~2,447 files).

**RAM boot / RAM test** — Starting a system only in memory, without installing it. Switch off → it is gone and the old system starts.
Tech: via UART (`tftpboot` + `bootm`), via network env (P-steps), or via the NAND one-shot (N4).

**Device tree / DTS** — A text description of the board's hardware (which chip, which pin) that Linux reads at start-up. DTS is the source text; DTB is the compiled form.
Tech: [../hardware/00-board/dts/ipq5018-suncomm-o2.dts](../hardware/00-board/dts/ipq5018-suncomm-o2.dts) and variants.

**sysupgrade** — OpenWrt's (and Suncomm's) command to install a new firmware file.
Tech: never run `sysupgrade -T` on stock: it can reboot even in "test" mode. The stock version also needs Suncomm's RSA signature.

**TFTP** — A very simple file-download method that bootloaders use over a network cable.
Tech: own read-only server `notes/tools/tftp_ro_server.py` (standard servers fail behind Docker Desktop).

## Software and tools

**P-steps / N-steps / S-steps** — Our names for the test steps of 2026-11-30. S0–S9 = software-only checks;
P1–P8 = RAM test over the network (needs a cable, P7 blocked); N1–N5 = RAM test from the spare slot (N1 build the
image, N1b rehearse on the PC, N2 one-shot test on the router, N3 image into the spare slot, N4 the real test, N5 restore).
Tech: [software_checks.md](../notes/software_checks.md), [software_ramboot_plan.md](../notes/software_ramboot_plan.md).

**Overlay / rootfs_data** — The small writable part of the stock system where settings and added files are kept.
Tech: UBI volume `rootfs_data` on mtd17, mounted at `/overlay`; the approved Tailscale autostart lives there.

**CGNAT** — The mobile carrier shares one public address between many customers, so nobody can connect *in* to the router from the internet.
Tech: the reason remote access uses an outbound tunnel (Tailscale).

**OpenWrt** — Free, open-source router software with regular security updates.
Tech: target `qualcommax/ipq50xx`, branch main, Linux 6.18.

**Kernel** — The core of the operating system that talks to the hardware.
Tech: stock 4.4.60 32-bit; ours 6.18.64 64-bit.

**Patch** — A small change file that adds or fixes something in source code.
Tech: 950/951 switch family D, 952 modem ID, 953/954 WAN port.

**Tailscale** — A private, encrypted network that lets us reach the router from anywhere.
Tech: 1.104.7 on stock, autostart, userspace networking, address <tailscale-ip>, RAM-capped.

**QEMU** — A program that pretends to be another computer, so router software can be tested on a PC.
Tech: used for the 19/19 OpenWrt test, S3 kernel boot, S4 U-Boot test, env rehearsals.

**Docker** — A tool that runs programs in sealed "containers" on the PC, so builds and tests do not change the PC itself.
Tech: OpenWrt builds, scanners and emulators all run in Docker with memory caps.

**md5 / sha256** — A "fingerprint" of a file: if even one bit changes, the fingerprint changes. Used to prove a copy is exact.
Tech: md5 for quick partition comparisons, sha256 for images.

**md5 of the backup** — Each partition copy in `mtd_backup/` has an md5 that matched the router at backup time. Comparing the live router's md5 with it later proves nothing changed.
Tech: APPSBLENV zeros = `fcd6bcb5…`; "NOR 16/16" = mtd0–15 all equal to backup (strictly 15 NOR parts + the NAND TRAINING part mtd15).

**CVE** — A public ID number for a known security hole in software.
Tech: Grype found 141 CVEs in stock curl/OpenSSL/BusyBox — one reason for moving to OpenWrt.

**Evidence classes** — Our labels for how sure a statement is: PROVEN-LIVE, PROVEN-OFFLINE, INFERRED, ASSUMED, OPEN.
Tech: defined in [OVERVIEW.md](OVERVIEW.md) Part 2.

**KIV** — "Keep in view": a job postponed on purpose, tracked in [unfinished_jobs.md](../notes/unfinished_jobs.md).

**Stock** — The original Suncomm firmware (3.4.2 active, 1.5.2 was in the spare slot).

**Rescue kit** — A second copy of everything needed to recover, kept outside the project folder.
Tech: `%USERPROFILE%\Documents\suncomm_rescue_kit\`.

**SPI programmer / SOIC-8 clip** — A hardware tool that reads or writes a memory chip directly, as a last resort.
Tech: NOR is 1.8 V — a plain 3.3 V CH341A can damage it; use a 1.8 V adapter.

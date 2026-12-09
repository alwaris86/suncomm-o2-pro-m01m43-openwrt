# Suncomm O2 Pro (M01M43) → OpenWrt: methods, tools and results

Covers the work from 2026-11-28 to 2026-12-02 (Part 3 = compatibility problems found on the router and how each was solved). Sources: `notes/findings.md` (the running log), `notes/software_checks.md`, `notes/software_ramboot_plan.md`, `notes/tools_matrix.md`, `notes/unfinished_jobs.md`, `notes/enhancements.md`, `notes/AUTOPILOT.md`, `notes/openwrt-port/`, `notes/tools/` and the git history.

All paths are relative to the project folder `F:\p-suncomm`. `R/` means `recon/suncomm_recon_20261128_221106/`. Files under `recon/` are kept local and are never committed. Some of them contain private data (WiFi settings, packet captures, node identity). This document only gives their paths and never copies their content.

---

## Part 1 — For the owner: what we did, and why it was careful

**The goal.** We want to replace the Suncomm O2 Pro's old 2015-era software with modern OpenWrt without ever risking a "dead" router. The router has a single copy of its boot code and no spare. Two small storage areas, WiFi calibration and the router's identity, cannot be recreated if they are lost. So the plan was to learn everything possible before writing anything.

**What we did, in order:**

1. **We copied the whole memory first.** Before anything else, every flash area (18 parts) was copied to the PC and checked with checksums. A later comparison with the official Suncomm firmware showed that one tiny piece (2 KB out of 128 MB) had been copied wrongly. We read that piece again from the router, twice, and both reads matched the official file. We repaired the copy, then re-checked every block of both firmware slots twice. The backup is now verified byte for byte, and you hold copies of it.
2. **We built a "safety catch" into every tool.** All router commands go through one program (`suncomm_run.py`). It refuses any command that could write to flash or change settings unless you have said yes to that exact command. Extra tools we needed on the router run only in its RAM. They vanish when it restarts, so nothing permanent is ever added.
3. **We read the router's own software instead of guessing.** The bootloader and the switch driver were "disassembled", meaning their machine code was turned back into readable instructions. This answered questions that would normally need a soldered cable:
   - secure boot is off;
   - the bootloader can start a 64-bit kernel;
   - the hidden network-recovery mode only starts if someone types a command;
   - exactly how the WAN socket's 2.5 Gbit/s link is switched on.
4. **We fixed what OpenWrt cannot do by itself:**
   - **Network switch:** the chip is a newer model ("family D") that standard OpenWrt rejects. We added tested community patches.
   - **WAN socket:** we wrote two new driver patches (953 and 954), using the exact register values the original Suncomm driver uses.
   - **5G modem:** a small patch (952) makes OpenWrt treat the modem as the Quectel model it really is. Without it there would be no PCIe data connection.
5. **We tested on the PC before touching the router.** The OpenWrt image was built in Docker, a sealed "box" on your PC. We then started it in emulators (QEMU, a software copy of a computer):
   - the kernel boots to its first program;
   - a real U-Boot accepts and starts the image;
   - the settings, firewall and LED scripts pass 19 of 19 checks;
   - the full system starts its services, including the web page.
6. **We found a way to test without the serial cable.** The router's bootloader reads a small settings area that is normally empty. We proved, live and in small steps, three things. Each time the area was put back to its original zeros afterwards, and the first 16 memory areas (the whole boot chip plus one NAND area) were then checked against the backup:
   - the bootloader really reads that area;
   - if the PC is not there, the router simply starts stock as usual;
   - the bootloader can run a "do this once" instruction safely.
   After that, the test image was placed in the **spare** firmware slot, and the slot was read back to confirm it is a perfect copy. The current stock firmware in the other slot was never touched.
7. **We used your hands and eyes where software could not see.**
   - Your button presses and cable moves told us which pin is which button, and which switch port is LAN1, LAN2 and WAN.
   - Your PCB photos confirmed the chips.
   - You approved each live test before it ran.

**What is still open.** We have not yet seen OpenWrt run on the real board. That is the next step ("N4"): a one-time start of the test image from the spare slot, with you at home to switch the power off and on. Some facts can only be seen on that first real boot:
- whether the WAN driver links;
- the 2.5G chip's exact address;
- which pin resets the switch;
- whether the modem's data path connects.

The UART (serial) adapter is still strongly recommended before the final flash, because the bootloader has no automatic way back if a flashed system fails to start.

---

## Part 2 — Technical body

### 2.0 Conventions

**Evidence classes**

| Class | Meaning |
|---|---|
| **PROVEN-LIVE** | Observed on the real router (read-only or approved test), with output saved (for 2026-11-30: `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md`) |
| **PROVEN-OFFLINE** | Proven on the PC: from backups, official source, compilation, emulation, or a checksum match |
| **INFERRED** | Strong deduction from several independent facts, but not observed directly |
| **ASSUMED** | Taken from a reference board or documentation, not checked on this unit |
| **OPEN** | Not answered yet. The "Limits" line says what will answer it |

**Platform facts used throughout**

| Item | Value |
|---|---|
| SoC | IPQ5018, 2× Cortex-A53 |
| RAM | 512 MB |
| SPI NOR | GD25LQ32, 4 MB, **1.8 V part**. Holds mtd0–14 |
| SPI NAND | GD5F1GQ5REYIG, 128 MB, 2 KiB pages, 128 KiB blocks. Holds mtd15–17 |
| Stock software | QSDK 11.5 / OpenWrt CC 15.05.1, kernel 4.4.60 32-bit |
| Bootloader | U-Boot 2016.01 (QSDK), built 27 Nov 2022 |
| Target | OpenWrt **main**, `qualcommax/ipq50xx`, Linux 6.18.64, aarch64 |

**Host:** Windows 11. Tools run in Git Bash and Python 3.14.4, and under Docker Desktop (engine 29.x, WSL2 VM about 3.7 GB). The PC has 7.7 GB RAM and **no Ethernet port**.

---

### 2.1 Full flash backup, bad NAND page repair and verification

- **Problem.** We needed a complete, trustworthy image of every partition before any change, because the NOR boot chain has no spare copy (APPSBL_1 is all 0xFF; QSEE_1, DEVCFG_1 and CDT_1 are all 0x00).
- **Why it was hard.**
  - The router only has BusyBox, and the active NAND slot was mounted read-write while it was dumped.
  - A plain `cat /dev/mtdN` with a matching md5 on both ends only proves that the transfer was faithful. It does not prove the read itself was right: a weak NAND page can be misread *before* the md5 is taken.
  - The stock kernel has `MTD_PARTITIONED_MASTER` off, so the unpartitioned NOR tail (0x3b0000–0x400000) and the last 3.5 MB of NAND cannot be read from Linux.
- **Method.**
  1. `suncomm_openwrt_recon.py --mode 3` dumped mtd0–17 over SSH (`nanddump` / `cat`) and compared a local md5 with a router-side md5 for each partition. All 18 matched.
  2. **Independent cross-check.** The official signed sysupgrade file was taken apart with our own FIT parser (`notes/tools/fit_list.py`, `fdtraw.py`), `ubi_reader` (`notes/tools/ubi_dump.py`) and PySquashfsImage (`sqfs_extract.py`). Its `ubi_rootfs` was then compared byte by byte with the backup of the active slot. Result: 2039 bytes differed, all inside one 2 KiB page.
  3. **Locate the bad page.** A scan of the UBI VID headers put it in PEB 176 (vol 3, LEB 109, page 11277).
  4. **Re-read on the router**, twice:
     - through UBI: `dd if=/dev/ubi0_3 … | md5sum` matched the official image;
     - raw: `dd if=/dev/mtd17 bs=131072 skip=176 count=1` gave 0 differing bits against the official image. The page in the backup had 8184 flipped bits.
  5. Patched the fresh block into the backup and kept the original as `.orig_with_bad_page`.
  6. **Full second pass.** Every one of the 496 PEBs of mtd16 and mtd17 was hashed twice on the router and compared with the backup. mtd16 was identical. mtd17 was identical apart from the repaired block.
  7. After every approved NOR write later in the project, the live md5 of mtd0–15 was compared again with the backup. The result was 16/16 each time.
- **What professionals normally do.** Dump with `nanddump` including OOB, or use an external programmer, then read twice and compare. Validating against a known-good vendor image is the strongest check, and we had one.
- **Tools.**
  - `suncomm_openwrt_recon.py`
  - BusyBox 1.30.1 `dd` / `md5sum` (router)
  - `ubi_reader` 0.8.16, PySquashfsImage 0.9.0
  - own `fit_list.py`, `fdtraw.py`, `ubi_dump.py`, `sqfs_extract.py`
  - Binwalk 2.3.3, Unblob 26.11.26 + sasquatch 4.5.1-6, unsquashfs 4.5.1 (Docker cross-checks)
- **Result.**
  - Byte-verified backup of mtd0–17.
  - The official 3.4.2 image is identical to the active slot.
  - The spare slot held older stock 1.5.2.
- **Evidence.**
  - `R/mtd_backup/` and `R/mtd_backup/backup_log.txt` (REPAIR note)
  - `R/extra/peb_md5_mtd16_read1/2.txt`, `R/extra/peb_md5_mtd17_read1/2.txt`, `R/extra/mtd17_peb176_now.bin`
  - `recon/official_3.4.2/`, `R/unpacked/`
- **Class.** PROVEN-LIVE (re-reads) + PROVEN-OFFLINE (match against the official image).
- **Limits.**
  - The NOR tail 0x3b0000–0x400000 and the NAND tail (last 3.5 MB) are not covered. They need U-Boot `sf read` / `nand read` over UART.
  - OOB bytes were not saved (not needed for a UBI restore).
  - Windows NTFS lost 8 case-twin files during extraction. This was fixed with case-preserving tar archives made inside Linux (`notes/tools/docker/make_rootfs_tars.sh`).

### 2.2 Safe router access

- **Problem.** We needed many scripted, non-interactive router commands from Windows without ever running a dangerous one by mistake.
- **Why it was hard.**
  - Dropbear 2019.78 offers only the `ssh-rsa` host key. paramiko 4+ and Windows OpenSSH key login do not accept it.
  - The router has no HTTPS-capable wget, no package manager, no `stty`, no listening `nc` and no python.
  - The firewall limits new TCP connections to the router to 25/s (burst 50).
- **Method.**
  - **SSH.** Python + paramiko **3.5.1** (`pip install --user "paramiko<4"`) with a password read from `suncomm_settings.json`. The password is never printed. `suncomm_run.py`:
    - runs one command per call;
    - has `--out` for binary output and `--stream` for long jobs;
    - retries the connection 3× (added after a collision with Nmap);
    - supports `SUNCOMM_VIA=ts|auto` for the Tailscale route.
  - **Blocklist.** A regex blocklist in `suncomm_run.py` refuses commands that write or reconfigure unless `--allow-write` is given. It covers:
    - flash: `mtd write/erase`, `flash_erase`, `flashcp`, `nandwrite`, `ubiformat`, `ubi*vol`, `ubiattach/detach`, `dd … of=`, `> /dev/mtd`;
    - system: `sysupgrade`, `fw_setenv`, `firstboot`, `jffs2reset`, `mkfs`, `reboot`/`poweroff`/`halt`;
    - configuration: `uci set/commit/…`, `> /etc/`, `rm` under system folders, init.d `stop/restart/disable`, `killall`, `wifi up/down`, `ifup/ifdown`, `opkg install/remove`, `passwd`, `chmod`/`chown`.

    `--allow-write` is used only for a command the owner has approved word for word. Side effect: read-only commands that happen to contain a blocked word are also refused. They were re-run with shell wildcards (`sys?pgrade`, `re?oot`), and one capture that had saved the BLOCKED message instead of the file was found and redone.
  - **RAM-only toolboxes** (`notes/tools/router_toolbox_install.sh`):
    - BusyBox **1.36.1** static armv7, from Alpine 3.20 `busybox-static` built in Docker `--platform linux/arm/v7`, installed at `/tmp/tools/busybox`. It has 305 applets (stock has 141), including `stty`, `nc -l -e`, `timeout` and `sha512sum`.
    - Alpine toolbox 1 in `/tmp/alpine`: tcpdump 4.99.4, socat 1.8.0.0, ethtool 6.7, iperf3 3.17.1, mtr 0.95, mtd-utils 2.2.0, i2c-tools 4.3.
    - Toolbox 2 in `/tmp/alpine2`: pciutils 3.12.0, iw 6.9, iproute2 `ss`, sysstat, procps-ng, Python 3.12.13, curl 8.14.1 with OpenSSL 3.3.7, htop, lsof.
    - The toolboxes run through the musl loader (`ld-musl-armhf.so.1 --library-path …`) with the launchers `/tmp/tools/arun` and `arun2`, so no chroot and no mounts are needed. All archives are sha256-checked (`recon/router_tools/SHA256SUMS`). They use about 60 MB of RAM. RAM was kept above 120 MB available.
  - **Uploads.** `notes/tools/router_put.py` (paramiko) refuses any destination outside `/tmp/` or containing `..`. It verifies sha256 after the upload, and `--untar` streams an archive straight into tar.
- **What professionals normally do.** Static helper binaries in tmpfs, or a USB stick, on a device with no package manager. Use a command allow/deny wrapper for automation.
- **Tools.** paramiko 3.5.1; `suncomm_run.py`, `suncomm_config.py`; `notes/tools/router_put.py`, `router_toolbox_install.sh`; `notes/tools/docker/build_toolbox2.sh`.
- **Result.** Hundreds of read-only router calls. Every flash write in the project went through an explicit `--allow-write` approval.
- **Evidence.** `recon/router_tools/` (archives, checksums, research outputs). Setup log in `notes/findings.md` § METHODS A.
- **Class.** PROVEN-LIVE.
- **Limits.**
  - A regex blocklist is not a sandbox, so we also relied on rule discipline: never run daemons with guessed options (see the `odhcpd -h` incident in §4).
  - Toolboxes vanish on every reboot and must be reinstalled.

### 2.3 U-Boot and secure-boot facts by disassembly

- **Problem.** Several questions normally need a UART console:
  - Is secure boot enforced?
  - Can this 32-bit QSDK U-Boot start a 64-bit kernel?
  - What triggers `bootrecovery`?
  - Is there an automatic slot fallback?
  - Can a key stop autoboot?
- **Why it was hard.**
  - No console cable was available.
  - The APPSBL is stripped Thumb-2 code.
  - The first Capstone attempt (2026-11-28) was stopped by Claude's own safety reviewer before the script existed.
- **Method.**
  1. **Live fuse.** `/sys/devices/system/qfprom/qfprom0/authenticate` = `0`.
  2. **String scans.** A Python regex over `mtd11_0_APPSBL.bin` found:
     - the default environment;
     - "Jumping to AARCH64 kernel via monitor", `arm64`/`AArch64`;
     - `bootz`, `GUNZIP ERROR`, "increase CONFIG_SYS_BOOTM_LEN", which means a full, non-TINY build;
     - "Hit any key to stop autoboot: %2d";
     - none of the `bootcount`, `altbootcmd`, `bootlimit` or `bootstopkey` strings.
  3. **Command table.** `notes/tools/uboot_xref.py` maps image layout file offset 0x3000 to VA 0x4a920000. It finds string addresses, then the 32-bit words that point to them, then decodes the `cmd_tbl` entries (name, maxargs, repeatable, handler). Handlers found: `bootipq` 0x4a922ae8, `bootrecovery` 0x4a922d48, `ipqgpio` 0x4a9221b8.
  4. **Disassembly.** `notes/tools/uboot_disasm.py` (Capstone **5.0.7**, Thumb-2) disassembles those handlers, resolves PC-relative literal loads to strings, and scans every halfword for BL/B calls to the recovery body.
  5. **Public source.** The same code base, CodeLinaro `qsdk/oss/boot/u-boot-2016` branch `NHSS.QSDK.11.5.5`, shows matching values: `CONFIG_SYS_TEXT_BASE 0x4A920000`, `LOAD_ADDR 0x44000000`, `BOOTM_LEN 64 MB`. Copies are in `notes/upstream/qsdk-uboot-11.5.5/` and `recon/research_refs/qsdk11.5_u-boot-2016_ipq5018.h`.
  6. **U-Boot's own DTB.** A gzip `dtb_combined.bin` at 0x52CD0 (found by Binwalk) was split into 20 DTBs and decompiled with dtc 1.6.1. `dtb_11` = MP03.5-C1. It gives UART GPIO 20/21, MDIO GPIO 36/37, PCIe PERST 18/15 and switch PHYs.
- **Findings.**
  - `bootipq` calls `qca_scm_call(8, 7, …)` = TrustZone `QFPROM_IS_AUTHENTICATE`. Result 1 takes the signed boot path. Our fuse returns 0, so the **unsigned path** is taken. This confirms the fuse result a second, independent way.
  - `bootrecovery` is reached only from its command-table entry. There is no button or automatic caller. It would TFTP `lede-firmware.bin` from 192.168.2.88 and rewrite APPSBL and UBI, so it must never be typed.
  - The slot comes only from BOOTCONFIG `primaryboot` through SMEM. There is no failed-boot counter. Hence **no automatic slot fallback**.
  - The U-Boot default env has `bootcmd=bootipq` and `bootdelay=1`. APPSBLENV is all 0x00, so U-Boot reports "bad CRC" and uses the built-in defaults.
- **What professionals normally do.** Capture a UART boot log, or use Ghidra/IDA on the bootloader. Cross-reference vendor GPL/QSDK source where it exists.
- **Tools.** Capstone 5.0.7, pyelftools 0.33, Python regex, Binwalk 2.3.3, dtc 1.6.1; `notes/tools/uboot_xref.py`, `uboot_disasm.py`, `fdtraw.py`.
- **Evidence.**
  - `recon/research_refs/uboot_disasm_handlers.txt`, `uboot_recovery_callers.txt`, `appsbl_strings.txt`
  - `R/toolscan/uboot_dtb/`
  - `R/recon.txt` §04 (fuse)
- **Class.**
  - Secure boot off: PROVEN-LIVE (fuse) + PROVEN-OFFLINE (code path).
  - Recovery only by console: PROVEN-OFFLINE.
  - 64-bit hand-off: INFERRED (strings + public source + sister boards AX830/GL-B3000).
  - No slot fallback: INFERRED (absence of strings).
- **Limits.** The real AArch64 hand-off through the TZ monitor, the autoboot key stop and slot behaviour after a failed boot are all OPEN until the first real boot (N4) or a UART session.

### 2.4 RTL8367S family-D switch support

- **Problem.** Mainline `rtl8365mb` supports only RTL8365MB-VC, RTL8367S (0x6367/0x00A0) and RTL8367RB-VB. Without support for this chip, OpenWrt would boot with **no working LAN sockets**.
- **Why it was hard.**
  - Stock `swconfig` reports "RTL8367SC" and does not show the chip ID.
  - Registers 0x1300/0x1301 cannot be read from stock without racing the vendor driver.
- **Method.**
  1. Python string and symbol scan of the stock module `/lib/modules/4.4.60/rtl8367s_gsw.ko`. It contains 347 `dal_rtl8367d_*` functions and 0 `dal_rtl8367c_*`.
  2. A32/Thumb-2 immediate scan of the probe at file offset 0x1460. It accepts **only chip ID 0x6642** and returns an error otherwise. 0x6367 appears nowhere. Since this driver works on the router (VLAN tagging, about 882k frames received on eth1), the chip **is** 0x6642, i.e. RTL8367S-VB ("family D").
  3. PCB photo: the marking reads RTL8367SC, which fits.
  4. Searched upstream:
     - kuncy7/openwrt-nss-edma PR #2 (patches 946/947, family D + VLAN). It was merged in the fork and tested on the sister TP-Link EX511 v2 at 1G.
     - OpenWrt PR #25101 is an unmerged draft.
  5. `notes/tools/docker/test_familyd_patches.sh` (GNU patch 2.7.6 in Docker) applied both patches on OpenWrt main 9f5cd5e + v6.18 with all realtek backports. Both apply cleanly. The first test was invalid because the image lacked GNU `patch`; the script now fails loudly in that case.
  6. In the tree they are named `pending-6.18/950-…` and `951-…`. After the build, the kernel source was checked for `.chip_id = 0x6642` and for the absence of `.rej` files.
  7. The CPU-link mode came from the stock DT `switch_mac_mode = <0xC>`. The openwrt/qca-ssdk enum `ssdk_port_wrapper_cfg` gives 12 = `PORT_WRAPPER_SGMII_PLUS` (2.5G), which matches `forced-speed = <2500>`. So the DTS uses `2500base-x` with the uniphy at 50 MHz. This rule holds for all 30 IPQ5018 DTS files in main. A 1G SGMII fallback DTS (25 MHz) is kept.
- **What professionals normally do.** Read the chip-ID register over MDIO from U-Boot, then port the vendor SDK paths into the DSA driver.
- **Tools.**
  - Python and pyelftools scans of the `.ko`
  - `test_familyd_patches.sh`
  - Docker OpenWrt build (§2.12)
  - `recon/research_refs/qca-ssdk_openwrt_ssdk_init.h` / `_ssdk_dts.c`
- **Result.** Family-D support is in every build since build 1. A fallback 1G image was built and its DTB verified (`sgmii`/1000/25 MHz vs `2500base-x`/2500/50 MHz).
- **Evidence.**
  - `notes/openwrt-port/patches-family-d/` (+ SHA256SUMS)
  - `recon/openwrt_familyd/familyd_apply.log`
  - `recon/openwrt_build_main/image_check.txt`
  - `notes/dts/ipq5018-suncomm-o2.fallback-1g-sgmii.dts`
- **Class.** Chip ID: INFERRED, strongly (the driver accepts only this ID and works on the router). Patches apply and build: PROVEN-OFFLINE. Working on this board: OPEN.
- **Limits.**
  - HSGMII 2.5G on family D has not been tested on hardware by anyone. The 1G fallback exists for that reason.
  - Expected first-boot reading of register 0x1300 = 0x6642 / version 0x0010.

### 2.5 WAN socket: SerDes 1 / port 7 patches 953 and 954

- **Problem.** The WAN socket (stock `wanport=5`, VLAN 2) is not one of the switch PHYs 0–4. The family-D patch deliberately does not advertise external interface 1 (port 7), so the WAN socket would be dead on OpenWrt. The owner's home network runs *through* this socket (an ASUS router sits behind it), so it is the critical path.
- **Why it was hard.**
  - There is no datasheet.
  - The patch hard-codes SerDes 0.
  - Stock has no read-only switch-register interface.
- **Method.** Disassembly of the stock driver with `notes/tools/ko_disasm.py`. It uses pyelftools + Capstone, **resolves relocations** (`R_ARM_CALL`/`JUMP24`/`THM_CALL`/`ABS32`) so calls and literals show symbol names, and uses `skipdata` for full functions. Results:
  - **`init_gsw`.** It forces both `EXT_PORT0` (0x10) and `EXT_PORT1` (0x11) to `MODE_EXT_HSGMII` (0xA) at 2500 full duplex with pause. So the WAN = external interface 1 = **physical port 7, HSGMII 2.5G on SerDes 1**. This corrected an earlier guess of "RGMII".
  - **`dal_rtl8367d_port_sgmiiNway_set`.** SerDes selector 0xd for EXT0 and **0xf** for EXT1.
  - **SDS1 sequence:**
    - clear 0x1305[7:4] and 0x1D70 bit 13;
    - write the same HSGMII jam table as the patch, via 0x6600 = 0xcf;
    - set 0x1D78 bits 9+10, then 0x1D78[4:0] = 0x12;
    - set 0x612f = 0x000c;
    - no 0x13E8 write (that register is EXT0 only).
  - **`.rodata` tables** are per mode, not per SerDes. The HSGMII table is byte-identical to the patch's `rtl8367d_sds_jam_hsgmii`.
  - **Rate limiters** (`dal_rtl8367d_rate_igr/egrBandwidthCtrlRate_set`): ingress `(port<<5)+0xF/+0x10`, egress `0x38C+2·port/+1`. These formulas reproduce the driver's port-6 registers exactly, which gives port 7 = 0xEF/0xF0 and 0x39A/0x39B.
  - **Line-rate bypass** 0x03F7: bit = logical port − 0xF, so EXT1 is bit 2.
  - **MIB cross-check.** `swconfig … port 5/6 get mib` shows that port 5 traffic mirrors the CPU port, which confirms port 5 = WAN.
- **Patches.**
  - **953**, made with `diff -u` against the exact post-950/951 build-tree file:
    - one phylink PCS per SerDes;
    - `rtl8365mb_sds_indacs_sel(priv, sds)` returns 13 or 15;
    - per-SDS read/write;
    - `rtl8367d_pcs_config_serdes(priv, sds, …)`;
    - `mac_select_pcs` by extint id;
    - advertises `{7, 1, SGMII|HSGMII}`.
  - **954:** port-7 rate limiters plus clearing bypass bit 2.
  - Both were compile-tested with the OpenWrt aarch64 musl cross-compiler and `KCFLAGS=-Werror` (rc 0), then built into builds 3–5.
  - **DTS:** `port@7` "wan", `2500base-x`, `fixed-link 2500`, the same as stock.
- **What professionals normally do.** Read the vendor SDK source, or trace register writes with a logic analyser or `regmap` debugfs on the stock system.
- **Tools.** `notes/tools/ko_disasm.py` (pyelftools 0.33 + Capstone 5.0.7); OpenWrt SDK cross-gcc in Docker; GNU patch/diff.
- **Evidence.**
  - `recon/research_refs/stock_init_gsw.txt`, `stock_dal8367d_ext.txt`, `stock_dal8367d_ext_registers.txt`, `stock_macForceLinkExt_full.txt`, `stock_gsw_probe.txt`
  - `recon/r9_wan/` (`compile_test.log`, `compile_test_954.log`, `stock_rate_set.txt`, `stock_port_mib_20261129.txt`)
  - `notes/openwrt-port/patches-wan/`
- **Class.** Register sequence: PROVEN-OFFLINE (disassembly). Compiles: PROVEN-OFFLINE. Link on hardware: **OPEN**.
- **Limits.**
  - Untested on silicon. If it fails, the SDS1 registers (0x1D78, 0x1305, 0x1D70) will be dumped on the RAM boot, and the ASUS moves to LAN1/LAN2 meanwhile (the owner agreed).
  - The PHY host-side rate adaptation below 2.5G is OPEN.

### 2.6 Modem PCI-ID patch 952 (MHI `quectel_rm5xx` profile)

- **Problem.** The RM520N-GL enumerates as `17cb:0308`, subsystem `17cb:5201` (Qualcomm IDs, not Quectel's). Mainline `pci_generic.c` would therefore bind the generic `mhi_qcom_sdx65_info`. Its data channel is `IP_HW0`, which only `mhi_net` binds. Our image uses MBIM, which needs `IP_HW0_MBIM`. So build 1 would have had **no PCIe data path**.
- **Why it was hard.** The fault only shows at run time. The build succeeds, and the modem would even show a control port.
- **Method.**
  - Read the stock PCIe IDs and the MHI debugfs. Stock channels: QMI0, IP_CTRL, DUN, IP_HW0.
  - Compared the channel tables in OpenWrt main's 6.18.64 `pci_generic.c`.
  - Adopted the approach of the GL-X3000 RM520N forum build: add `PCI_DEVICE_SUB(QCOM, 0x0308, QCOM, 0x5201)` → `mhi_quectel_rm5xx_info` before the generic entry. That profile gives MBIM 12/13, DUN 32/33, DIAG 4/5 and `IP_HW0_MBIM` 100/101.
  - Dry-run on the tree, then built. The compiled `pci_generic.c` contains the entry.
  - Read-only AT queries confirmed `data_interface 1,0` (data over PCIe), `pcie/mode 0` and `usbnet 0`. The USB side exposes only serial ports, so the "USB QMI fallback" is AT-only.
  - The S7 check found `/dev/mhi_QMI0` held by stock `quectel-CM`, so no second QMI client was started (it could drop the 5G link).
- **What professionals normally do.** Add an ID quirk to the driver table and confirm the channels on first boot.
- **Tools.** `curl` of upstream sources; diff/patch; AT via `microcom /dev/ttyUSB2` (queries only); `/proc/*/fd` scan.
- **Evidence.**
  - `notes/openwrt-port/patches-modem/952-…patch`
  - `recon/research_refs/openwrt-main-6.18.64_pci_generic.c`
  - `R/extra/mhi_debugfs.txt` (private: contains traffic metadata)
  - `recon/agent2_20261129/`
- **Class.** PROVEN-OFFLINE (table match, build). MBIM data on PCIe: **OPEN** (test E6).
- **Limits.**
  - ModemManager 1.24 may see two modem objects (PCIe + USB 2c7c:0801). A filter or pin is proposed in `notes/agent2_report_20261129.md`.
  - The ModemManager proto resets `allowedmode` to "any" unless `allowedmode '5g'` is set. It is set in the first-boot template.

### 2.7 WAN PHY identification (RTL8221B-VB-CG)

- **Problem.** Identify the 2.5G PHY behind the WAN socket and its MDIO address.
- **Method.**
  - Read-only `ls`/`cat` of `/sys/bus/mdio_bus/devices/*/phy_id` on stock. `90000.mdio:00` = **0x001cc849**, which mainline `drivers/net/phy/realtek` lists as RTL8221B-VB-CG. `88000.mdio:07` = 0x004dd0c0 (internal GE PHY).
  - The stock driver's RTL8226B helpers pass address **6** (paged OCP over C22, MMD via regs 13/14). This was decoded with `ko_disasm.py`.
  - The sister ODM board AlwayLink M01K43 (OpenWrt commit db7d264e47) also uses an RTL8221B-VB-CG at address 6.
  - PCB photo: a separate transformer on the WAN jack (NT24301S, different from the LAN parts) and a small chip with its own crystal under a thermal pad.
- **What professionals normally do.** Read PHY ID registers 2/3 over MDIO.
- **Tools.** sysfs reads; `ko_disasm.py`; mdio-tools 1.3.2 added to build 4+ for the RAM boot.
- **Evidence.** `recon/live_config_20261129/mdio_sysfs.txt`, `recon/research_refs/stock_init_gsw.txt`.
- **Class.** PHY model: PROVEN-LIVE. Address 0 (as the Linux probe saw it) versus 6 (as the stock driver uses it): **OPEN**. A read-only `mdio` scan on the RAM boot will settle it.
- **Limits.** GPIO 39 is pulsed as `phy-reset-gpio` of `mdio@90000` at boot (dmesg timing ~220 ms). That makes it most likely the PHY reset. This is INFERRED.

### 2.8 GPIO, LED and button mapping

- **Problem.** Map 8 LEDs, 3 buttons, the reset lines and their polarities without schematics.
- **Why it was hard.**
  - BusyBox has no `devmem`.
  - debugfs `gpio39 : out 0` looked like "low". The "0" is in fact the pin *function* field.
  - The stock pinmux node names swap GPIO 23 and 29.
  - Stock calls the LIGHT button "rfkill". On OpenWrt that key code would switch the WiFi off.
- **Method.**
  - **Register reads.** `notes/tools/gpioreg_read.py` uses toolbox Python with `mmap` of `/dev/mem` opened **read-only** (`O_RDONLY`, `PROT_READ`). It reads the TLMM at 0x01000000 + 0x1000·n: CFG (pull, func, drive, oe) and IN_OUT (in, out). Results:
    - GPIO 39 is output HIGH;
    - GPIO 33 is an input held high against its pull-down, a typical RESET_N net;
    - button and PERST polarities are active-low;
    - LED brightness 255 means pin high, so the LEDs are active-high.
  - **Press test.** `notes/tools/gpio_watch.py` polls the IN bit and `/sys/class/leds` every 0.2 s and prints only changes. While the owner pressed LIGHT, GPIO 23 went to 0, and each release toggled `lede:blue` (GPIO 40, the top 5G logo light).
  - **Eye + register.** the owner reported the colours she saw and these were matched against the pin levels: 5G 24/28, 4G 46/45, WiFi 30/31, logo 40/44. The power LED is hard-wired.
  - **Reset and MESH buttons** came from the stock DT `gpio_keys` and `/etc/rc.button/wps` (which starts mesh pairing): **38 = Reset**, **29 = MESH**. Reset was deliberately *not* press-tested on stock (factory-reset risk).
  - **Socket map.** A watcher polled `swconfig … port N get link` and the bridge FDB while the owner moved one cable. Result: LAN2 = port 0, LAN1 = port 1, WAN = ext port, ports 2–4 have no socket.
  - **Stock light logic** came from `notes/tools/ledeat_disasm.py`. 5G blue means RSRP ≥ −89 dBm. 4G is blue when `AT+CSQ` > 1, and SA answers 99, so it is always blue.
- **What professionals normally do.** Use a schematic or a logic analyser, or toggle pins from the U-Boot console.
- **Tools.** toolbox Python 3.12; `gpioreg_read.py`, `gpio_watch.py`, `ledeat_disasm.py`; swconfig/brctl.
- **Result.**
  - The DTS uses these LED/key maps, with key LIGHT changed from `KEY_RFKILL` to `BTN_0` plus `/etc/rc.button/BTN_0`.
  - Ports are reduced to lan1/lan2/wan.
  - The switch reset line is left out of the DTS (the switch is out of reset from power-on).
- **Evidence.**
  - `recon/router_tools/gpio_registers_20261129.txt`, `light_button_test_20261129.txt`, `socket_map_test_20261129.txt`
  - `recon/agent_20261129/`
- **Class.**
  - LIGHT, LEDs and sockets: PROVEN-LIVE.
  - Reset 38 / MESH 29: INFERRED (stock files).
  - Switch reset GPIO 33: INFERRED (AX55/EX511 precedent + external pull-up).
- **Limits.** The switch reset marker test (39 vs 33) is not possible on stock: it would leave the wired LAN down until a reboot, and stock has no register-write path. It stays a RAM-boot test (E3b).

### 2.9 IPv6: proving the carrier routes the whole /64

- **Problem.** LAN devices get no IPv6 on stock. The carrier gives one /64 on the NOARP raw-IP link and no prefix delegation. tcpdump showed DHCPv6 Solicits with no Advertise.
- **Method (each step approved, done in RAM only, fully undone).**
  1. **Relay test.** `/etc/config/dhcp` was backed up. An `ip6tables` HL 64 rule was added first, then odhcpd relay mode. Result: clients got SLAAC addresses, but traffic failed. Firewall counters showed replies arriving, but the router had **no /128 route** back to the clients. Stock odhcpd 2016 learns clients only from neighbour solicitations, which never come over a NOARP link. Everything was undone, with md5 checked against the original.
  2. **Source review.** Reading the current odhcpd (`ndp.c`) showed that modern relay learns routes only from kernel neighbour entries, so it could fail the same way on OpenWrt. This corrected our own earlier note.
  3. **Decisive test.** A /64 address was added on `br-lan` and `ping6 -I <LAN-side address> 2001:4860:4860::8888` was sent. 3/3 replies came back. This proves the **operator routes the whole /64 to the router**. Undone afterwards.
- **What professionals normally do.** On a mobile /64 without PD, use RFC 7278-style /64 extension, NDP proxy, or NAT66.
- **Result.** Method 1 for OpenWrt: the ModemManager/umbim proto publishes the /64 as `ip6prefix`, plus `lan.ip6assign 64` and odhcpd server mode. Relay is the second choice and NAT66 the third. This is in the first-boot template.
- **Tools.** tcpdump 4.99.4 (toolbox), ip/ip6tables, odhcpd source (`recon/agent_20261129/odhcpd_src/`).
- **Evidence.**
  - `recon/ipv6_test_20261129/`, `recon/ipv6_test2_20261129/` (`before.txt`, `undo.txt`)
  - `notes/openwrt-port/final-image/ipv6.md`
- **Class.** PROVEN-LIVE (routing). OpenWrt behaviour: OPEN (E11).
- **Limits.** The /64 changes on every reconnect, so a static stock setup is not viable. One tentative-DAD address failed, which is irrelevant to the result.

### 2.10 TTL / hop-limit rule

- **Problem.** the owner chose to keep stock's TTL 64 (it hides tethering).
- **Method.**
  - Read the stock mangle rules: `TTL_RULES --ttl-set 64` on `rmnet_mhi0.1`, excluding ICMP. Stock config sets `valv6 64`, but **no IPv6 rule exists** (a gap in stock).
  - Approved tcpdump capture of forwarded SYNs: 7/7 left with TTL 64.
  - Wrote `notes/openwrt-port/files/etc/nftables.d/10-suncomm-ttl.nft`, a mangle-priority postrouting chain on `oifname "wwan*"`. It sets TTL 64 for IPv4 (not ICMP) and hop limit 64 for IPv6, with ICMPv6 excluded so neighbour discovery keeps 255.
  - Checked with `nft -c` (nftables 1.1.6), then inside real fw4 in the QEMU system test (§2.13).
- **Evidence.**
  - `recon/careful_tests_20261129/ttl_capture.txt`
  - `recon/qemu_openwrt_test/qemu_test_result.txt`
- **Class.** Stock behaviour: PROVEN-LIVE. OpenWrt rule: PROVEN-OFFLINE. Interface name and real packets: OPEN (E11b).

### 2.11 Device tree writing and dt-schema validation (S1)

- **Problem.** Write a mainline DTS for a board nobody has ported, and make sure no property is silently ignored by a driver.
- **Method.**
  1. **Inputs:**
     - the stock live DTB (`/sys/firmware/fdt` → Python `fdt` 0.3.3) and U-Boot's `dtb_11`;
     - the MIBIB partition table, decoded by hand (magic 0x55EE73AA/0xE35EBDDB) because the mainline SMEM parser cannot split NOR and NAND, so the DTS uses fixed-partitions;
     - reference boards surveyed with `survey_boards.sh` over all `ipq5018*.dts`: Yuncore AX830 (near twin), GL-B3000, XUNISON D50, TP-Link AX55 and EX511 v2;
     - `realtek.yaml`.
  2. **Traps avoided:**
     - no `ethernet0` alias, because U-Boot would inject MAC 00:11:22:33:44:55;
     - `bootargs-append`;
     - `&pcie0` left disabled, because the Q6 WiFi processor owns it for the QCN6122;
     - the MAC comes from an nvmem cell at `ledeinfo`+0x18, checked against the stock br-lan MAC.
  3. **Caldata check:** for both 0x20000 ART blocks (0x1000 and 0x4c000), XOR16 = 0xFFFF, which is a valid Qualcomm calibration checksum.
  4. **Partition check:** all 18 partitions in the build DTB match the live `/proc/mtd` offsets and sizes.
  5. **Board files:** board-2 files were built with qca-swiss-army-knife `ath11k-bdencoder` from the stock BDFs (`make_board2.sh`).
  6. **Compile:** `build_dts.sh`. Final drafts give 0 errors, the same warning pattern as the reference boards.
  7. **S1:** `dtschema_check.sh` runs dt-schema **2026.9** with the Linux v6.18 bindings on the DTB extracted from the build-5 `.itb` (`dumpimage`), with the official GL-B3000 DTB as control. Ours gives 328 messages against 360 for the control. All 99 lines that appear only in ours were explained:
     - The schema forbids an `mdio` child under an MDIO-connected rtl8365mb, but v6.18 `rtl8365mb_setup()` → `rtl83xx_setup_user_mdio()` *requires* it. The schema is out of date, so the node stays.
     - The rest are cosmetic node names, which are logged for tidy-up.
  8. **Safety variants:**
     - `rootfs_1` (the stock fallback slot), `0:APPSBLENV` and BOOTCONFIG are read-only in the normal DTS;
     - in `ipq5018-suncomm-o2.ramtest.dts` **all 18 partitions** are read-only, plus a heartbeat LED (generated by `make_ramtest.py`).
- **What professionals normally do.** Base the DTS on the closest upstream board and run `make dtbs_check`.
- **Tools.** dtc 1.6.1, Python `fdt` 0.3.3, own `fdtraw.py`, dt-schema 2026.9, U-Boot `dumpimage`, qca-swiss-army-knife 52c3292.
- **Evidence.**
  - `notes/dts/*.dts` (header comments list the sources)
  - `recon/toolscan_dtc/`, `recon/toolscan_dtc_main/`
  - `recon/software_checks/s1_dtschema/`
  - `recon/bdf/out/`
  - `recon/live_config_20261129/dts_partitions_build3.txt`
- **Class.** PROVEN-OFFLINE. Hardware behaviour: OPEN.

### 2.12 Docker OpenWrt builds

- **Problem.** We needed reproducible OpenWrt main builds on a Windows PC with 7.7 GB RAM.
- **Method.**
  - `notes/tools/docker/openwrt_build.sh` runs in image `suncomm-openwrt-build` (`Dockerfile.openwrt-build`). It:
    - uses a case-sensitive named volume on F: (`openwrt-main`), with notes and BDFs mounted read-only;
    - is resumable, and applies patches 950–954 under `target/linux/generic/pending-6.18/`;
    - inserts the board snippets into `02_network`, `11-ath11k-caldata`, `platform.sh` and `ipq50xx.mk`, each dry-run tested on saved copies of main's files;
    - sets `DEVICE_DTS := ipq5018-suncomm-o2`. Attempt 1 failed because the default derived `ipq5018-o2`.
  - Variants: `openwrt_build_fallback.sh` (1G DTB), `openwrt_build_ramtest.sh` (safe DTS + private test files, restores the tree afterwards), `openwrt_build_final.sh` (final package set, test only).
  - **Resource rules:**
    - containers run with `--memory 3g`, `-j2`, detached, and watched with `docker wait`;
    - one heavy job at a time;
    - before long jobs, `docker run --rm --privileged alpine sh -c 'sync; echo 3 > /proc/sys/vm/drop_caches'` frees page cache in the Docker VM (it once had only 64 MB free with 1.4 GB slab);
    - the Docker disk was moved to F:.
  - Each image is checked after the build:
    - `fit_list.py`: FIT config `config@mp03.5-c1`, kernel gzip at 0x41000000;
    - the extracted DTB is decompiled;
    - BDF md5s and the manifest are checked;
    - the unpacked kernel size is checked against `BOOTM_LEN` 64 MB and against no overlap with the TFTP buffer at 0x44000000.
- **Builds.**

  | Build | Content |
  |---|---|
  | 1 | Base port with switch patches 950/951 |
  | 2 | + modem patch 952, Tailscale, MBIM, TTL rule |
  | 3 | + WAN patch 953, ports, LIGHT button, WLAN LEDs |
  | 4 | + patch 954, mdio-tools, ModemManager |
  | 5 | Stock slot read-only |
  | ramtest | Every partition read-only (29,398,704 B, sha256 769b2f25…) |
  | final-test | Final package set (test only) |

- **What professionals normally do.** Use the OpenWrt buildroot on Linux CI, sometimes in containers with pinned commits.
- **Evidence.**
  - `recon/openwrt_build_main/` (`images*/` + `SHA256SUMS`, `build*.log`, `image_check.txt`, `build_error_attempt1_dts_name.log`)
- **Class.** PROVEN-OFFLINE.
- **Limits.** The tree tracks main r38618 (9f5cd5e). Family-D support is not upstream, so this is a custom build until it is merged.

### 2.13 QEMU system test, 19/19 (`qemu_openwrt_test.py`)

- **Problem.** Test our add-ons on a real 64-bit OpenWrt, with real fw4 and nftables, before any hardware run. The add-ons are the first-boot script, the TTL/HL nft include and `signal-leds.sh`.
- **Method.**
  - The official OpenWrt SNAPSHOT r38634 armsr/armv8 initramfs ran in `qemu-system-aarch64` inside a Debian container (768 MB cap), driven by `pexpect`.
  - The first-boot template was filled with **fake** SSIDs and key.
  - A fake `mmcli` and a fake ModemManager process were used for the LED script.
- **Harness problems solved (8 runs).** None of them were bugs in the router files.
  - apt waited 2 h on a debconf prompt; fixed with `DEBIAN_FRONTEND=noninteractive`.
  - `efi-virtio.rom` was missing; fixed with `romfile=`.
  - The prompt regex had to match `root@(none):~#`.
  - Kernel messages mixed into the output; fixed with `dmesg -n 1`.
  - **OpenWrt BusyBox has no `base64`**, so files arrived as 0 bytes. They were instead typed in through `head -n N` and checked with md5.
  - tty line endings arrived as `\r\r\n`.
  - The LED script needs a ModemManager process running, so a fake one was added.
- **Result.** 19/19 PASS:
  - every uci value from the first-boot script is present;
  - fw4 loads chain `suncomm_ttl` and `fw4 check` passes;
  - the LED colours follow the rule for the fake values.
- **Evidence.** `notes/tools/docker/qemu_openwrt_test.py`, `queue_after_final_build.sh`, `recon/qemu_openwrt_test/qemu_test_result.txt`.
- **Class.** PROVEN-OFFLINE.

### 2.14 Real-rootfs smoke test under qemu-user (S2)

- **Method.** `rootfs_smoke_test.sh`:
  1. unpack our final-test `sysupgrade.bin` → squashfs → tar;
  2. `docker import` it as an arm64 image (run through qemu-user binfmt);
  3. fake the board name `suncomm,o2` with a preinit hook (Docker has no DTB);
  4. boot procd and check board.json, `config_generate`, the uci-defaults, the services and LuCI.
- **Result.**
  - Services start in about 35 s: netifd, dropbear, odhcpd, uhttpd, ModemManager 1.24.0, tailscale 1.104.6, collectd, adblock, nlbwmon, watchcat, and the others.
  - `br-lan` = lan1 lan2 wan.
  - LuCI answers with 403 + login-required, which is normal before login.
  - **Fix found:** watchcat ran only its package default (reboot after 6 h). The first-boot template now first restarts the `wwan` interface after 10 min without ping, keeps reboot as the last resort, and sets `unlockbands 0` so the 5G lock is never undone.
- **Evidence.** `recon/software_checks/s2_rootfs/result.txt`, `recon/software_checks/s2_run.txt`.
- **Class.** PROVEN-OFFLINE.
- **Limits.** nftables cannot run under qemu-user (covered by §2.13). There are no radios in this test.

### 2.15 Kernel boot in QEMU with a guest-RAM dump (S3)

- **Problem.** Our kernel has only the Qualcomm MSM serial driver, which QEMU does not emulate, so there is no visible console.
- **Method.** `kernel_boot_test.sh`:
  - extract FIT part 0 from the build-5 `.itb` (27.5 MB gzip → 36.5 MB arm64 Image);
  - boot it in `qemu-system-aarch64 -M virt`, Cortex-A53 ×2, 512 MB, QEMU's own DTB, `-nic none`;
  - after 150 s, save guest RAM with the QEMU monitor `pmemsave`, then read the printk records out of memory.
  - Trap: the filename must be quoted (`pmemsave … "/tmp/mem.bin"`), or the `/` is parsed as division. Hits for "Kernel panic"/"Oops" turned out to be format strings in the image, not log records.
- **Result.** Real records found:
  - CPU 0x410fd034;
  - PSCI v1.1;
  - 2 CPUs up;
  - memory 474524K/524288K;
  - **`Run /init as init process`** at 1.78 s.
- **Evidence.** `recon/software_checks/s3_kernel/`.
- **Class.** PROVEN-OFFLINE.
- **Limits.** IPQ5018 clocks, pinctrl and drivers are untested.

### 2.16 U-Boot `bootm` test with a stock-like U-Boot (S4)

- **Method.**
  - `uboot_build_like_stock.sh` builds U-Boot v2023.01 `qemu_arm64` configured like the stock QSDK build: `# CONFIG_FIT_SIGNATURE is not set`, `SYS_BOOTM_LEN 0x4000000`, gzip on.
  - `uboot_bootm_test.py` loads our `.itb` at 0x44000000 and replays the planned sequence: `setenv fdt_high 0x4A400000` (as in stock `bootipq`), `iminfo`, `bootm 0x44000000#config@mp03.5-c1`.
- **Pitfall.** Debian's ready-made `u-boot-qemu` refused the image with "Signature checking prevents use of unit addresses (@) in nodes". This is a 2021 hardening (CVE-2021-27097/27138). The stock 2016 binary does not contain that message, and stock firmware itself uses `config@` names, so this is not an issue on the router. Hence the stock-like build.
- **Result: 11/11.**
  - The config was selected and the crc32 + sha1 hashes passed.
  - The gzip kernel unpacked to 0x41000000.
  - The FDT loaded at 0x4a3f6000, just below `fdt_high`.
  - `Starting kernel ...` was printed.
  - Controls: a wrong config name was refused, and an image with zeroed bytes failed the hash check.
- **Evidence.** `recon/software_checks/s4_uboot/`.
- **Class.** PROVEN-OFFLINE (not the stock binary).
- **Limits.** The 32-bit → AArch64 hand-off through the TrustZone monitor only exists on the real board. Emulating the stock binary with Unicorn (S5) was skipped as low value.

### 2.17 Network RAM boot through the U-Boot environment (APPSBLENV)

- **Problem.** We needed to RAM-boot OpenWrt without a UART cable. `kexec` was ruled out: stock has `# CONFIG_KEXEC is not set`, and stock is 32-bit while our kernel is 64-bit.
- **Idea.** U-Boot reads `0:APPSBLENV` (mtd10, NOR, 64 KiB). Today it is all zeros, so U-Boot reports "bad CRC" and uses its defaults. A temporary environment with a guarded `bootcmd` can try TFTP first and fall through to `bootipq` (stock).
- **Method.**
  - **P1 (facts, read-only):**
    - mtd10 is erasesize 4 KiB and writable;
    - vendor `/etc/fw_env.config` = `/dev/mtd10 0x0 0x10000 0x1000`;
    - U-Boot 2016 `netretry` and TFTP timeouts come from its source;
    - hush, `if` and `ping` exist (from strings).
  - **P2:** `notes/tools/make_uboot_env.py` builds the blocks: CRC32 LE + `key=value\0…`, padded to 0x10000, with defaults copied 1:1 from the APPSBL default-environment block. The blocks are:
    - a marker block;
    - a RAM-boot block (`run rb_net; if ping ${serverip} && tftpboot 0x44000000 suncomm-test.itb; then bootm 0x44000000#config@mp03.5-c1; fi; bootipq`);
    - the original zeros.

    They were checked independently with libubootenv `fw_printenv -c`.

    **Safety finding:** stock Linux scripts read `serverip` through `fw_printenv` (acfg, crash-dump upload). So `ipaddr`/`serverip` are **not stored**. They are set only inside U-Boot by `rb_net`.
  - **P3/P3b:** QEMU rehearsals with the stock-like U-Boot (`uboot_env_rehearsal.py`, `uboot_env_timeout.py`), 9/9 passed:
    - server refuses → `bootipq`;
    - server serves → `Starting kernel`;
    - one flipped byte → refused;
    - nobody answers → falls through after 20 s.
  - **P5 (live, approved).** `mtd write … 0:APPSBLENV` failed with "Could not open mtd device: 0", because stock `mtd` cannot parse the colon in the name. So the write was done as a **guarded** write to `/dev/mtd10`: `[name = 0:APPSBLENV] && [size = 65536] && [md5 ok] && mtd write …`, followed by a read-back md5. After the reboot, `/proc/cmdline` contained `suncomm_envtest=1`. This **proves U-Boot reads this area and the size and CRC are right**. Restored to zeros afterwards.
  - **P6 (live, remote over Tailscale).** RAM-boot block written, reboot with no PC present → stock came back by itself. Restored to zeros.
  - **Post-check:** the live md5 of mtd0–15 (15 NOR parts + NAND TRAINING) matched the backup, 16/16.
- **What professionals normally do.** Use the UART console, or the vendor's own recovery path. Driving U-Boot through `fw_setenv` with a fail-safe `bootcmd` is a known no-console technique.
- **Tools.** `make_uboot_env.py`; libubootenv `fw_printenv`; QEMU + U-Boot v2023.01; stock `mtd`; `notes/tools/tftp_ro_server.py`.
- **Evidence.**
  - `recon/uboot_env/`
  - `recon/software_checks/p3_env/`
  - `notes/software_ramboot_plan.md`
  - raw router output: `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §P1, §P5, §P6, §"Flash integrity after P6", §J2
  - git commits `dbd36cf`, `4c26ad8`, `84cba8b`
- **Class.** U-Boot reads APPSBLENV: PROVEN-LIVE. Way back without PC: PROVEN-LIVE. TFTP RAM boot (P7): **OPEN**.
- **Limits.**
  - P7 needs a wired PC, and this PC has no Ethernet port.
  - Without a console we cannot see whether U-Boot's network even started in P6 (the fall-through was quick). That is why Method 2 (§2.18) was designed.

### 2.18 NAND one-shot method (no cable, no PC)

- **Idea.** Stock `bootipq` already loads a kernel from NAND through UBI. So the test image can be put in the **spare** slot and loaded from there **once**, with a "done" flag that is saved *before* anything is loaded.
- **Facts.**
  - `bootipq` calls `fdtdec_get_int(blob, 0, "spi_nand_available", 0)`. U-Boot's `dtb_11` has no such property, so the NAND device is `nand device 0`.
  - U-Boot has `test`, `saveenv`, and `ubi part/read`.
  - Spare slot = mtd16 "rootfs_1" at 0x80000, 0 bad blocks.
- **One-shot logic.** `bootcmd = if test "${rb_armed}" = yes; then setenv rb_armed done; if saveenv; then run rb_go; fi; fi; bootipq`. `bootcmd` itself is never changed while it runs, which avoids hush reading a freed string. If `saveenv` fails, nothing is loaded. After any hang, a power cycle runs plain `bootipq` (stock).
- **Method.**
  - **N1:** `make_ramtest_ubi.sh` runs `ubinize -p 128KiB -m 2048 -s 2048 -O 2048`, with one dynamic volume "kernel" = the RAM-test `.itb`. Verified with `ubi_reader`: the extracted volume sha256 equals the `.itb` sha256.
  - **N1b rehearsal (PC):** `uboot_once_rehearsal.py`, 6/6. QEMU's U-Boot cannot save its env, which proves the safety branch: `rb_go` is not run and `bootipq` follows.
  - **N2 (live).** Wrote `env_once_test` (`rb_go` only echoes) and rebooted. `fw_printenv rb_armed` = `done`, so the **real U-Boot ran `test` and `saveenv` itself**. It also saved runtime variables (`fdt_high`, `machid`, …) but no `serverip`. Zeros were written back, and NOR md5 16/16 matched the backup, so `saveenv` wrote only APPSBLENV.
  - **N3 (live).** Guards first: mtd16 = rootfs_1 at 524288; ubi0 on mtd17; no ubi1; file md5 checked. Then `ubiformat /dev/mtd16 -y -f /tmp/ramtest.ubi` (496 PEBs). Verified with `ubiattach -m 16 -d 1`, then `head -c 29398704 /dev/ubi1_0 | sha256sum` = 769b2f25… (equal to the `.itb`), then `ubidetach` (it printed a harmless error). The active slot (mtd17) was not touched. The old 1.5.2 copy in the spare slot was replaced; the backup `mtd16_rootfs_1.bin` exists.
- **What professionals normally do.** A/B slot testing with a bootcount or "try once" flag, like U-Boot `bootcount`/`altbootcmd`. This U-Boot has neither, so one was built out of `test` + `saveenv`.
- **Tools.**
  - mtd-utils `ubinize`/`ubiformat`/`ubiattach` (stock and Docker)
  - ubi_reader
  - QEMU U-Boot
  - `notes/tools/docker/make_ramtest_ubi.sh`, `uboot_once_rehearsal.py`
- **Evidence.**
  - `recon/ramtest/nand/`
  - `recon/uboot_env/env_once_test.bin`, `env_nand_ramtest.bin`
  - `notes/software_ramboot_plan.md`
  - raw router output: `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md` §"Spare-slot facts", §N2, §N3
  - commits `e897aca`, `f122499`
- **Class.** One-shot `saveenv` on the real U-Boot: PROVEN-LIVE. Image in the spare slot: PROVEN-LIVE.
- **Limits.**
  - **N4** (write `env_nand_ramtest`, reboot, watch the heartbeat, run `p7_ramtest_checks.sh` over the test Wi-Fi or SSH, power-cycle, write zeros) is OPEN and needs the owner at home.
  - **N5** (restore the spare slot from the backup) is pending.
  - Residual risk: U-Boot's own `saveenv` writes NOR. Mitigation: it was proven to write only APPSBLENV (N2), and NOR md5 is checked after each step.

### 2.19 Tailscale tunnel on stock

- **Problem.** Remote work once the PC left the router's LAN. The WAN is CGNAT, so only an outbound tunnel can work. The stock kernel's RAM is small, and the old vendor-style script was unsafe (`curl -k`, overwriting `resolv.conf`).
- **Method.**
  - Official `tailscale_1.104.7_arm.tgz` (sha256 checked against the official value) run in `/tmp` with the backed-up state.
  - Settings: `--tun=userspace-networking`, `--accept-dns=false`, `--netfilter-mode=off`, advertising 192.168.100.0/24.
  - **Autostart (approved)** with `notes/tools/tailscale_init_stock.sh`. At boot, in the background, it:
    1. waits for the WAN IP and a sane clock;
    2. downloads into RAM;
    3. **verifies sha256** (up to 6 tries);
    4. starts. The state is kept in `/overlay/tailscaled.state`.
  - **RAM insight.** The stock kernel has `vm.panic_on_oom=1` and `kernel.panic=3`: running out of memory reboots the router after 3 s instead of killing a process. This is a likely cause of the past "auto restarts". Fixes:
    - delete the 32 MB CLI after `up`;
    - run `tailscaled` with `GOMEMLIMIT=40MiB GOGC=50`.

    Result: +30 MB available.
  - **Monitoring.** `notes/tools/memwatch.sh` in `/tmp`, started with `start-stop-daemon -S -b`, because `nohup … &` died when the SSH session ended. It lives in RAM only: restarted after P6, **not** restarted after the N2 reboot (14:51), so it is not running now (INFERRED).
  - **PC side.** Accepting the subnet route made Windows send the home LAN through the tunnel. Fixed with `--accept-routes=false`. `suncomm_config.py` gained `SUNCOMM_VIA=ts|auto`.
- **Evidence.**
  - `recon/tunnel_20261130/`
  - `notes/findings.md` § "Tailscale tunnel" / "RAM stability"
  - The node identity and state are private and are not reproduced here.
- **Class.** PROVEN-LIVE (tunnel, autostart after reboots in P5/P6/N2). panic_on_oom as the cause of past reboots: INFERRED.

### 2.20 Modem DIAG capture (QCSuper)

- **Problem.** We wanted to see the 5G signalling (RRC) read-only. A first attempt concluded "DIAG locked", which was **wrong**: stock BusyBox has no `stty` and no listening `nc`, and `microcom -X` was not raw enough.
- **Method.**
  - On the router, BusyBox 1.36: `stty -F /dev/ttyUSB0 raw -echo …`, then `nc -l -p 2500 -e sh -c "cat /dev/ttyUSB0 & cat > /dev/ttyUSB0"`.
  - On the PC, QCSuper (git 65e1477) in Docker: `--tcp 192.168.100.1:2500 --info`, then `--pcap-dump --reassemble-sibs`.
  - Decoded with tshark 4.0.17 + QCSuper's NR RRC Lua dissector.
  - QCSuper only sets temporary log masks. No modem settings were changed.
  - Wrapped as `notes/tools/qcsuper_capture.sh`.
- **Result.**
  - NR RRC release 16.
  - Operator load-balancing between two n78 carriers (event A5, measurement gaps 6/80 ms).
  - The n28 secondary cell is strong but noisy.
- **Evidence.** `R/extra/diag_*` and `recon/router_tools/diag_capture_afternoon_20261129.*`. These are **private**: they may contain temporary identities.
- **Class.** PROVEN-LIVE.

### 2.21 Network and vulnerability scans

- **Method.**
  - **Nmap 7.93** in Docker. The first `-p- -T4` tripped the router's SYN-flood rule and SSH dropped. The re-runs stayed under the limit: `--max-rate 15–18`, and 65,535 ports in 8 resumable chunks (`scan_nmap_chunks.sh`, about 3.9 h). Open: **22, 53, 80** only, which matches the router's own socket list.
  - **ssh-audit:** weak `ssh-rsa`/SHA-1 algorithms.
  - **Syft 1.57.2 + Grype 0.122.1:** 141 CVEs, a lower bound because opkg packages are not matched.
  - **NVD API 2.0** lookups per product: dnsmasq 2.80 has 14, Linux 4.4.60 has thousands.
  - **Trivy 0.76.2:** OpenWrt is unsupported, so no vulnerability scan; the secret scan was clean.
- **cve-bin-tool 3.4 was blocked by RAM.** 7 runs failed (gsutil, OOM, an empty DB, NVD HTML, a Docker crash, HTTP 500, then its own `--memory 3g` cap). The first NVD import needs more than 3 GB, and the PC has about 1 GB free. Status: KIV.
- **Evidence.** `recon/toolscan_nmap/`, `recon/toolscan_pro/`.
- **Class.** PROVEN-LIVE (ports). CVE coverage: PARTIAL.

### 2.22 Signal logger

- **Method.** `notes/tools/signal_logger.py` runs on the PC. Every 10 min it opens one short SSH session that reads `AT+QENG="servingcell"`, `AT+QTEMP`, thermal zones, load and rmnet byte counters, and appends a row to a CSV. Nothing is written on the router.
- **Result.**
  - Always NR5G-SA.
  - The two n78 carriers split about 73 % / 23 %.
  - Modem 53–59 °C, SoC 64–66 °C.
- **Lessons.**
  - The PC slept overnight. A PowerShell keep-awake helper failed because of an Int32 overflow on `0x80000001`; it was fixed with `[uint32]2147483649`.
  - Long jobs should stream their output, so they can be stopped without losing data.
- **Evidence.** `recon/signal_log/`, `R/extra/signal_log_20261129*.csv`.
- **Class.** PROVEN-LIVE.

### 2.23 TFTP server that replies from port 69 (`tftp_ro_server.py`)

- **Problem.** tftpd-hpa in Docker timed out on the router. Standard TFTP servers answer from a random UDP port, and Docker Desktop on Windows only forwards replies from the published port.
- **Method.** Our own read-only server answers *from* port 69. This works because clients lock onto the port of the first reply. It supports blksize/tsize/timeout, refuses uploads, and refuses paths outside its root.
- **Result.**
  - The router's stock `busybox tftp -g -b 1468` fetched the 15.8 MB `.itb` in 50 s, with a matching sha256.
  - A tftp-hpa client test with 512-byte blocks (the U-Boot default) also passed.
  - No firewall change was needed.
- **Evidence.** `recon/openwrt_build_main/tftp_test_20261129.txt`.
- **Class.** PROVEN-LIVE (BusyBox client). Real U-Boot client: OPEN.

### 2.24 UART preparation

- **Method.**
  - `notes/tools/uart_assistant.py` (pyserial 3.5):
    - catches the 1 s autoboot;
    - runs only read-only commands (`version`, `printenv`, `bdinfo`, `smeminfo`, …);
    - has a regex blocklist (`saveenv`, `sf/nand erase|write`, `bootrecovery`, `fuseipq`, `mw`, `reset`, `tftpboot`, `run`, …);
    - logs everything.
  - It was tested against a real U-Boot 2023.01 in QEMU over TCP serial. The test found a stale-prompt bug (queued prompts left over from the Enter burst), which was fixed by draining the input and matching each command's own echo.
  - **Depthcharge 0.6.0** was checked read-only (`depthcharge-inspect` without `-A`/`-R`) through `socat` PTY, because it cannot take pyserial URLs.
  - **Voltage.** The NOR is a 1.8 V part (dmesg `gd25lq32`), so a plain 3.3 V CH341A is unsafe. The adapter must do 1.8/3.3 V, and the J45 TX level must be measured first.
- **Evidence.**
  - `notes/tools/uart_day.md`
  - `notes/openwrt-port/final-image/uart_j45.md`
  - `notes/tools/hardware_to_buy.md`
  - `recon/uart/depthcharge/`
- **Class.** PROVEN-OFFLINE. The real console: OPEN (no adapter yet).

### 2.25 First-boot generator (private)

- **Method.**
  - A template **without secrets** is kept in git: `notes/openwrt-port/final-image/files/etc/uci-defaults/99-suncomm-firstboot`. It sets:
    - hostname and timezone;
    - LAN, `ip6assign 64`, `packet_steering`;
    - `wwan` = ModemManager with `allowedmode 5g`;
    - DHCP and the ASUS lease;
    - WiFi per band (country MY, `sae-mixed` + PMF);
    - signal LEDs and watchcat.
  - `notes/tools/make_firstboot.py` fills in the stock SSIDs/key from the private backup into `recon/firstboot/files/` (git-ignored). It never prints the key.
  - The root password is left for the owner to set.
  - Tested in the `openwrt/rootfs:x86-64` container (exit 0, all values present) and in §2.13.
- **Evidence.** `recon/firstboot_test/result2.txt`.
- **Class.** PROVEN-OFFLINE.

### 2.26 Rescue kit and restore levels

- **Method.**
  - Restore procedures (Levels 1–4) are written in `notes/openwrt-port/RESTORE_STOCK.md`.
  - The slot switch is a single byte (BOOTCONFIG offset 0x80). OpenWrt main's `set_bootconfig_primaryboot` was run under BusyBox 1.36 ash on copies of our BOOTCONFIG, and the result is byte-identical to our prepared file (`recon/bootconfig/helper_test/`).
  - A second copy of the material (RAM-test images, signed stock image, BOOTCONFIG files, guides, TFTP server, `KIT_SHA256SUMS`) is kept outside the project folder; the location is given in `RESTORE_STOCK.md`.
  - The owner holds copies of the mtd backup.
- **Stock re-flash hazard.**
  - Stock `sysupgrade -T` of the signed 3.4.2 image showed "verify ok", then failed `platform_check_image`.
  - Its script calls `reboot` if `dumpimage -c` fails, **even in test mode**.
  - So Level 3 cannot reinstall the same version, and `sysupgrade -T` must never be run on stock again (`recon/careful_tests_20261129/sysupgrade_T_stock342.txt`).
- **Class.** The slot-switch file: PROVEN-OFFLINE. Restore Levels 1–2: INFERRED (they need UART). Level 4 (programmer): ASSUMED.

---

---

## Part 3 — Compatibility problems found and solved (2026-11-30 → 2026-12-02)

Every row is a real incompatibility between the Suncomm O2 Pro hardware and stock OpenWrt that we found **on the router**, in N4-auto test runs from the spare NAND slot, with nothing installed. Each row gives the tool that found it, the cause, the fix and the evidence. Evidence classes are as in 2.0.

### 3.1 In plain words (for the owner)

| # | What did not work | How we found out | What it really was | How it is fixed now | Proof |
|---|---|---|---|---|---|
| 1 | OpenWrt did not see the network switch | switch chip ID read on the router | the switch is a newer "family D" model the driver did not know | community patches 950/951 + our patch 955 | switch found, runs 5–6 |
| 2 | Flash storage read errors | read-back checksums in the test run | wrong error-correction setting (4 instead of 8) | device tree ECC = 8 | identical read-back, run 4 |
| 3 | Wi-Fi calibration not loaded | Wi-Fi start-up log | calibration file name mismatch | corrected name | both radios start, run 6 |
| 4 | 5G modem missing | PCIe scan empty | modem power pin (GPIO 27) was off | power pin set in device tree + start-up settings | modem found, runs 6–12 |
| 5 | Modem not recognised by Linux | PCI ID list | this Quectel version has its own ID (17cb:5201) | patch 952 | 5G data, WireGuard 127 Mbit/s |
| 6 | 2.4 GHz Wi-Fi silently restarted the router | timeline of test runs | 2.4 GHz started too early during boot | start it 130 s after boot (`wifi24-late`) | stable since run 8f |
| 7 | Saving start-up settings from OpenWrt failed | `fw_setenv` error | the settings flash is erased in 64 KiB blocks | correct block size in `fw_env.config` | works, install rehearsal v2 |
| 8 | Modem missing when OpenWrt starts from flash | flash-boot rehearsal | stock U-Boot switches the modem power off | our start-up setting powers the modem first | install rehearsal v2 |
| 9 | Safe way back to stock without touching boot code | QEMU U-Boot emulation + live rehearsals | U-Boot 2016 lacks some script commands | simple counter: after 3 failed starts → stock | 4 flash starts + fallback proven |
| 10 | WAN socket chip unmanaged | chip registers read with `mdio` | nobody set up the 2.5G WAN chip | Linux driver for the RTL8221B via device tree | 2.5 Gbit/s link with the ASUS |
| 11 | **WAN and LAN sockets passed no data** (only the link light) | 12 test runs, packet captures, loopback tests | the switch hands every frame to the CPU **without its port label**; Linux dropped them | "headerless" switch mode (patch 956): the switch works as a plain built-in switch | **ASUS got an address from OpenWrt**, run 24b |
| 12 | Speed lower than stock (50–80 vs ~330 Mbit/s with real clients) | dress rehearsals + black box (Part 3b) | small modem receive ring + all modem work on one core; flow offloading caused stalls | patch 957, RPS/IRQ split, offloading off → 120–320 Mbit/s; one freeze case still open | DR3, DR6–DR8b |

### 3.2 Technical detail per problem

**P1 — RTL8367S-VB (family D) not supported.**
- **How found:** disassembly of stock `rtl8367s_gsw.ko` with `notes/tools/ko_disasm.py` (pyelftools + Capstone, relocations resolved). It contains only `dal_rtl8367d_*` code, and its probe accepts only chip ID 0x6642. Mainline `rtl8365mb` rejects that ID.
- **Fix:** gusfm's family-D patches from kuncy7/openwrt-nss-edma, renumbered 950/951, plus our patch 955, which accepts any family-D revision (ours is 0x0050).
- **Evidence:** PROVEN-LIVE, runs 5–6 ("found an RTL8367S-VB switch").

**P2 — NAND ECC.**
- **Symptom:** in run 3 (ECC 4), every PEB written by stock gave ECC errors −74 and "both volume tables are corrupted".
- **How found:** the test image read 5 stock-written PEBs of the spare slot and compared their md5 with the image.
- **Fix:** `nand-ecc-strength = <8>` (BCH 8 per 512 B, as stock QSDK uses).
- **Evidence:** PROVEN-LIVE, run 4 (byte-identical, 0 corrected bits).

**P3 — ath11k calibration name.**
- **Symptom:** run 5 logged "failed to load CAL data".
- **Fix:** corrected name in the caldata hotplug script (commit b00a040, applied by `fix_caldata_case.py` in the build).
- **Evidence:** PROVEN-LIVE, run 6.

**P4/P8 — Modem power (GPIO 27).**
- **Symptom:** run 5 logged `qcom-pcie … Device not found`.
- **Cause:** the stock DT sets `sdx_power_gpio` output-high. Stock U-Boot `bootipq` drives it low, and stock Linux raises it again.
- **Fix:**
  - A DTS GPIO hog.
  - For flash boots, the install start-up setting (`env_install_v2`) raises GPIO 27 before loading the kernel, because `pcie-qcom` cannot re-probe (T16).
- **Evidence:** PROVEN-LIVE, runs 6–12 and install rehearsal v2.

**P5 — Modem PCI ID.**
- **Cause:** the RM520N-GL here is `17cb:0308` with subsystem `17cb:5201`, which the driver did not list.
- **Fix:** added to `mhi_pci_generic` as `quectel_rm5xx` (patch 952).
- **Evidence:** PROVEN-LIVE: MBIM data, ModemManager, the 5G-only lock read back, and speed/WireGuard in runs 10–12.

**P6 — 2.4 GHz early-start reset (T9b).**
- **How found:** runs 8b–8f bisected the timing. Starting the AP at boot gave a silent SoC reset; starting it late survived.
- **Fix:** `/etc/init.d/wifi24-late` starts the 2.4 GHz AP at about 130 s.
- **Evidence:** PROVEN-LIVE from run 8f onwards.

**P7 — `fw_setenv` (T15).**
- **Cause:** OpenWrt's libubootenv used the wrong erase-sector size.
- **Fix:** `fw_env.config` = `/dev/mtdN 0x0 0x10000 0x10000`.
- **Evidence:** PROVEN-LIVE in install rehearsal v2 (the boot counter was confirmed and read back as 0).

**P9 — A/B fallback without writing the boot chain.**
- **Constraint:** U-Boot 2016.01 here has no `itest` and no proven `elif`.
- **Method:** QEMU with a stock-like U-Boot (`uboot_*_test.py`, all PASS) before every live use. Scripts use only plain `if/fi`, `setenv`, `saveenv` and `run`.
- **Design v2:**
  - The counter `fb_count` goes 0 → 1 → 2 → 3, one step per boot.
  - OpenWrt confirms a good boot with `fw_setenv fb_count 0`.
  - At 3, U-Boot boots stock with `bootipq`. A broken env CRC also falls back to stock.
  - BOOTCONFIG is never written.
- **Evidence:** PROVEN-LIVE: rehearsal v2 (4 flash boots plus fallback) and the slot switch both ways in C10.

**P10 — WAN PHY RTL8221B-VB-CG.**
- **How found:** `mdio` scans found ID 0x001cc849 at address 0 (broadcast) and address 6.
- **Steps:**
  - Runs 13–14 replayed the stock `init_gsw` PHY sequence by hand (`mdio … mmd 6:30 raw …`).
  - Run 15 let the kernel `realtek` PHY driver manage the chip through DTS: `ethernet-phy@6` with `compatible = "ethernet-phy-id001c.c849"`, and `phy-handle` on port 7.
- **Result:** 1000/full on the ASUS 1G port, and **2500/full on the RT-AX86U 2.5G port** (PHYSR 0x1a1c, run 19d).
- **Cable ruled out:** swapping the cable changed nothing (run 19c).

**P11 — Untagged frames to the CPU (the "link up, no data" bug).** This was the longest investigation. Each hypothesis was tested on the router, one run each:

| Run | Hypothesis | Tool / method | Result |
|---|---|---|---|
| 12e–13 | PHY host interface / rate matching | `mdio` register reads (PHYSR, SERDES_OPTION), `ethtool -S` switch MIB | link up, no frames counted → no |
| 14 | stock PHY init missing | replay of stock `init_gsw` from disassembly | switch → PHY works, PHY → CPU still dead |
| 15 | PHY should be driver-managed | DTS PHY node + realtek driver | driver binds; dmesg shows **"non-realtek ethertype"** = frames arrive without the Realtek CPU tag |
| 16–18 | what are those frames? | tcpdump-mini (on the DSA conduit only raw `-xx` works), decoded on the PC | ASUS ARP/DHCP frames (OUI fc:34:97), untagged |
| 19 / 19b | switch microcontroller firmware missing | 258-write DW8051 table extracted from stock `.rodata`; **test-only** kernel patch 990 (regmap debugfs write) | written OK, no change |
| 19c / 19d | cable / speed | other cable; ASUS 2.5G port | no change (but the 2.5G link is proven) |
| 20 / 20b | driver overwrites a register at WAN setup | early-boot probe (uci-defaults + `setsid`), 801-register dumps before/after via regmap debugfs, automatic per-register bisection | 0 registers changed → no |
| 21 | WAN-only or all ports? | PHY loopback on wan, lan1, lan2 + tcpdump on each DSA port | **LAN also untagged** → switch-wide |
| 22 | CPU and WAN SerDes swapped | DTS swap | nothing reaches the CPU → the original mapping is right |
| — | wrong CPU-tag registers? | disassembly of stock `dal_rtl8367d_cpu_*` and the RTL8367D logical→physical port table | driver registers 0x1219/0x121A match stock exactly |
| 23 | tagging only works at 1G (the EX511 runs 1G SGMII) | 1G SGMII fallback DTS | CPU link dead at 1G on this board |
| research | how did others handle family D? | web research (gusfm PR #2, kuncy7 patch 948) | a "headerless CPU port" mode exists for this family |
| 24 / 24b | headerless CPU port | patch 956 (rebased 948), `kmod-dsa-notag` (`tag_none`, loaded via `/etc/modules-boot.d`), DT `realtek,headerless-cpu-port`, `br-lan` = `eth0`, user ports `proto none` | **ASUS DHCP lease 192.168.1.133 from OpenWrt; LAN loopback frames reach the host; 0 untagged errors** |

**Why headerless is the right design here:**
- On stock, all three sockets are LAN ports in one bridge, and the internet comes from the 5G modem. So per-port separation is not needed.
- The switch now forwards LAN1 ↔ LAN2 ↔ WAN in hardware and hands the host plain Ethernet frames on `eth0`.
- Phylink, the PHY drivers, the link LEDs and the per-port statistics all keep working.
- The remaining root-cause question (why this board's switch does not insert the tag at 2.5G HSGMII) is documented, but it no longer blocks anything.

**Lesson (also in section 4):** a link light or a switch counter is not proof of data. Every port test must show frames accepted by the Linux stack: a DHCP lease, a ping, or loopback frames seen on the receiving netdev.

**P12 — Speed vs stock (T14).**
- **Method:** the same 4-stream HTTPS test on both systems (`notes/tools/stock_speed4.sh` and the run 12 `speed4`).
- **Result:** OpenWrt gave 56–82 Mbit/s with both cores evenly loaded. Stock gave 96–100 at 14:11 but 14–35 at 17:45.
- **Conclusion:** the 5G network varies more than the gap. A same-minute A/B test is planned after install.

### 3.3 Tools added in this period

| Tool | Purpose | Where |
|---|---|---|
| N4-auto plans r9–r24 | self-running test plans in the spare-slot image; results saved to the `testlog` UBI volume | `notes/tools/n4auto/run9.inc.sh` |
| `n4_read_testlog.sh` | read the results back on stock | `notes/tools/n4_read_testlog.sh` |
| early-boot probe | 1-s timeline + register dumps from second 18 of boot | `notes/tools/n4auto/wanprobe.uci` |
| regmap debugfs read | read-only switch registers on OpenWrt (`dd bs=11 skip=reg`) | run 15+ (`sw()`) |
| patch 990 (TEST ONLY) | regmap debugfs write for switch experiments; the test build adds and removes it automatically; never in the final image | `notes/openwrt-port/patches-test/` |
| tcpdump-mini + PC decoder | raw capture on the DSA conduit, decoded on the PC with MACs masked | runs 16–18 |
| PHY loopback test | per-port data test without cables | run 21 `lbtest` |
| stock disassembly | CPU-tag functions, L2P table, DW8051 table | `recon/r9_wan/` |


## Part 3b — Dress rehearsals and the 5G speed / freeze hunt (2026-12-02 → 2026-12-05, DR1–DR9)

A **dress rehearsal (DR)** runs the *final* OpenWrt image from flash (spare slot A, written with guarded `ubiformat`). U-Boot starts it once through `env_install_v2`, and it goes back to stock 3.4.2 by itself: through `fw_setenv fb_fell yes`, or after 3 unconfirmed boots. Stock (slot B) is never written. From DR4 on, the image also carries a **black box** that records evidence on flash.

### 3b.1 In plain words (for the owner)

| What | Status | How we know |
|---|---|---|
| Internet, Wi-Fi, IPv6 for your PC, WAN socket for the ASUS | **works** | DR1–DR3, DR5 |
| Data stopped under load (T20) | **solved**: software "flow offloading" was the cause, now off | DR3 (offloading off → no stall) |
| Slow 5G on OpenWrt (50–80 vs stock ~330 Mbit/s, T21) | **largely solved**: 120–320 Mbit/s now; with patch 958 (GRO) forwarded 135 avg, +flow offloading 188–217 avg / 316 peak | DR6–DR9, automatic tests |
| Data freezes above ~100 Mbit/s with your PC running Speedtest over Wi-Fi | **OPEN**: seen once (DR5); not reproduced in ~25 min of automatic heavy load | DR5 black box; DR6–DR8b |
| Automatic return to stock (power off/on 3 times, or by itself) | **works**, proven live 7 times | DR4–DR8b |
| Remote testing while you are away (Tailscale, automatic tests) | **works** | DR6–DR8b |

### 3b.2 Dress rehearsal log

| DR | Date | Image / change | Result |
|---|---|---|---|
| 1 | 12-02 | first final image | boots from flash; Wi-Fi interfaces were disabled (fixed); PC 66–72 Mbit/s; wwan0 2.3 % receive drops |
| 2 | 12-03 | Wi-Fi fix, backlog/RPS, safer boot confirmation | data stops at ~80 Mbit/s under client load (T20) |
| 3 | 12-05 | flow offloading on vs off | on: stall; **off: no stall** (51/31 Mbit/s) → T20 cause |
| 4 | 12-05 | patch 957 + modem IRQs to cpu1 | Wi-Fi up but no data; the owner's 3× off/on → stock (**fallback proven live**); logs lost (RAM only) → black box built |
| 5 | 12-05 | black box | data OK; **freeze at ~100+ Mbit/s** (PC on Wi-Fi, Speedtest); `ifup wwan` ×11 did not help; evidence read on the PC |
| 6 | 12-05 | automatic load test, router-local | **198–321 Mbit/s, no freeze** (runtime PM on and off) |
| 7 / 7b | 12-05 | + "pretend LAN device" | test-tool bugs (DNS in the namespace, busybox `ip`); router-local 118–142, no freeze |
| 7c | 12-05 | pretend device fixed (IPv4 + NAT) | **forwarded 120 avg / 233 peak, no freeze** |
| 8 | 12-05 | + IPv6, near server, uploads | Cloudflare 403 / tele2 refused → no forwarded load; pretend device got IPv6 (SLAAC) |
| 8b | 12-05 | Vultr Singapore (IPv4) + OVH (IPv6) | **forwarded 106–129 avg / 186 peak, IPv4+IPv6, no freeze** |
| 9 | 12-05 | patch 958 (`mhi_wwan_mbim` → gro_cells = GRO), GRO off/on, then flow offloading on | GRO off 89 avg → **on 135 avg / 212 peak (+52 %)**; GRO + offloading **188 avg / 316 peak**, IPv4+IPv6 217 avg; no freeze, no T20 stall in this setup |

### 3b.3 Technical detail

**T20 — stall under client load.**
- **Symptom:** in DR2, data stopped at ~80 Mbit/s while Wi-Fi stayed up.
- **Method:** DR3 ran the same client test twice in one session, once with `firewall.@defaults[0].flow_offloading=1` and once with it at 0.
- **Cause:** with software flow offloading (nf_flow_table) on the `wwan0` path, the stall came back; with it off, the stall was gone.
- **Fix:** `flow_offloading='0'` in the first-boot defaults.
- **Evidence:** PROVEN-LIVE (DR3).

**T21 — speed.**
- **Symptom in DR3:** 54 Mbit/s with cpu0 softirq at 46 %, cpu1 idle, 0 drops. The limit was the modem receive path, not the CPU.
- **Changes:**
  - **Patch 957:** a separate MHI configuration for the RM5xx, with a 512-buffer IP_HW0 downlink ring (was 128) and 2048-element data event rings; `mhi_wwan_mbim` refills its RX ring when 1/8 of it is free (was 1/2).
  - **`99-suncomm-wwan-rps`:** RPS on both cores, and the MHI/PCIe interrupts moved to cpu1.
  - Backlog 10000, budget 600 (run 27).
- **Result:** router-local 198–321 Mbit/s (DR6) and forwarded up to 233 Mbit/s (DR7c), with both cores at 90–100 % at the top.
- **Evidence:** PROVEN-LIVE (black-box `samples.txt` + `loadtest.txt`).

**Open — DR5 freeze.**
- **Symptom:** the downlink stops completely, with no kernel message.
- **MHI state:** M0, mission mode.
- **Channel:** the downlink channel `IP_HW0_MBIM(101)` and its event ring 3 do not move for 15 minutes, while the uplink channel still moves.
- **Not the session:** `ifup wwan` (a new MBIM session) does not restart it.
- **Ruled out by DR6–DR8b:**
  - runtime PM (the M0↔M3 cycling);
  - forwarding/NAT as such;
  - a mix of IPv4 and IPv6.
- **Left:**
  - the Wi-Fi client path (ath11k + MHI DMA at the same time);
  - Speedtest's pattern (many short connections to a very near server, the upload phase);
  - heavy IPv6-only traffic.
- **Next:**
  - one real-client run with the black box, which now tries R1 `ifup`, then R2 (rebind `mhi_wwan_mbim` = new RX ring), then returns to stock by itself;
  - if R2 recovers, it becomes an automatic watchdog fix;
  - if it does not, plan B is `mhi_net` + `rmnet` (QMAP, the stock design).

**Speed ideas 2–4 (DR9 + PC research).**
- **Patch 958:** `mhi_wwan_mbim` delivered each IP packet with `netif_rx` (no GRO). It now uses `gro_cells` (NAPI + GRO, as rmnet does). Result: +52 % forwarded (PROVEN-LIVE, DR9). It stays in the final image.
- **Flow offloading with GRO:** no stall in DR9 with the pretend device. T20 was seen with real clients and without GRO, so offloading stays **off** until a real-client A/B test (OPEN).
- **Plan B (idea 4):** stock-style QMI (channels 14/15) + QMAP over `mhi_net` + `rmnet`.
  - Supported by mainline `mhi_wwan_ctrl` / `mhi_net`, libqmi 1.38 (rmnet) and ModemManager 1.24.
  - MM's default is *no* multiplexing, so `--test-multiplex-requested` is needed.
  - Patch 959 is prepared outside the default build (INFERRED, not run): `notes/openwrt-port/PLANB_QMI_QMAP.md`.

### 3b.4 Tools and methods added

| Tool / method | Purpose | Where |
|---|---|---|
| **Black box** `suncomm-diag` | per-boot evidence on flash: syslog, 2-s samples (rx Mbit/s, drops, busy/softirq per CPU), snapshots at 1/3/5/10 min and on every problem (dmesg, MHI debugfs channels/events/states, interrupts + affinity, mmcli, routes, nft, ping/DNS tests); freeze/no-data watchdog with R1/R2 recovery; automatic return to stock | `notes/openwrt-port/final-image/files/usr/sbin/suncomm-diag` |
| **Reading the black box from stock** | stock's 4.4 kernel cannot decompress OpenWrt's zstd UBIFS → raw copy of `/dev/ubi1_2` (gzip over SSH/Tailscale), extracted on the PC with `ubireader_extract_files` | `recon/dr5…dr8b/` |
| **Automatic load test** `suncomm-loadtest` | runs once when `/etc/suncomm-loadtest.auto` exists: sustained 60-s phases, freeze detection, recoveries, result line, back to stock | `…/usr/sbin/suncomm-loadtest`, flag in `notes/openwrt-port/test-flags/` |
| **"Pretend LAN device"** | network namespace `cl` + veth `vcl0` in `br-lan` (192.168.100.250, IPv6 by SLAAC): forwarded client traffic without a real client | `client_setup()` in `suncomm-loadtest` (needs `ip-full`, `kmod-veth`) |
| **Remote-safe rehearsal** | owner away: boot confirmation off in test mode (every boot counts), 35-min hard deadline (`fb_fell yes` + `reboot`, then `reboot -f`), no PCI rebind, hardware watchdog | `suncomm-bootok`, `suncomm-diag` |
| Kernel check before arming | after every write, the kernel volume's sha256 must equal the build's kernel (from the sysupgrade tar) before `env_install_v2` is written | rehearsal commands in `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md` |

**Test-tool lessons:**
- inside a network namespace, BusyBox `timeout` runs its own built-in `ip`, which has no netns support, so always call `/sbin/ip`;
- check download servers from the PC first: some refuse scripted clients (HTTP 403) or many parallel connections;
- an average over 60 s hides short peaks, so always read the 2-s samples;
- a wait loop must match a string that only the target system prints ("SNAPSHOT", not "OpenWrt").

## 3. Tool inventory

Safety levels:
- **read-only** — reads only.
- **RAM-only** — writes only to router `/tmp` or PC files.
- **writes flash (approval)** — used only with the owner's yes for that exact command.

`D/` = `notes/tools/docker/`.

| Tool | Purpose | Runs where | Safety | Path / version |
|---|---|---|---|---|
| `suncomm_run.py` | One router command per call; blocklist; `--out`, `--stream`, `--allow-write` | PC → router SSH | read-only by default; writes only with `--allow-write` | project root; paramiko 3.5.1 |
| `suncomm_config.py` | Settings, `SUNCOMM_VIA=ts/auto` | PC | — | project root |
| `suncomm_openwrt_recon.py` | Recon + mtd0–17 backup with md5 | PC → router | read-only (mounts debugfs in RAM) | project root |
| `router_put.py` | Upload to `/tmp` only, sha256 verify, `--untar` | PC → router | RAM-only | `notes/tools/` |
| `router_toolbox_install.sh` | BusyBox 1.36.1 + Alpine toolboxes 1 and 2 | PC → router | RAM-only | `notes/tools/`; `D/build_toolbox2.sh` |
| `fit_list.py`, `fdtraw.py` | FIT / FDT parsing, hash check, section extract | PC | read-only | `notes/tools/` |
| `ubi_dump.py`, `sqfs_extract.py` | UBI volume and squashfs extraction | PC | read-only | ubi_reader 0.8.16, PySquashfsImage 0.9.0 |
| Binwalk, Unblob (+sasquatch), unsquashfs | Signature/entropy scan, extraction cross-check | Docker | read-only | 2.3.3 / 26.11.26 / 4.5.1; `D/scan_*.sh` |
| `make_rootfs_tars.sh`, `compare_extractions.sh` | Case-preserving rootfs archives | Docker | read-only | `D/` |
| dtc, `dtc_all.sh`, `build_dts.sh`, `survey_boards.sh` | Decompile/compile DTS, board survey | Docker | read-only | dtc 1.6.1 |
| `dtschema_check.sh` | dt-schema validation (S1) | Docker | read-only | dt-schema 2026.9 |
| `uboot_xref.py` | U-Boot strings → command-table handlers | PC | read-only | `notes/tools/` |
| `uboot_disasm.py` | Thumb-2 disassembly of U-Boot handlers | PC | read-only | Capstone 5.0.7 |
| `ko_disasm.py` | Kernel-module disassembly with relocations | PC | read-only | pyelftools 0.33 + Capstone |
| `ledeat_disasm.py` | Stock LED-logic decode | PC | read-only | Capstone |
| `gpioreg_read.py` | TLMM register dump via `/dev/mem` (read-only mmap) | router (toolbox Python 3.12) | read-only | `notes/tools/` |
| `gpio_watch.py` | Live button/LED change watcher | router | read-only | `notes/tools/` |
| `otp_info.py` | NOR/NAND OTP info ioctls (never OTPLOCK) | router | read-only | result: ENOTSUP |
| `test_familyd_patches.sh` | Apply test of family-D patches on main | Docker | read-only | GNU patch 2.7.6 |
| `make_board2.sh` | ath11k board-2 files from stock BDFs | Docker | PC files | qca-swiss-army-knife 52c3292 |
| `openwrt_build*.sh` | OpenWrt main builds (main, fallback, ramtest, final) | Docker (`--memory 3g`) | PC files | `D/`; OpenWrt r38618, Linux 6.18.64 |
| `make_ramtest.py` | All-read-only + heartbeat DTS, private test Wi-Fi | PC | PC files | `notes/tools/` |
| `make_firstboot.py` | Private first-boot files from the template | PC | PC files (private) | `notes/tools/` |
| `qemu_openwrt_test.py`, `queue_after_final_build.sh` | QEMU system test 19/19 | Docker | read-only | `D/`; QEMU aarch64, pexpect |
| `rootfs_smoke_test.sh` | Real rootfs under qemu-user (S2) | Docker | read-only | `D/` |
| `kernel_boot_test.sh` | Kernel boot + guest-RAM printk (S3) | Docker | read-only | `D/` |
| `uboot_build_like_stock.sh`, `uboot_bootm_test.py` | Stock-like U-Boot `bootm` test (S4) | Docker | read-only | U-Boot v2023.01 |
| `make_uboot_env.py` | APPSBLENV blocks (CRC32) | PC | PC files | `notes/tools/` |
| `uboot_env_rehearsal*.py/.sh`, `uboot_env_timeout.py`, `uboot_once_rehearsal.py` | QEMU rehearsals of the environment blocks | Docker | read-only | `D/` |
| stock `mtd write` / U-Boot `saveenv` | APPSBLENV writes (P5, P6, N2) | router | **writes flash (approval)** | guarded by name, size, md5, read-back |
| `make_ramtest_ubi.sh` + `ubiformat`/`ubiattach` | Spare-slot test image (N1/N3) | Docker / router | **writes flash (approval)** on mtd16 only | mtd-utils |
| `p7_ramtest_checks.sh` | Read-only checks on RAM-booted OpenWrt | test router | read-only | `notes/tools/` |
| `tftp_ro_server.py` | TFTP replying from port 69 | PC/Docker | read-only (no uploads) | `notes/tools/` |
| `tftp_watch.py` | Logs TFTP requests, serves nothing | PC | read-only | dropped (no button recovery) |
| `uart_assistant.py` | UART auto-catch + read-only U-Boot commands | PC + adapter | read-only (blocklist) | pyserial 3.5 |
| Depthcharge | Read-only U-Boot memory readers | Docker + socat | read-only (no `-A`/`-R`) | 0.6.0 |
| `tailscale_init_stock.sh`, `memwatch.sh` | Stock Tailscale autostart; RAM logger | router | init script + state on overlay (approved); logger RAM-only | Tailscale 1.104.7 |
| `qcsuper_capture.sh`, `D/diag_bridge.sh`, `D/decode_nr_rrc*.sh` | DIAG/RRC capture and decode | router BusyBox nc + Docker QCSuper | read-only (temporary log masks) | QCSuper 65e1477, tshark 4.0.17 |
| `signal_logger.py` | Signal/temperature CSV | PC → router | read-only | `notes/tools/` |
| `cpu_forward_test.sh` | Router CPU during PC downloads | PC + router | read-only | `notes/tools/` |
| Nmap (`D/scan_nmap*.sh`) | Port scans under the SYN limit | Docker | read-only | 7.93 |
| ssh-audit, Syft, Grype, Trivy, NVD API | Security inventory | Docker / PC | read-only | Syft 1.57.2, Grype 0.122.1, Trivy 0.76.2 |
| cve-bin-tool | Binary CVE scan | Docker | read-only | 3.4, **blocked by RAM** |
| `make_readme.py` | README / status badges from the checklist | PC | PC files | `notes/tools/` |

Note: `notes/tools_matrix.md` §5 still lists Capstone as "NOT USING". That row predates the 2026-11-29 disassembly work. The rows added at the bottom of the matrix are the current status.

---

## 4. Lessons learned and pitfalls

- **A link light or a switch counter is not proof of data (2026-12-02).** LAN1/LAN2/WAN showed link up and counters moving for days, yet the switch handed every frame to the CPU without its tag and Linux dropped them. Each port test must show frames accepted by the Linux stack (DHCP lease, ping, loopback frames on the receiving netdev). See Part 3, P11.

**Windows and Git Bash**
- Git Bash rewrites `/tmp/...` into a Windows path. `router_put.py` refused such a path once. Use `MSYS_NO_PATHCONV=1`.
- PowerShell expanded `$(find …)` inside a container command using Windows `find`. Put container commands in script files instead.
- A Python edit on Windows saved scripts with CRLF, which broke them in containers. Write with `newline="\n"`.
- NTFS is case-insensitive and silently lost 8 case-twin files (`xt_DSCP`/`xt_dscp`, …). Extract Linux filesystems inside Linux, or keep tar archives.
- `python -I` hides the user site-packages, so paramiko disappears. Run our own scripts without `-I`. Untrusted parsers still use `-I`.
- Windows switched the PC's WiFi to another network during a router reboot, so the LAN looked dead. Use a cable, or Tailscale.
- Tailscale on the PC with `--accept-routes` hijacked the home LAN route. Keep `--accept-routes=false`.
- A keep-awake flag `0x80000001` overflowed a PowerShell Int32, so the PC slept overnight. Use `[uint32]`.
- The PC has **no Ethernet port**. That blocked the network RAM boot (P7) and led to the NAND one-shot method.

**Docker**
- `su` inside the build image failed ("Authentication failure", default user `builder`). Use `docker run --user root`.
- Long-lived containers lost their bind mounts. Recreate them instead of `docker start`.
- `chown -R /out` and `cp` failed with "Cannot allocate memory" because the VM page cache filled up. Drop caches in the Docker VM before long builds.
- Cap heavy jobs with `--memory`, so only that container dies, not the engine (one crash took two jobs down). Run one heavy job at a time. Run detached and watch with `docker wait`.
- Do not edit a running build script: bash reads it as it goes, and the copy step failed with a syntax error. Edit a copy and swap it in between runs.
- Docker Desktop forwards UDP replies only from the published port. Standard TFTP servers fail behind it; ours replies from port 69.
- After a Docker self-update, the engine answered version checks but failed jobs. Test the engine with a real container.

**QEMU and emulation**
- The QEMU monitor needs the filename quoted (`pmemsave … "/tmp/mem.bin"`).
- Use `-nic none` or `romfile=` when `efi-virtio.rom` is missing.
- apt waits on debconf; use `DEBIAN_FRONTEND=noninteractive`.
- OpenWrt BusyBox has no `base64`. Transfer files through `head -n` plus an md5 check.
- Modern U-Boot rejects `@` in FIT node names in signature mode (CVE-2021-27097 fix). Build a test U-Boot without `FIT_SIGNATURE`, like stock.
- Depthcharge cannot take pyserial URLs. Bridge with a `socat` PTY in Linux.

**Router (stock)**
- Stock `mtd` cannot parse the name `0:APPSBLENV` (it reads the colon). Write `/dev/mtd10` after guard checks on name, size and md5.
- `odhcpd -h` starts a **second odhcpd** (this happened twice). Never run daemons with guessed flags; read versions from the package list.
- Stock `sysupgrade -T` can call `reboot`. Never run it on stock.
- Disabling `wan26` broke router IPv6 (it is the interface carrying the routes). It was undone.
- The SYN-flood limit (25/s, burst 50) is shared by Nmap and SSH. Scan at 15–18/s and avoid SSH-heavy work during scans.
- `nohup … &` dies when SSH closes. Use `start-stop-daemon -S -b`.
- `mtr` needs `MTR_PACKET=/tmp/tools/mtr-packet` and must start from `/tmp/tools`.
- debugfs `gpioN : out 0` shows the *function*, not the level. Read the TLMM registers.
- Stock pinmux names swap GPIO 23 and 29. Trust the `gpio_keys` nodes.
- Stock names the LIGHT button "rfkill". OpenWrt would turn WiFi off, so use `BTN_0`.
- `vm.panic_on_oom=1` means running out of memory reboots the router. Keep RAM headroom: delete the Tailscale CLI, use `GOMEMLIMIT`.
- Reading MHI debugfs control files (`reset`, `m0`, `m3`) returned I/O errors. Harmless, but never write them.
- `ubidetach` printed an error although the detach succeeded. Check dmesg.
- The `suncomm_run.py` blocklist also catches harmless reads. Use wildcards (`sys?pgrade`) and check that saved captures do not contain "BLOCKED".

**Analysis**
- md5 at both ends of a dump does not detect a bad NAND *read*. Compare against an independent reference and read twice.
- "DIAG locked" was wrong; the port was simply not in raw mode. "Carrier hides hops" was wrong; BusyBox traceroute was the limit (mtr showed 11 hops). "WAN = RGMII" was wrong; disassembly showed HSGMII on SerDes 1. Record corrections openly in the findings.
- Two analysis steps were stopped by Claude's safety reviewer (ledetools text, the first U-Boot disassembly). The first was not retried. The second was done later as a separate, documented read-only tool.

---

## 5. Hardware questions: answered and still open (2026-12-02)

| Item | Answer | Evidence |
|---|---|---|
| AArch64 hand-off by the stock U-Boot | ✅ OpenWrt 6.18 arm64 boots from the spare slot (30+ boots) | N4-auto runs 2–24b |
| rtl8365mb family-D link at 2.5G | ✅ CPU port 2500base-x works; 1G SGMII does not on this board | runs 5–24b, run 23 |
| WAN SerDes 1 link; RTL8221B address | ✅ address 6; 2500/full with a 2.5G partner | runs 15, 19d |
| Host traffic through the switch | ✅ headerless CPU port (patch 956) | run 24b |
| Switch reset GPIO 33 vs 39 | ✅ GPIO 39 | run 6 (E3b) |
| MBIM data, ModemManager | ✅ one modem, data, 5G-only lock | runs 6–12 |
| QCN6122 Wi-Fi, DFS ch 128 | ✅ AP up, CAC passed | run 6 |
| IPv6 method 1, TTL/HL | ✅ on the router and a virtual LAN client | runs 9–9c |
| Slot fallback, A/B switch | ✅ env fallback + C10 both ways, no UART | rehearsal v2, C10 |
| Restore spare slot (N5) | ✅ procedure proven repeatedly | N5 runs |
| **Wi-Fi with a real client device** | ⏳ open: APs proven, client data not yet | test planned (PC joins the test Wi-Fi) |
| **Real device on LAN1/LAN2** | ⏳ post-flash check (loopback already passes) | post-flash test list |
| IPv6 on a real phone | ⏳ open (virtual client passed) | with the Wi-Fi client test |
| Same-minute speed A/B | ⏳ after install | T14 |

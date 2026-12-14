# Suncomm O2 Pro (M01M43) → OpenWrt porting project

Owner: see `CLAUDE.local.md` (private, not in git). Reply in English only (no Malay words). The owner is not from an IT background: explain each step simply, one step at a time.

**Moved to a new PC?** Read `notes/NEW_PC_HANDOFF.md` first (setup, checks, where the project stands, next steps).

## Goal
Collect every hardware/software detail of the Suncomm O2 Pro 5G CPE, back up the full flash, then work toward a safe OpenWrt port (mainline `qualcommax/ipq50xx`).

## Project folder: F:\p-suncomm (Windows)
| File | Purpose |
|---|---|
| `suncomm_run.py` | **Main tool.** Runs one command on the router: `python suncomm_run.py "cat /proc/mtd"`. Options: `--out file.bin` (binary), `--timeout N`, `--stream` (save output as it arrives; use for long jobs). Dangerous commands are blocked unless `--allow-write` (only after the owner approves that exact command). |
| `suncomm_openwrt_recon.py` | Full recon + backup. Non-interactive: `python suncomm_openwrt_recon.py --mode 3` (1 = recon, 2 = backup, 3 = both). Output in `recon/`. |
| `suncomm_config.py` / `suncomm_settings.json` | Router IP, user, password. the owner creates the json with `setup_settings.bat`. Never read the password aloud or print it. |
| `suncomm_o2_full_reference.txt` | Everything already known about the device. Read it first. |
| `notes/` | Write your findings here (create it): `findings.md`, `blockers.md`, `dts/` drafts. |

## How to reach the router
- This PC is connected to the router WiFi. Router: `192.168.100.1`, SSH port 22, user `root`. ZeroTier was removed on 2026-11-28 (identity backed up in `recon/suncomm_recon_20261128_221106/live_config/zerotier_backup/`), so `--via zt` no longer works; reach the router only over its WiFi/LAN.
- If `suncomm_settings.json` is missing or has no password, ask the owner to double-click `setup_settings.bat` (it prompts for the password; you cannot type into it).
- **Remote access (2026-11-30):** the router runs Tailscale as `suncomm-o2` = **<tailscale-ip>** (real address in `CLAUDE.local.md` / `suncomm_settings.json`) (v1.104.7, userspace, advertises 192.168.100.0/24). It **autostarts at every boot** (`/etc/init.d/tailscale` + `/overlay/tailscaled.state`; binary downloaded to RAM and sha256-checked; GOMEMLIMIT=40MiB) — notes/findings.md "Tailscale 1.104.7 autostart". When the PC is not on the router LAN, run tools with `SUNCOMM_VIA=ts` (or `SUNCOMM_VIA=auto`). PC Tailscale keeps `--accept-routes=false` (otherwise Windows routes the home LAN through the tunnel).
- Use `python suncomm_run.py "<cmd>"` for every router command. Do not use plain `ssh` (it will ask for a password interactively).
- SSH server is dropbear 2019.78. Windows OpenSSH key login does NOT work. Use Python + paramiko **3.x** with password (paramiko 4+ dropped the `ssh-rsa` host key, the only one dropbear offers; install with `pip install --user "paramiko<4"`) (see `suncomm_openwrt_recon.py`). If using plain ssh: `ssh -o HostKeyAlgorithms=+ssh-rsa root@192.168.100.1`.
- Modem DIAG works on `ttyUSB0` with `/tmp/tools/busybox stty -F /dev/ttyUSB0 raw …` + `busybox nc -l -p 2500 -e …` → PC QCSuper `--tcp` (see findings). Don't run SSH-heavy jobs during a full Nmap scan (router allows 25 new TCP/s).
- Router has BusyBox tools only; no HTTPS wget; opkg is dead. Newer tools can be loaded into RAM (gone after restart): `sh notes/tools/router_toolbox_install.sh` → `/tmp/tools/busybox` (1.36.1: stty, nc -l, sha512sum, timeout) and Alpine tools via `/tmp/tools/arun /tmp/alpine/usr/bin/tcpdump …` (tcpdump, socat, ethtool, iperf3, mtr [`MTR_PACKET=/tmp/tools/mtr-packet`], mtd-utils, i2c-tools) and toolbox 2 via `/tmp/tools/arun2 /tmp/alpine2/…` (lspci, iw, `sbin/ss`, mpstat, ps, curl 8.14 + OpenSSL 3 with `--cacert /tmp/alpine2/etc/ssl/certs/ca-certificates.crt`, python3, htop, lsof). Uses ~60 MB of router RAM. Upload files only with `notes/tools/router_put.py` (destination must be /tmp/; use `MSYS_NO_PATHCONV=1` in Git Bash).

## SAFETY RULES (must follow)
1. Phases 1–5 are READ-ONLY. Never run on the router: `mtd write`, `mtd erase`, `flash_erase`, `nandwrite`, `ubiformat`, `ubiupdatevol`, `ubirmvol`, `dd of=/dev/mtd*`, `sysupgrade`, `fw_setenv`, `firstboot`, `jffs2reset`, `uci commit` on system/network, `reboot` — unless the owner explicitly approves that exact command in this session.
2. Before any command that changes the router, explain what it does and the risk, then wait for a yes.
3. Never delete or overwrite anything in `Downloads/suncomm_recon_*` or `mtd_backup/`.
4. Partitions `0:ART` (mtd13, WiFi calibration) and `ledeinfo` (mtd14, identity/MAC/key) cannot be recreated. Treat them as critical.
5. The NOR boot chain (mtd0–14) has NO spare copy: APPSBL_1, QSEE_1, DEVCFG_1, CDT_1 are empty. Never write any NOR partition. **Only exception (the owner-approved per exact command, 2026-11-30): mtd10 `0:APPSBLENV` (U-Boot settings, not boot code) — guarded write by device + size + md5, read-back, then zeros restored (md5 fcd6bcb5…) and full mtd0–15 md5 compare with the backup.** Flash writes otherwise go only to the inactive NAND slot (physical 0x80000 = stock mtd16 "rootfs_1").
6. Do not expose the ZeroTier secret, WiFi password, IMEI or ICCID outside this folder.

## Known device facts (from March 2026 captures)
- SoC Qualcomm IPQ5018 (2x A53 @1008 MHz), board string `IPQ5018/AP-MP03.5-C1` (same as GL.iNet B3000, which mainline OpenWrt supports)
- RAM 512 MB. Flash: 4 MB SPI NOR (GD25LQ32, mtd0–14 boot parts) + 128 MB SPI NAND (GD5F1GQ5REYIG, mtd15–17, UBI). Secure boot fuse NOT enabled. U-Boot 2016.01, bootdelay=1. A/B slots `rootfs` (mtd17) and `rootfs_1` (mtd16)
- Stock: OpenWrt Chaos Calmer 15.05.1, Suncomm build 3.4.2 (21 Nov 2024), kernel 4.4.60 32-bit ARMv7, target ipq/ipq50xx
- WiFi QCA5018 (2.4 GHz) + QCN6122 (5 GHz); switch RTL8367S
- Modem Quectel RM520N-GL (fw RM520NGLAAR01A06M4G) over PCIe/MHI, AT port /dev/ttyUSB2, data `rmnet_mhi0.1`; Suncomm daemons ledeat/lmonitor
- UART console ttyMSM0 115200 8N1
- mtd map: 0 SBL1, 1 MIBIB, 2-3 BOOTCONFIG(1), 4-5 QSEE(_1), 6-7 DEVCFG(_1), 8-9 CDT(_1), 10 APPSBLENV, 11-12 APPSBL(_1), 13 ART, 14 ledeinfo, 15 TRAINING, 16 rootfs_1, 17 rootfs, 18-22 UBI volumes (kernel, wifi_fw, bt_fw, ubi_rootfs, rootfs_data)
- **Router state 2026-12-14 13:06: LIVE ON OPENWRT, clean PUBLIC image "Suncomm O2 NSS 2026-12-14 (public)"** (rc1 candidate 2026-12-14**b**, sysupgrade 0b4bd1ae, incl. System → App store page; app store r0-5b38de0-2c56e735 on, OpenWrt daily store off, 333 system parts version-locked; notes/openwrt-port/APP_STORE.md). Installed with `sysupgrade` keep-settings (boot confirmed, flash outside slot A unchanged). Slot A (mtd16 @0x80000) = OpenWrt, APPSBLENV = env_install_v2, stock 3.4.2 in slot B. Router commands go to OpenWrt (`SUNCOMM_PASS=admin` until the owner changes the root password). Updates: `sysupgrade` (settings kept). Back to stock: `suncomm-switch stock`.
- Router state 2026-12-01 10:30: N4-auto test runs 1–8f done; **N5 done** — spare slot mtd16 (physical 0x80000) = stock 1.5.2 again (5/5 volumes = backup); APPSBLENV = zeros (= backup); mtd0–15 = backup; Tailscale autostart in /overlay. A new test run rewrites the spare slot (then N5 again). **C10 slot-switch rehearsal PASS 2026-12-01 11:13–11:35** (3.4.2 → 1.5.2 → 3.4.2, BOOTCONFIG both ways; notes/openwrt-port/C10_REHEARSAL_PLAN.md). See notes/software_ramboot_plan.md.
- Full details: `suncomm_o2_full_reference.txt`; documentation map: `docs/README.md` (overview, audit, methods, safety, timeline, glossary).

## Plan
1. Software recon: run `suncomm_openwrt_recon.py` option 1 → device tree (`/sys/firmware/fdt`), flash/ECC, U-Boot env and version, secure-boot hints, GPIO/LED/buttons, switch/MDIO, PCIe IDs, modem mode, WiFi board data, kernel config, logs.
2. Full flash backup: option 2 → mtd0–17 with md5 check. Ask the owner to copy it to 2 places.
3. Physical inspection (the owner): PCB photos, chip part numbers, UART pads; buy a USB-TTL adapter switchable 1.8 V / 3.3 V (never 5 V); measure J45 TX idle first (notes/tools/hardware_to_buy.md). This laptop has no Ethernet port: a USB-Ethernet adapter is needed for any TFTP/cable work.
4. Bootloader via UART: interrupt U-Boot; `version`, `printenv`, `smeminfo`; test tftpboot/bootm; check unsigned images and 64-bit boot.
5. Build: WSL Ubuntu OpenWrt build tree; Suncomm DTS based on GL-B3000 and XUNISON D50 5G ports; RM520N-GL PCI ID patch (17cb:5201 GLAP variant, see GL-X3000 forum build); ModemManager / luci-proto-quectel; WiFi caldata from ART.
6. Test from RAM only: initramfs via TFTP (UART/cable), or the approved NAND one-shot method (image in the spare slot, loaded once; notes/software_ramboot_plan.md N1–N5). No writes to the active slot or the boot chain.
7. Flash to one slot only, keep stock in the other (switch via BOOTCONFIG).
8. Recovery: U-Boot + TFTP with stock `M01M43-3.4.2-241121-162157-sysupgrade.bin` or mtd backup; last resort NAND programmer.

## Working style
- Keep a running log in `notes/findings.md` (what was run, what was learned) so the owner can share it.
- Prefer many small `suncomm_run.py` calls over one huge one; save big outputs to files under `recon/`.
- Large binaries (mtd dumps, dtb) stay in `recon/`; never commit them.
- After each phase, give the owner a short plain-English summary and the next step.

## First task
Check the connection: `python suncomm_run.py "cat /proc/device-tree/model; echo; uptime"`.
Then run Phase 1 and Phase 2 (`python suncomm_openwrt_recon.py --mode 3`, can take 10–20 min for the backup), then analyse `recon.txt` and `device_tree.dtb` (decompile with `dtc -I dtb -O dts` in WSL if available). Report: what is confirmed, what is still unknown, any blockers (secure boot, locked U-Boot), and a first draft of the device tree.

## Useful references
- XUNISON D50 5G port: https://forum.openwrt.org/t/adding-support-for-xunison-exigo-d50-5g-zearts-d50-5g-ipq5018/247016
- GL.iNet B3000: https://forum.openwrt.org/t/ipq5018-glinet-b3000-info/210771
- GL-X3000 RM520N-GL MHI build: https://forum.openwrt.org/t/custom-build-gl-inet-gl-x3000-openwrt-25-12-with-rm520n-gl-5g-on-pcie-mhi/249586
- Cudy P4 port: https://forum.openwrt.org/t/adding-support-for-cudy-p4/244548

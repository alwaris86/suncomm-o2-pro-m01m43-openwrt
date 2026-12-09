# Software-only RAM test of OpenWrt (no UART) — "network RAM boot" plan

The owner 2026-11-30: "I insist to use software methods too… proper and secure steps… you may read and write but
remove again after that, test part by part, not the whole thing".

## Idea (what pros do when there is no console)
Stock U-Boot (2016.01, QSDK) already contains everything needed: RTL8367SC switch init (HSGMII 2.5G), TFTP,
`bootm` of FIT images, hush shell, and it reads its settings from the separate settings area `0:APPSBLENV`.
That area is **empty (all 0x00) → "bad CRC" → U-Boot uses its built-in defaults** (`bootcmd=bootipq`).

We put a **temporary** settings block there whose start command is:

    if tftpboot 0x44000000 suncomm-test.itb; then bootm 0x44000000#config@mp03.5-c1; fi; bootipq

- PC TFTP server **on**  → U-Boot downloads our test image into RAM and starts it (= the RAM test).
- PC TFTP server **off** → the download gives up after 10 × 5 s (U-Boot 2016 source, `netretry=no`), the
  `if` is false, and `bootipq` starts stock exactly as today. **Automatic way back to stock.**
- Afterwards we write the original 64 KB (all zeros, md5 fcd6bcb5…) back → the router is exactly as before.

Nothing is written to the boot code (SBL/QSEE/APPSBL), to BOOTCONFIG or to the NAND slots.

## Facts this rests on (all checked 2026-11-30, read-only)
| Fact | Evidence |
|---|---|
| Settings area = mtd10 `0:APPSBLENV`, NOR, 64 KB, erase 4 KB, writable (flags 0xc00) | `/proc/mtd`, `/sys/class/mtd/mtd10/*` |
| Now all 0x00; live md5 = backup md5 `fcd6bcb56c1689fcef28b57c22475bad` | `md5sum /dev/mtd10ro`, `mtd_backup/mtd10_0_APPSBLENV.bin` |
| Vendor's own env config: `/dev/mtd10 0x0 0x10000 0x1000 0x10` | `/etc/fw_env.config` (+ `fw_printenv` present) |
| Defaults: bootargs=console…skip_radio_bmap=2, bootcmd=bootipq, bootdelay=1, ipaddr 192.168.2.1, serverip 192.168.2.88 | strings of APPSBL backup |
| `bootargs` from the env really reaches Linux | `/proc/cmdline` starts with exactly that text → a harmless marker test is possible |
| Bad CRC → defaults ("*** Warning - %s, using default environment", "!bad CRC") | APPSBL strings + U-Boot 2016.01 `env_common.c` |
| No endless retry: netretry unset/"no" → give up; TFTP timeout 5000 ms × 10 | U-Boot 2016.01 `net/net.c net_start_again()`, `net/tftp.c` |
| Switch + network in U-Boot: "rtl 8367sc init", "Set RTL8367SC force HSGMII 2.5Gbps", "RTL8367 port%d not link" | APPSBL strings |
| Hush shell (if/then/fi, &&) | APPSBL strings HUSH, then, elif, fi, syntax error |
| Our .itb starts with exactly this bootm sequence | S4 (11/11) |

## Why the failure modes are safe
| What could go wrong | Result | Way back |
|---|---|---|
| Settings block has a wrong size/CRC | U-Boot says bad CRC → defaults → **stock boots as today** | write zeros back |
| Power cut while writing the 64 KB | half-written block → bad CRC → defaults → stock | write again |
| TFTP server off / cable missing | 50 s wait, then stock | — |
| OpenWrt test image hangs or crashes | power off/on with TFTP server **off** → stock | — |
| OpenWrt test image writes to flash | test build marks **every** partition read-only (extra DTS variant) | — |
| Writing the wrong partition (the one real danger) | could damage boot code | guards: write only by name `0:APPSBLENV`, size must be 65536, dry-run, read-back md5; never `mtd0–9/11–17` |

What this method can NOT give: the boot text on screen. If the OpenWrt kernel dies before the network
comes up, we only see "no LED heartbeat, no network" → then stock again, and that part needs UART later.
Mitigation: test image blinks an LED (kernel alive), opens SSH on LAN and an own Wi-Fi
(netconsole is NOT in the current RAM-test image — add kmod-netconsole if wanted).

## Steps (each router write = the owner's yes for that exact command; one part at a time)
| Step | What | Where | Writes? | Status |
|---|---|---|---|---|
| P1 | Facts above | router read-only + PC | no | ✅ 2026-11-30 |
| P2 | Build the settings blocks on the PC (marker block, RAM-boot block, original zeros) and check them with U-Boot's own tools (mkenvimage / fw_printenv against the file) | PC | no | ✅ |
| P3 | Rehearse the exact start command in QEMU U-Boot: (a) TFTP off → falls through to `bootipq`; (b) TFTP on → `Starting kernel` | PC | no | ✅ 9/9 + no-server case |
| P4 | Build the safe test image: all partitions read-only, LED heartbeat, SSH, own test Wi-Fi (netconsole: not in the RAM-test image) | PC | no | ✅ |
| P5 | **Write #1 = marker block**: defaults + `suncomm_envtest=1` in bootargs, nothing else changed. Read back md5. Reboot. Expect `/proc/cmdline` to contain the marker → proves location/size/CRC. Then write zeros back (or go on) | router | **mtd10 only** | ✅ 2026-11-30 |
| P6 | **Write #2 = RAM-boot block**, reboot with TFTP **off** → expect stock after ~50 s (proves the way back) | router | mtd10 only | ✅ 2026-11-30 (remote) |
| P7 | PC on LAN cable, TFTP **on** → reboot → OpenWrt RAM test, part by part (switch/LAN, WAN, modem MBIM, Wi-Fi, LEDs/buttons); logs to PC. Power cycle with TFTP off → stock | router RAM | no flash | ⛔ blocked: PC has no Ethernet port → replaced by N4 (or USB-Ethernet adapter) |
| P8 | **Write the original zeros back**, read back md5 = `fcd6bcb5…` → router exactly as before | router | mtd10 only | ✅ done after P5, P6, N2 (md5 fcd6bcb5…); final P8 after N4 |

Rule exception: CLAUDE.md rule 5 says "never write any NOR partition". mtd10 is NOR (settings, not boot
code). Each write needs the owner's explicit yes for that exact command, in that session.

## Results
- **P2 ✅ (2026-11-30)** `notes/tools/make_uboot_env.py` → `recon/uboot_env/`: env_marker.bin md5 9379211b…, env_ramboot.bin md5 ea955da1… (superseded by bad22a38… before P6, see "Change before P6" below), env_original.bin md5 fcd6bcb5… (= backup). Independent check with libubootenv `fw_printenv -c` reads both new blocks (exit 0) and refuses the all-zero original (as U-Boot does today → defaults).
- **Safety finding during P2:** stock Linux reads `serverip` with fw_printenv (`/etc/init.d/qca-acfg` → `acfg_tool -t <ip>`; `/etc/hotplug.d/dump/00-q6dump`, `10-breakpad-dump` crash-dump upload; `/lib/upgrade/platform.sh` reads machid). Today: "Bad CRC … serverip not defined". → **ipaddr/serverip are NOT stored**; the RAM-boot block sets them only inside U-Boot (`rb_net`, run from bootcmd). So stock Linux sees exactly what it sees today (serverip undefined).
- **P3 ✅ 9/9** (`notes/tools/docker/uboot_env_rehearsal.py`, U-Boot v2023.01 built like stock: no FIT signature, BOOTM_LEN 64 MB): marker block accepted, bootargs ends `suncomm_envtest=1`, bootcmd still bootipq; ram-boot block accepted with netretry=no; server refuses → `Not retrying…` → bootipq; server serves → our .itb → `Using 'config@mp03.5-c1'` → `Starting kernel`; one flipped byte → refused.
- **P3b ✅** (`uboot_env_timeout.py`): **nobody answers at all** (PC off) → `ARP Retry count exceeded` → falls through to bootipq after **20 s** (with a PC that answers ARP but runs no TFTP: up to 10 × 5 s).
- **P4 ▶** `notes/tools/make_ramtest.py` → `notes/dts/ipq5018-suncomm-o2.ramtest.dts`: exactly 3 changes vs the normal DTS (label, `linux,default-trigger = "heartbeat"` on the 4G blue light, `rootfs` read-only) → **all 18 partitions read-only**. Private test files `recon/ramtest/` (test Wi-Fi "Suncomm-TEST", WPA2, random 16-char key, git-ignored). Build: `notes/tools/docker/openwrt_build_ramtest.sh` → `recon/openwrt_build_main/images_ramtest/`.

## What the owner will see during the RAM test (P7)
| Light | Meaning |
|---|---|
| 4G light blinking like a heartbeat | our OpenWrt kernel is running |
| Logo light blinking → steady | OpenWrt starting → ready (normal OpenWrt boot signals) |
| No heartbeat after ~2 min | kernel did not start → power off/on with TFTP server OFF → stock (20–50 s extra) |
- **P5 ✅ (2026-11-30 13:33–13:42, the owner: "yes")** marker test on the real router:
  - pre-checks: mtd10 = "0:APPSBLENV", 0x10000/0x1000; /tmp/env_marker.bin md5 9379211b…; area before = fcd6bcb5… (zeros).
  - `mtd write /tmp/env_marker.bin 0:APPSBLENV` → **refused, nothing written** ("Could not open mtd device: 0": stock mtd cannot parse the colon in the name). Re-done as a guarded write to the same device: `[name = 0:APPSBLENV] && [size = 65536] && [md5 file ok] && mtd write /tmp/env_marker.bin /dev/mtd10` → rc 0, read-back md5 9379211b…, stock `fw_printenv` now reads it without "Bad CRC".
  - reboot 13:34:30 → stock booted normally; **`/proc/cmdline` = `console=… skip_radio_bmap=2 suncomm_envtest=1 ubi.mtd=rootfs …`** → **U-Boot reads APPSBLENV, size and CRC correct, bootargs from it reach Linux.** Tailscale autostart came back by itself (13:38:43, <tailscale-ip>).
  - The PC's Wi-Fi switched to another network during the reboot (Windows auto-connect) → LAN SSH looked dead; Tailscale (`SUNCOMM_VIA=ts`) worked. Lesson: during P6/P7 the PC must be on the LAN **cable**, and the owner may need to rejoin the Suncomm Wi-Fi.
  - restore: guarded `mtd write /tmp/env_original.bin /dev/mtd10` → md5 **fcd6bcb5… = backup**; `fw_printenv` back to "Bad CRC … serverip not defined" → **router exactly as before**.
- **P4 ✅ (2026-11-30 13:53)** build OK (first start failed: image's default user is `builder` → `su: Authentication failure`; fixed with `docker run --user root` as for earlier builds). `recon/openwrt_build_main/images_ramtest/openwrt-qualcommax-ipq50xx-suncomm_o2-initramfs-uImage.itb` 29,398,704 B, sha256 769b2f25…, OpenWrt r38618 (final-image test config). Verified inside the file: DTB 18 partitions / **18 read-only** / 1 heartbeat; zstd initramfs (2447 files) contains `/etc/uci-defaults/99-ramtest` (Suncomm-TEST), `10-suncomm-ttl.nft`, `rc.button/BTN_0`, ModemManager, tailscaled. Build tree restored afterwards (normal DTS, test file removed).
- The owner left home 2026-11-30 ~14:00 → work only via Tailscale (`SUNCOMM_VIA=ts`). P6 can be done remotely; **P7 needs the PC on a LAN cable at home** (TFTP server 192.168.2.88 + SSH to the RAM-booted OpenWrt).
- **Change before P6:** bootcmd now pings first, like the vendor's own recovery (`ping 192.168.2.88` → tftpboot): `run rb_net; if ping ${serverip} && tftpboot 0x44000000 suncomm-test.itb; then bootm 0x44000000#config@mp03.5-c1; fi; bootipq` → env_ramboot.bin md5 **bad22a38…**. Rehearsal again 9/9 (now with the RAM-test image → `Starting kernel`) + no-server case 20 s; log shows `ping failed; host 10.0.2.99 is not alive` where 10.0.2.99 came only from rb_net → `${serverip}` is expanded after `run rb_net`.
- **P6 ✅ (2026-11-30 14:03–14:11, the owner remote: "do remotely", via Tailscale only)**: guarded write → read-back bad22a38…; Linux still sees `serverip` undefined. Reboot 14:06:47 → **stock came back by itself**: kernel start ≈ 14:07:00 (date − uptime), cmdline normal, 5G up, Tailscale 14:10:18, MemAvailable 205 MB → **the way back works with the RAM-boot block in place and no PC.** Restore: guarded write of zeros → md5 fcd6bcb5… = backup; memwatch restarted.
  - Note: the fall-through was quick (kernel ~11 s after the reboot command, shutdown included), so U-Boot's ping gave up fast here (no 192.168.2.88 on the LAN; ASUS on LAN). Without a console we cannot see whether U-Boot's network came up at all → P7 will show it: if the PC (192.168.2.88, cable) never sees an ARP/ping/TFTP request, U-Boot's network path does not start in this mode → stock boots (safe) and that part needs UART.
- **P7 preparation (the owner at home):** PC on LAN cable; PC addresses 192.168.2.88/24 (TFTP for U-Boot) + 192.168.1.2/24 (SSH to the RAM OpenWrt at 192.168.1.1); `tftp_ro_server.py` serving `suncomm-test.itb` = images_ramtest .itb; Wireshark/tcpdump on the PC to see U-Boot's ARP/ICMP/TFTP; write env_ramboot → reboot → watch 4G heartbeat + logo light; SSH tests part by part; power-cycle with server off → stock; write zeros back.

## Extra checks while the owner travelled home (2026-11-30 ~14:15–14:30, via Tailscale)
- **Flash integrity after today's NOR writes ✅:** live md5 of mtd0–mtd15 (SBL1 … ledeinfo, TRAINING) = backup md5 for **all 16** (incl. mtd2/3 BOOTCONFIG, mtd10 APPSBLENV back to zeros, mtd13 ART, mtd14 ledeinfo).
- **J2 ✅ (image transfer + check on the router):** RAM-test .itb (29,398,704 B) → router /tmp over Tailscale in 57 s; router `sha256sum` = 769b2f25… = PC; deleted; MemAvailable 174 MB during, 203 MB after.
- **C10:** PC side already done 2026-11-29 (prepared file differs only at 0x80; matches OpenWrt main's helper). Live rehearsal (switch to old stock 1.5.2 in slot A and back) stays **at home**: 1.5.2 has no Tailscale → remote access would be lost.
- **P7 blocker found: this PC has no Ethernet port** (adapters: Wi-Fi Intel AC 9461, Tailscale, WSL). U-Boot only talks over the switch ports. Options: (A) USB-Ethernet adapter (recommended), (B) ASUS temporarily in access-point mode (PC on ASUS Wi-Fi bridged to the Suncomm LAN cable), (C) another computer with Ethernet for the TFTP server. Windows has `pktmon` built in to see U-Boot's ARP/ping/TFTP.
- **P7 read-only test script:** `notes/tools/p7_ramtest_checks.sh` (parts: base, switch, wan, modem, wifi, leds, thermal).
- **Rescue kit updated:** `%USERPROFILE%/Documents/suncomm_rescue_kit/ramboot_no_uart/` (3 env blocks, RAM-test .itb, plan, checks, SHA256SUMS).

## Method 2 — NAND one-shot RAM test (no cable, no PC, no ASUS change) — designed 2026-11-30
Why: the PC has no Ethernet. Stock U-Boot loads images from NAND itself (`bootipq`: `nand device 0 && setenv mtdids nand0=nand0 && setenv mtdparts mtdparts=nand0:<size>@<off>(fs) && ubi part fs && ubi read 0x44000000 kernel && bootm`), so the test image can sit in the **spare slot** and be loaded from there **once**.

Facts (read-only / disassembly, 2026-11-30):
- Spare slot = **mtd16 "rootfs_1" @0x80000, 0x3e00000** (old stock 1.5.2; backup `mtd_backup/mtd16_rootfs_1.bin`), 0 bad blocks. Active = mtd17 "rootfs" @0x3e80000, primaryboot 1, ubi0 attached (not touched). **[State change 2026-11-30 ~14:58: now holds the RAM-test UBI (N3); 1.5.2 returns at N5.]**
- NAND device number: bootipq calls `fdtdec_get_int(blob, 0, "spi_nand_available", 0)` (fn 0x4a9230ec, string @0x4a961d4d) 4× for the `%d`s; U-Boot DT dtb_11 (config@mp03.5-c1) has no such property → **0**.
- U-Boot has `test` ("minimal test like /bin/sh"), `saveenv` ("Saving Environment to %s… Erasing SPI flash… Writing to SPI flash…"), `ubi part/read`.
- Stock UBI geometry: PEB 128 KiB, LEB 126976, min I/O 2048, 0 bad PEBs.
- Stock has ubiformat/ubiattach/ubinize/ubiupdatevol/ubidetach.

One-shot logic (bootcmd is never modified while it runs — avoids hush reading a freed string):
`bootcmd = if test "${rb_armed}" = yes; then setenv rb_armed done; if saveenv; then run rb_go; fi; fi; bootipq`
- The "done" flag is **saved before anything is loaded**; if saving fails, nothing is loaded → stock.
- After any hang: power off/on → rb_armed=done → plain bootipq → stock.

PC results:
- **N1 ✅** `notes/tools/docker/make_ramtest_ubi.sh` → `recon/ramtest/nand/ramtest.ubi` 30,670,848 B (ubinize -p 128KiB -m 2048 -s 2048 -O 2048; one dynamic volume "kernel"); ubi_reader: PEB 131072, LEB 126976, min I/O 2048, volume "kernel"; **extracted volume sha256 = .itb sha256 769b2f25…**.
- **N1b ✅ 6/6 (PC rehearsal)** `uboot_once_rehearsal.py`: env_once_test.bin (md5 3f01667f…) and env_nand_ramtest.bin (md5 52228b01…) import OK; QEMU's flash env cannot be saved ("Failed (1)") → **rb_go not run, falls through to bootipq**, rb_armed=done in RAM.

Router steps (each needs the owner's yes):
| Step | What | Writes | Remote OK? |
|---|---|---|---|
| N2 ✅ | env_once_test (rb_go only echoes) → reboot → expect stock + `fw_printenv rb_armed` = done → proves test+saveenv on the real U-Boot; then zeros back + NOR md5 check | mtd10 (by U-Boot saveenv too) | yes (every path = stock) |
| N3 ✅ | `ubiformat /dev/mtd16 -y -f /tmp/ramtest.ubi`; verify via `ubiattach -m 16 -d 1` + read volume sha256 + `ubidetach -d 1` | **mtd16 spare slot** (old 1.5.2 erased; backup exists) | yes (stock untouched) |
| N4 | env_nand_ramtest → reboot → OpenWrt RAM test (4G heartbeat, Suncomm-TEST Wi-Fi / SSH via ASUS) → power cycle → stock; zeros back | mtd10 | **The owner at home** (power cycle) |
| N5 | from stock Linux only: guards (mtd16 name rootfs_1 AND offset 0x80000 = 524288 AND ubi0 on mtd17, no ubi1) → `ubiformat /dev/mtd16 -y -f mtd16_rootfs_1.bin` (same as RESTORE_STOCK L2; not `mtd write`, whose md5 check fits only a raw copy); verify: `ubiattach -m 16 -d 1` + per-volume sha256/md5 = backup volumes (`recon/suncomm_recon_20261128_221106/unpacked/rootfs_1/ubi/`), `ubidetach -d 1` | mtd16 | yes |
Residual risk N2/N4: U-Boot's own `saveenv` writes NOR; it uses the same location it reads from (proven P5), and afterwards all NOR md5s are compared with the backup.

Results on the router (the owner: "Yes, N2 and N3 now", remote via Tailscale). Raw router output (verbatim): recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md (local only). memwatch was not restarted after the N2 reboot (14:51) → not running.
- **N2 ✅ (14:49–~14:56)** guarded write env_once_test (fcd6bcb5… → 3f01667f…), reboot 14:51:02 → stock back (Tailscale 14:55). `fw_printenv` after boot: **`rb_armed=done`** → the real U-Boot ran `test`, cleared the flag and **saved the env itself** (`if saveenv` true; rb_go only echoed). Env saved by U-Boot now also held runtime values it adds itself: fdt_high=0x4A400000, fdtcontroladdr, flash_type=7, machid=8040004, soc_hw_version/major/minor, stdin/stdout/stderr=serial@78AF000 — **no serverip** (stock acfg/dump scripts unaffected; platform.sh reads machid only during sysupgrade). Zeros written back; **all 16 NOR/TRAINING md5 = backup** → U-Boot's saveenv wrote only APPSBLENV.
- **N3 ✅ (~14:56–14:58; corrected from dmesg uptime 386–391 s after the 14:51 boot and commit f122499 14:58)** guards (mtd16 = rootfs_1 @524288, ubi0 on mtd17, no ubi1, file md5 a653a36d…) → `ubiformat /dev/mtd16 -y -f /tmp/ramtest.ubi` rc 0 (496 PEBs). Verify: `ubiattach -m 16 -d 1` → 496 LEBs, 0 bad, volume 0 "kernel" dynamic 232 LEBs; **`head -c 29398704 /dev/ubi1_0 | sha256sum` = 769b2f25… = RAM-test .itb**; detached (dmesg "mtd16 is detached"; ubidetach printed a harmless error); /tmp file removed, MemAvailable 202 MB. Old stock 1.5.2 in the spare slot is now replaced (restore = N5 from `mtd16_rootfs_1.bin`).
- Remaining: **N4 (the owner at home)** → write env_nand_ramtest (md5 52228b01…) → reboot → watch: 4G light heartbeat = OpenWrt kernel runs; logo light blink→steady = OpenWrt ready; PC joins Wi-Fi "Suncomm-TEST" (key: recon/ramtest/wifi_key.txt) → `ssh root@192.168.1.1 'sh -s' < notes/tools/p7_ramtest_checks.sh`. Power off/on → stock (rb_armed=done). Then zeros back, N5 restore, NOR md5 check.

- **N5 prepared (2026-11-30 ~16:40):** backup `mtd16_rootfs_1.bin` verified as valid UBI (496 PEBs, image_seq 1579639787, 5 volumes; per-volume sha256 in `recon/n5_prep/volume_sha256.txt`, equal to the unpacked 1.5.2). Guarded script `notes/tools/n5_restore_spare_slot.sh` (`--dry-run` = guards only). **Dry run on the router: all 8 guards OK, nothing written** (file uploaded to /tmp, then deleted; RAM 139 → 203 MB). Real N5 = same script without `--dry-run`, after N4, with the owner's yes. Evidence: recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md.

## Method 3 — fully unattended N4 ("N4-auto"): nobody at home needed (designed 2026-11-30 ~17:00)
Goal (the owner: "can we do all of that with software only?"): run the real OpenWrt RAM test, collect all results, and
come back to stock **without anyone touching the router**, even if OpenWrt freezes.

Facts (2026-11-30, read-only / sources):
- **Hardware watchdog** at 0x0B017000 (stock DT `qcom,kpss-wdt-ipq5018`; OpenWrt dtsi `qcom,apss-wdt-ipq5018`,`qcom,kpss-wdt`, reg 0x40, sleep_clk 32768 Hz). Live read on stock (toolbox python mmap, read-only, toolbox removed after; script notes/tools/wdt_read.py): `+08 EN=1`, `+0C STATUS 9bd4→11a2` (being kicked), `+10 BARK=0xE2900` (28.3 s), `+14 BITE=0xEA600` (29.3 s). Layout = Linux `reg_offset_data_kpss` (RST 0x4, EN 0x8, BARK 0x10, BITE 0x14).
- **Linux 6.18 qcom-wdt** probe: `if (qcom_wdt_is_running) { qcom_wdt_start(); set_bit(WDOG_HW_RUNNING) }` → a watchdog started by the bootloader is taken over; our kernel has `CONFIG_QCOM_WDT=y`, `CONFIG_WATCHDOG_HANDLE_BOOT_ENABLED=y` (kernel kicks until procd opens it), `CONFIG_PANIC_ON_OOPS=y`, `CONFIG_PANIC_TIMEOUT=1` (any oops/panic → reboot after 1 s).
- **Stock U-Boot** has `mw` (memory write), `sleep`, `ubi create/write`, `env export`, `sf read`.

Design:
1. U-Boot one-shot (`rb_go`) first **arms the hardware watchdog** (`mw.l 0x0b017008 0; mw.l 0x0b017004 1; mw.l 0x0b017010 <t>; mw.l 0x0b017014 <t>; mw.l 0x0b017008 1`, t = 180 s × 32768), then loads the test image from the spare slot. Any freeze in U-Boot, early kernel or later → watchdog reset → rb_armed=done → **stock**.
2. Test image: a boot script runs the read-only part checks (p7_ramtest_checks.sh parts + extras: switch reset test, 5 GHz survey, openssl speed, mdio scan, MBIM/MM, ath11k), writes everything into a UBI volume `testlog` on the **spare slot only** (the only writable partition in that DTS), then reboots → stock. Hard guard: `(sleep 1200; reboot -f) &` started first.
3. Back on stock: attach mtd16, read `testlog` → full N4 results on the PC. Then zeros back to APPSBLENV, N5.
4. Optional: U-Boot-side capture before boot (`env export`, `sf read` NOR tail 0x3b0000–0x400000, SMEM) → `ubi write` into the spare slot → closes H7/C3 without UART.

Proof step first (remote-safe) — **W: watchdog proof**: one-shot env whose rb_go = arm watchdog 60 s → `setenv rb_wdt armed; saveenv; sleep 90; setenv rb_wdt nobite; saveenv; bootipq`. After the restart, `fw_printenv rb_wdt` = `armed` → the watchdog reset the board from U-Boot (works); `nobite` → it did not (design needs change). Every path ends in stock.
Residual risk: a U-Boot `mw` to the watchdog could in theory hang U-Boot (not expected: the same registers are written by the non-secure stock kernel) → router offline until a power cycle.
- **W ✅ (2026-11-30 17:22–17:30, the owner: "Yes: W now + build")** — watchdog proof on the real router: env_wdt_test (md5 86940167…) → reboot 17:24:41 → after boot `rb_armed=done`, **`rb_wdt=armed`** (no "nobite") → the watchdog armed from U-Boot reset the board during `sleep 90`. Kernel start ≈ 17:25:28 → effective bite ≈ 28 s although 60 s was written → BITE register is 20 bits (0x1E0000 & 0xFFFFF = 0xE0000 ≈ 28 s; stock DT `wdt-max-timeout = 32`). Zeros restored (fcd6bcb5…), memwatch restarted. Evidence: ROUTER_OUTPUT_LOG.md "W".
- **Design change from W:** the watchdog cannot cover the ~29 MB `ubi read`; it is armed **after** the read, immediately before `bootm` (`rb_wdt_arm`, 0xF0000 = 30 s). → `recon/uboot_env/env_n4auto.bin` md5 **3b28d5b9…** (`… ubi read 0x44000000 kernel && run rb_wdt_arm && bootm 0x44000000#config@mp03.5-c1`). Every element is proven live: one-shot flag (N2), slot read commands (= stock bootipq), watchdog (W). Not covered: a freeze inside U-Boot's own `ubi read` (stock code, same path stock uses at every boot).
- **PAUSED 2026-11-30 ~17:55 (the owner: PC going to sleep).** Done: ramtest2 image built OK (`recon/openwrt_build_main/images_ramtest2/`, itb 29,406,724 B + SHA256SUMS; build tree restored), N4-auto env block (env_n4auto.bin md5 3b28d5b9…), private files recon/ramtest2/files, scripts notes/tools/n4auto/, n4_read_testlog.sh, make_ramtest2_ubi.sh. **Not finished (Agent H stopped mid-way):** S3 kernel test on the ramtest2 kernel (partial output in recon/software_checks/s3_kernel_ramtest2*/ — re-run), build + verify `ramtest2.ubi` (kernel + testlog volumes), docs/N4AUTO_BUILD.md. Router state unchanged and safe: stock running, APPSBLENV zeros, spare slot still holds the first RAM-test UBI (N3), memwatch running. Next: resume these PC steps → the owner's yes for N3' (spare slot = ramtest2.ubi) and N4-auto.
- **N3' ✅ + N4-auto run 1 (2026-11-30 18:55–19:17, the owner: "yes for all")**: ramtest2.ubi written to the spare slot (kernel sha256 890f4239… read back, testlog empty). N4-auto env written, reboot 19:01:31; **stock came back by itself** ~19:06:36 (`rb_armed=done`) — the automatic way back works. **But testlog stayed empty (no results).** ~5 min means OpenWrt user space most likely ran, then either a write guard skipped (suspect: "exactly 1 writable mtd") or a check crashed the kernel (panic → reboot 1 s). Zeros restored.
- **Change for run 2:** n4auto.sh writes a CHECKPOINT (current logs + dmesg + logread + checkpoints.txt) into testlog at boot, after settle, after every p7 part and at the end; the "exactly 1 writable mtd" check is now a logged warning (target still pinned by name rootfs + offset 0x80000 + size + volume names). Rebuild → N3'' → N4-auto run 2.
- **N4-auto run 2 (2026-11-30 19:34–19:53)**: **OpenWrt booted on the real router — PROVEN-LIVE by the owner's eyes:** 4G LED blue heartbeat (our DTS trigger = kernel running) and logo LED steady blue (OpenWrt "running" state = boot completed). The owner power-cycled → stock by itself (`rb_armed=done`). testlog still empty, even the boot checkpoint → OpenWrt cannot write the NAND spare slot (cause to find). Zeros restored.
- **Run 3 design:** second result store = NOR 0:APPSBLENV (now writable in the ramtest2 DTS; exactly 2 writable partitions asserted: 0x80000 NAND spare + 0x1e0000 APPSBLENV). Each checkpoint also writes a gzip summary (/proc/mtd, mtd sysfs, ubi, write log, n4auto.log, ip link, key dmesg lines) with header "N4NOR v1 stage=… len=… sha256=…". Read on stock with `cat /dev/mtd10ro`; garbage there only means "bad CRC → defaults → stock"; zeros written back afterwards.
- **N4-auto run 3 (2026-11-30 20:13–20:30) — first data from OpenWrt running on the real router** (NOR summary, sha-verified; recon/ramtest2/run3/nor_summary.txt):
  - PROVEN-LIVE: OpenWrt 6.18.64 boots; all 18 partitions appear with the designed names/offsets/flags (NAND + NOR drivers work); eth0 has the correct MAC from ledeinfo.
  - **FINDING 1 (critical for install): NAND ECC/layout mismatch** — OpenWrt reads stock-written UBI with ECC errors -74 and corrupted volume tables. U-Boot reads the same NAND fine (stock boots), so an OpenWrt-written slot may be unreadable for U-Boot (and vice versa). Must be solved before any NAND install (DTS ECC settings of the qpic SPI-NAND / on-die ECC of GD5F1GQ5REYIG).
  - **FINDING 2: Ethernet switch not up** — only eth0 (DOWN), no lan1/lan2/wan DSA ports at ~124 s.
  - Run 4: NAND attempt disabled; richer NOR summary (NAND/ECC init lines first, switch/ethernet, modem, wifi, errors, p7 parts) at every stage.
- **N4-auto run 4 (2026-11-30 20:48–21:00) — two root causes found, both fixed:**
  - **NAND ECC: SOLVED (PROVEN-LIVE).** With `nand-ecc-strength = <8>` OpenWrt reads 5 stock-written spare-slot PEBs byte-identical (md5 = image, 0 ECC failures, 0 corrected bits); with 4 (run 3) everything failed. → normal DTS + 1G fallback DTS now use 8 (same as Xiaomi AX6000 ipq5018).
  - **Switch: root cause = chip revision.** `unrecognized switch (id=0x6642, ver=0x0050)` at MDIO 0x1d. The family-D table only had revision 0x0010 (EX511 RTL8367S-VB); ours (marking RTL8367SC) is 0x0050. The stock driver accepts by id only → new kernel patch **955** (`notes/openwrt-port/patches-switch-ver/`) matches family-D entries by chip id and logs the revision; test-applied cleanly to the patched 6.18.64 source; added to openwrt_build.sh and openwrt_build_ramtest2.sh.
  - Run 5 = ECC 8 + patch 955 + NAND result store back on (also tests the reverse direction: stock reading OpenWrt-written NAND).
- **Plan to close the remaining matrix items (2026-11-30 ~21:30, the owner: "can we resolve all that?")**
  - A. run 5 (building): NAND both directions, switch/DSA ports, chip/driver, MDIO 29, LAN link, CPU port 2.5G, WAN port + PHY address, MHI 952 binding, ModemManager, Wi-Fi radios/caldata/BDF/MACs.
  - B. run 6 (Agent K preparing, docs/N4_RUN6_PLAN.md): 5G data connect (MBIM, APN, IPv6 /64, TTL netdev, speed), DFS ch128, thermal under load, optional switch-reset GPIO marker test, optional live Tailscale, button event log (the owner presses).
  - C. **U-Boot capture run** (no OpenWrt): env_ubcapture.bin md5 592f8b21… — U-Boot reads NOR 0x3b0000–0x400000, NAND 0x7c80000–0x8000000 and `env export -t`, writes them into the spare slot's testlog (layout: 0x0 NOR tail, 0x50000 NAND tail, 0x3d0000 env text), then boots stock; stock reads testlog back. Closes NOR tail, NAND tail, live U-Boot env without UART.
  - D. The owner: button presses during run 6, md5 of backup copies, root password, purchases. E. hardware: USB-Ethernet (TFTP recovery), UART, programmer. F. later: N5, C10.
- **N4-auto run 5 (2026-11-30 21:53–22:52) — all stages reached; big step forward (PROVEN-LIVE, recon/ramtest2/run5/):**
  - **Switch works with patch 955:** `family D chip id 0x6642, revision 0x0050` → `found an RTL8367S-VB switch`; **CPU link 2.5G HSGMII up** (eth0 2.5Gbps/Full; first time on family D); DSA ports lan1, lan2, wan created; br-lan 192.168.1.1. wan "Link up 2.5G" = fixed link to SerDes1 (not a cable proof); lan1/lan2 no carrier at test time.
  - **NAND both directions proven:** OpenWrt (ECC 8) wrote the testlog volume at every checkpoint with read-back OK, and **stock read it back with matching sha256** → OpenWrt-written UBI is readable by the stock stack (U-Boot uses the same ECC as stock Linux).
  - **FINDING 3 — modem off:** `qcom-pcie 80000000.pcie: Device not found`. Stock DT powers the modem with **GPIO 27 output-high** (`pcie_sdx_gpio/sdx_power_gpio`), and stock U-Boot `bootipq` drives GPIO 27 LOW (disassembly) → OpenWrt never powered it. Fix: DTS `modem-power-hog` (GPIO 27 output-high) in main + fallback DTS; one-shot env powers it in U-Boot before the image read (`rb_modem_on`, env_n4auto.bin md5 adcea287…); n4auto run 6 records GPIO/PCIe state and tries `pci rescan` + qcom-pcie unbind/bind if the modem is missing (= the normal flash-boot case).
  - **FINDING 4 — 5 GHz caldata name:** kernel asks for `cal-ahb-b00a040.wifi.bin`; our entry sat under `b00b040` (the snippet said VERIFY). Fix: notes/tools/docker/fix_caldata_case.py adds the entry to the b00a040 case (both build scripts).
  - 2.4/5 GHz firmware (q6, WLAN.HK.2.7.0.1-01744) boots on both radios.
- **U-Boot capture ✅ (2026-11-30 22:55–23:05):** U-Boot read and stored in the spare slot: **NOR tail 0x3b0000–0x400000 = 100 % 0xFF**, **NAND tail 0x7c80000–0x8000000 = 100 % 0xFF** (both erased/unused → closes H7 "NOR/NAND tails" without UART), and its live environment (`bootdelay=1` live-confirmed, no ethaddr/serverip). Files: recon/ubcapture/. Zeros restored.
- **N4-auto run 6 (2026-11-30 23:05–23:50) — modem + 5G data + DFS (PROVEN-LIVE, recon/ramtest2/run6/):** modem powered by GPIO 27 (DTS hog + U-Boot `rb_modem_on`) → PCIe link, ModemManager 1 modem, `simple-connect` rc=0, data netdev **wwan0**, IPv4 /30 + **IPv6 /64** (ping 1.1.1.1 and ping6 OK), TTL rule `oifname "wwan*"` matches. 5 GHz caldata OK (b00a040), AP on **ch 128 HE80, DFS CAC 60 s passed** (ENABLED after 65 s). Thermal max 64 °C under 60 s load. **E3b marker test: GPIO 39 clears the switch marker (= switch reset), GPIO 33 does not.** Download 0 Mbit/s (http EPERM, https clock 1970) → fixed in run 7. Zeros restored.
- **N4-auto run 7 (2026-12-01 00:00–00:50) — 5G speed measured (PROVEN-LIVE, recon/ramtest2/run7/):** ntpd set the clock first, then **HTTPS 10 MB in 3.35 s = 25.0 Mbit/s** (single stream), 60 s download loop avg **25.9 Mbit/s**, CPU max 63 °C. 5G IPv4 + IPv6 /64 again OK; 5 GHz AP ch 128 HE80 DFS CAC passed (ENABLED after 65 s). Plain HTTP still refused with "Operation not permitted" (cause open → run 8 probe). Testlog PASS, APPSBLENV zeros restored (md5 fcd6bcb5…), memwatch restarted.
  - **Finding — 2.4 GHz AP never started:** OpenWrt main ships `wireless.default_radioN.disabled='1'`; our 99-ramtest enabled the radio but not the interface. Fixed in make_ramtest.py (99-ramtest) and n4auto E7 (also enables default_radio 2.4 GHz).
- **Run 8 prepared (2026-12-01):** DTS switch `reset-gpios = <&tlmm 39 GPIO_ACTIVE_LOW>` (main + fallback + ramtest2; validates the driver reset path), E7c 2.4 GHz AP status, E7d txpower + MAC prefix per AP + `iw reg get` (T10), E10m 4-stream download, HTTP EPERM probe (nc port 80, ip rule, nft). N4_RESETTEST=0.
- **N4-auto run 8 (2026-12-01 04:53–~04:55) — partial (PROVEN-LIVE, recon/ramtest2/run8/):** switch probed with `reset-gpios` GPIO 39 (lan1/lan2/wan created → T7 done); **2.4 GHz AP phy0-ap0 started**; then an **unexpected reset ~1 min after boot during the settle wait**, before any test (testlog: only "boot" checkpoint; NOR summary stage=boot). Stock came back by itself (one-shot design worked). Zeros restored, memwatch restarted.
- **Run 8b prepared:** flight recorder in the settle wait (dmesg + logread + load/memory to the NAND testlog every 10 s, `N4_FLIGHT`), same image otherwise, to catch the cause of the reset.
- **Run 8b (05:23–~05:26):** same silent reset, between 138 s and ~152 s uptime; flight log calm (load ≤1.1, MemAvailable ~160 MB, no oops/ath11k/q6 message) → hardware-level reset; 2.4 GHz AP up since 29 s = main suspect.
- **Run 8c (06:22–06:43):** 2.4 GHz AP off at boot → **no reset for the full 20 min** (switch reset-gpios cleared as a suspect). Script bug: the E10m bare `wait` also waited for the 1200 s guard job → stuck after "extras" until the guard reboot. Fixed (`wait $MSP`).
- **Run 8d (07:16–07:31) — full run (PROVEN-LIVE, recon/ramtest2/run8d/):** 5G IPv4 + IPv6 /64 again; **HTTPS single 26.5 Mbit/s, 4 streams 84.3 Mbit/s** (load 0.19), 62 °C; 5 GHz ch 128 DFS OK (24 dBm); **2.4 GHz AP started late (567 s) survived a 180 s soak** (ch 1, 27 dBm). MAC prefixes 58:48:49. Plain HTTP still EPERM (output policy accept; cause open). So the reset needs the 2.4 GHz AP **at boot** (open: T9b).
- **Run 8e (09:18–09:34) — full run (PROVEN-LIVE, recon/ramtest2/run8e/):** 2.4 GHz AP switched on at **126 s** uptime and left on to 900 s (~13 min) through 5G connect, downloads (single 27.1, 4 streams 77.3 Mbit/s), load (65 °C), 5 GHz DFS and soak → **no reset**. HTTP probe v2: http://1.1.1.1/ and http://portquiz.net:8080/ work; only speedtest.tele2.net fails, also with Tailscale and fw4 stopped → host-specific, **plain HTTP works**.
- **T9b fix designed:** `final-image/files/etc/init.d/wifi24-late` (START 19, before netifd) holds the 2.4 GHz radio and starts it at 130 s uptime. **Run 8f** validates it in a real boot (2.4 GHz AP enabled in the config like a normal setup).
- **Run 8f (10:01–10:17) — T9b fix validated (PROVEN-LIVE, recon/ramtest2/run8f/):** 2.4 GHz AP enabled in the config, `wifi24-late` held it: down at 123 s, **up at 137 s**, then ~12.7 min stable with 5G (4 streams 83.9 Mbit/s), load (66 °C), 5 GHz DFS and soak. No reset.

- **Run 9 / 9b (2026-12-01 12:29–13:10) — software replacements for physical tests (PROVEN-LIVE, recon/ramtest2/run9, run9b):**
  - **LAN1 / LAN2 data path:** switch-internal PHY loopback (BMCR bit 14 via `mdio … user_mii phy N`): 0 packets without loopback → **rx 12 / tx 12** with loopback on each port. Processor → 2.5G CPU link → switch → each LAN PHY and back works in OpenWrt.
  - **WAN data path:** RTL8221B PCS loopback (MMD3 reg 0 bit 14, 0x205c → 0x605c → restored): **+6 frames back for 6 pings** → switch port 7 → SerDes1 → WAN PHY path (patches 953/954) carries traffic.
  - **Buttons:** GPIO 23/29/38 idle high (active-low keys not pressed), gpio-keys driver bound.
  - **Wi-Fi neighbour scan:** 5 GHz 20 networks on 7 channels (run 9), 2.4 GHz 22 networks via `iw … scan ap-force` (9b).
  - **Final-image 5G link:** netifd `proto modemmanager` (apn yes, ipv4v6, allowedmode 5g) up at once, l3 wwan0; modem modes "allowed: 5g" before and after; carrier /64 published as prefix → **br-lan gets global IPv6 (method 1)**.
  - **Virtual LAN client** (netns + veth on br-lan): DHCPv4 192.168.1.107, **ping via 5G OK**; RA gives 2402:…/64 + ULA + default route (MTU 1432); **forwarded IPv6 TCP hop limit 64** (client sent 100, run 9). IPv4 TTL: ICMP 99 = expected (rule excludes ICMP like stock) → TCP proof in run 9c.
  - Test-script bugs fixed on the way: BusyBox `timeout` runs its own `ip` applet (no netns) → full ip by path; no `arping` in the image → ping as ARP generator; temporary managed vif on phy0 refused → scan via the AP with `ap-force`.

- **Run 9c (2026-12-01 13:36–13:44) — PROVEN-LIVE (recon/ramtest2/run9c):** **IPv4 TTL 64 on forwarded TCP** (client sent 100 → 3 × ttl 64 on wwan0); client HTTP via 5G OK; **software flow offloading works on the 5G netdev `wwan0`**: 4 connections offloaded, CPU busy 59 % → 44 % at ~55 Mbit/s (client on the same CPU). Client IPv6 address not formed in the netns/veth harness (router side proven: /64 on br-lan, RA prefix + route to clients, HL 64 in run 9) → final check with a real phone. N5 again afterwards.

- **Run 10 (2026-12-01 14:43–14:51) — same-hour speed twin + WireGuard (PROVEN-LIVE, recon/ramtest2/run10):** OpenWrt 4 × 10 MB HTTPS via 5G **76–82 Mbit/s, CPU 61 %**; stock 30 min earlier with the same method (`notes/tools/stock_speed4.sh`, toolbox curl) **96–100 Mbit/s, CPU 55 %** → OpenWrt about 20 % slower on router-originated downloads (T14). **WireGuard 127 Mbit/s** with both tunnel ends on this CPU (O15 done).

- **Install rehearsal step 0 (2026-12-01 15:20–15:24) — PASS (PROVEN-LIVE):** one-shot U-Boot block wrote a 0xA5 pattern to the unused NOR tail 0x3F0000 (4 KiB, 256 KiB past the last partition), read back + `cmp.b` (**sfw_write=ok**), erased it again, read back (**sfw_erase=ok**), booted stock. U-Boot `sf erase/write` + `cmp` are now proven live on this board (needed by the A/B fallback). mtd0–15 = backup afterwards; zeros restored.

- **INSTALL REHEARSAL (2026-12-01 15:44–15:58) — PASS with 2 findings (PROVEN-LIVE, recon/irehearsal/result):** the real install image (squashfs factory UBI + testlog) in slot A, BOOTCONFIG → slot A, `env_fallback` armed. **OpenWrt booted from flash 3 times** with the stock U-Boot (root on ubiblock, overlay on /dev/ubi0_2 ubifs, overlay proof survived reboots), then **the U-Boot A/B fallback switched back to stock by itself** (`fb_fell=yes`, `fb_fixed=bc1`, both copies original). Findings: (A) `fw_setenv fb_count 0` did not take effect → fallback after 3 starts instead of 4 (must be fixed: T15); (B) modem missing on PCIe in a flash boot (bootipq drives GPIO 27 low; "Device not found") → late PCIe bring-up needed (T16). Restored: zeros, mtd0–15 = backup, N5.

- **INSTALL REHEARSAL v2 (2026-12-01 17:07–17:13) — FULL PASS (PROVEN-LIVE, recon/irehearsal/result_v2):** design v2 "env boot" — BOOTCONFIG stays on stock and is **never written**; the U-Boot env (`env_install_v2`) powers the modem, loads slot A and counts starts. The real install image started **4× from flash**; **5G modem found immediately (T16 fixed)**, **boot confirmation via fw_setenv works (T15 fixed, 64 KiB sector config)**, overlay persists, counter 1→2→3 on unconfirmed starts, then the env fallback started stock by itself. Restored: zeros, mtd0–15 = backup, N5. **This is the install method for the real install.**

- **Run 12 / 12c (2026-12-01 19:59–21:00) — buttons PROVEN-LIVE + speed per core:** the owner pressed MESH, Reset (short) and LIGHT twice each by the clock (delayed reboot so the instructions arrived first): all six presses + releases logged as `wps`, `reset`, `BTN_0`; LIGHT toggled the logo light blue → off → blue. Speed (run 12): both CPU cores evenly loaded (50–62 % each) at 56–77 Mbit/s; packet steering / larger TCP buffers gave no clear gain — 5G network variation dominates (T14). Lesson: schedule the reboot 90 s later so the user gets the instructions before the router goes offline.

# Install rehearsal + A/B fallback test (step 1) — plan, prepared 2026-12-01

**Goal:** prove the real install path before the real install: the **installable** OpenWrt image (squashfs factory
UBI, not a RAM test) in slot A, booted **from flash** by the stock U-Boot, its settings area (overlay) working, and our
**automatic fallback**: after 3 starts that OpenWrt does not confirm, U-Boot switches back to stock 3.4.2 by itself.
Stock 3.4.2 in slot B is never touched (read-only to OpenWrt). At the end everything is restored (zeros, N5).

## Proven building blocks (all 2026-12-01 unless noted)
| Block | Evidence |
|---|---|
| Stock U-Boot boots slot A after a BOOTCONFIG switch | C10 rehearsal (1.5.2 from slot A) |
| BOOTCONFIG switch from Linux, one copy at a time, read-back | C10 (6 writes) |
| U-Boot `sf erase/write` + `cmp` on this board | step 0 (sfw_write=ok, sfw_erase=ok) |
| U-Boot `if test`, `setenv`, `saveenv`, `run`, watchdog arming | N2, W, N4-auto runs |
| Fallback logic (counter 0→1→2→3, per-copy BOOTCONFIG fix, plain stock boot after a fallback) | QEMU 6/6, only live-proven constructs (no `elif`) |
| OpenWrt FIT config `config@mp03.5-c1` = what stock U-Boot asks for | U-Boot strings `bootm 0x%x#%s`, U-Boot DT |
| Root filesystem: `root=/dev/ubiblock0_1` appended by our DTS (same as GL-B3000) | DTS `bootargs-append` |
| Rehearsal state machine (confirm, 3 fail boots, Linux last-resort return) | PC simulation 5 boots |

## Image (built by `notes/tools/docker/openwrt_build_irehearsal.sh`)
- Current tree: ECC 8, patch 955, modem power hog, caldata fix, switch reset GPIO 39, wifi24-late, suncomm-selftest.
- DTS variant: only `0:BOOTCONFIG`, `0:BOOTCONFIG1`, `0:APPSBLENV` writable (3 lines differ); slot B, ART, ledeinfo stay read-only.
- Slot-A UBI (`make_irehearsal_ubi.sh`): kernel (0), rootfs (1), rootfs_data (2, autoresize), testlog (3, 1 MiB).

## Run order (from stock 3.4.2 via Tailscale; each step checked before the next)
1. **Slot A** := rehearsal UBI (guarded `ubiformat /dev/mtd16`, read-back of the kernel volume).
2. **APPSBLENV** := `env_fallback.bin` (fb_count 0; guarded `mtd write`, `fw_printenv` check).
3. **BOOTCONFIG** := slot A (`c10_switch.sh switch`, one copy at a time, read-back).
4. **Reboot.** Expected sequence (≈ 8–12 min, no contact during it):
   | Start | U-Boot | OpenWrt |
   |---|---|---|
   | 1 | counter → 1 | boots from flash, self-test, overlay proof, **confirms** (`fb_count 0`), enters fail mode, reboots |
   | 2–4 | counter → 1, 2, 3 | does **not** confirm, logs, reboots |
   | 5–7 | counter = 3 → **fixes BOOTCONFIG copy 0, then copy 1** (one reset each), sets `fb_fell=yes` | — |
   | 8 | `fb_fell=yes` → plain boot | **stock 3.4.2** (reachable via Tailscale again) |
5. **Read results on stock:** testlog (all 4 OpenWrt starts), `fw_printenv fb_fell fb_fixed`, BOOTCONFIG md5 = original.
6. **Restore:** APPSBLENV zeros, mtd0–15 = backup, N5 (slot A = stock 1.5.2).

## Backup plan
| If … | Then |
|---|---|
| OpenWrt does not boot at all (kernel/root fails) | kernel panic → reboot → counted → after 3 the U-Boot fallback returns to stock |
| OpenWrt hangs before Linux takes the watchdog | watchdog armed by U-Boot bites after ~30 s → counted → fallback |
| `fw_setenv` damages the env | U-Boot sees a bad CRC → plain `bootipq` (= OpenWrt, no counter) → the rehearsal script's 5th-start safety writes the original BOOTCONFIG back from Linux → stock |
| U-Boot fallback write fails | same Linux safety at the 5th OpenWrt start |
| Everything fails and OpenWrt keeps running | normal OpenWrt with LAN 192.168.1.1 — needs a person at the router (power cycle does not help) → UART/USB-Ethernet; this is the only case that needs hands |
| Power cut during a NOR write | one copy at a time; the other copy stays valid |

**Residual risk:** the last row (all three independent return paths fail). The home has no normal Wi-Fi/internet until
someone reaches the router. Every other case returns to stock automatically.

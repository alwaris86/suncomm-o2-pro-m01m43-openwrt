# 09 · Wi-Fi — IPQ5018 (2.4 GHz) + QCN6122 (5 GHz)

**What it is:** two radios driven by a separate Wi-Fi processor (Q6) with Qualcomm firmware; Linux driver ath11k.

| Setting | 2.4 GHz (IPQ5018 internal) | 5 GHz (QCN6122) |
|---|---|---|
| Antennas | 2 × 2 | |
| Board data (stock) | `bdwlan.b24` | `qcn6122/bdwlan.b60` |
| Calibration | ART @0x1000 | ART @0x4c000 |
| Channel (default) | **6** (was 1: 10 neighbours, 45 % busy) | **128** (DFS radar check 1–2 min after start) |
| Width | HE20 (HE40 supported, test pending) | **HE160** |
| Power | 27 dBm (= stock) | 24 dBm (= stock) |
| Country | MY | MY |
| Firmware memory | mode 1, BDF at 0x4c400000 | BDF 0x4d100000, M3 dump 0x4df00000 |

**Files**
- `dts/wifi.dtsi`: Q6 processor + both radios; `dts/nss-wifi.append.dtsi`: extra settings for the NSS image.
- `openwrt/11-ath11k-caldata.snippet`: copies the calibration out of ART at start.
- `files/main/etc/init.d/wifi24-late`: starts 2.4 GHz after the 5G link (avoids a start-up clash, run 8f).
- Wi-Fi names and password are set by first boot (`90-system`). Private build: filled from private settings at build
  time. **Public image:** copied from the Suncomm half (`wlan0` = 2.4 GHz, `wlan1` = 5 GHz); if Suncomm has none saved,
  the setup network `Suncomm-O2-OpenWrt` / `suncomm-o2-setup` (change it after the first login).
- `files/base/usr/sbin/suncomm-stock-import` + `files/base/etc/uci-defaults/90-suncomm-stock-import` (public image):
  open the Suncomm half **read-only** (refuses unless `rootfs_1` is read-only; UBI attach, mount, detach) and
  - `wifi`: copy Suncomm's Wi-Fi settings to RAM (`/tmp/suncomm-stock/wireless`);
  - `board`: make `board-2.bin` for both radios = 104-byte header (`variant=Suncomm-O2`) + Suncomm's `bdwlan.bin`.
    Byte-identical to the private build's files (checked in BusyBox on the PC, 2026-12-10). So the public download
    contains no Suncomm/Qualcomm board files. Private builds already contain them: the tool then does nothing.
    Suncomm's `wifi_fw` squashfs cannot be mounted by Linux 6.x (non-standard XZ options: "failed sanity check"), so the
    tool reads each file's xz block straight from the volume (fixed place, same in Suncomm 1.5.2 and 3.4.2), unpacks it
    with `unxz` (package `xz`, in `config/main.config`) and accepts it only with the right sha256.

**Open:** 2.4 GHz gives ~44 Mbit/s close by (expected 100–150) → HE40 test when the owner is home.

# OpenWrt build plan (prepared 2026-11-29, not run yet)

Run only when no other heavy job runs (rule P1). A full build needs ~20–30 GB disk (Docker volume) and several hours on 4 threads the first time; RAM ~2–3 GB with `-j3`.

## 1. Build the host image
```
docker build -t suncomm-openwrt-build -f notes/tools/docker/Dockerfile.openwrt-build notes/tools/docker
docker volume create openwrt-tree
```

## 2. Get the source (inside the container, on the volume)
```
docker run -it --rm --memory 3g -v openwrt-tree:/home/builder/work suncomm-openwrt-build bash
cd work && git clone --branch openwrt-25.12 https://github.com/openwrt/openwrt.git && cd openwrt
./scripts/feeds update -a && ./scripts/feeds install -a
```

## 3. Add the Suncomm O2 Pro board (our changes)
- `target/linux/qualcommax/dts/ipq5018-suncomm-o2.dts` ← `notes/dts/ipq5018-suncomm-o2.dts` (after the switch/WiFi TODOs are done)
- `target/linux/qualcommax/image/ipq50xx.mk`: `Device/suncomm_o2` modelled on `yuncore_ax830` (`$(call Device/FitImage)`, `$(call Device/UbiFit)`, `BLOCKSIZE 128k`, `PAGESIZE 2048`, `DEVICE_DTS_CONFIG := config@mp03.5-c1`, packages `ath11k-firmware-ipq5018-qcn6122 kmod-ath11k-pci kmod-mhi-pci-generic kmod-mhi-wwan-ctrl kmod-mhi-wwan-mbim umbim kmod-dsa-rtl8365mb tailscale`)
- `target/linux/qualcommax/ipq50xx/base-files/etc/board.d/02_network`: all switch ports = LAN; WAN = modem (`wwan0` / MBIM)
- `.../etc/hotplug.d/firmware/11-ath11k-caldata`: `suncomm,o2)` → `caldata_extract "0:ART" 0x1000 0x20000` (IPQ5018) and `0x4c000 0x20000` (QCN6122), MAC from `ledeinfo` 0x18
- board data (BDF): package the stock `bdwlan.b24` / `qcn6122/bdwlan.b60` as an ipq-wifi board-2.bin (local only)

## 4. Configure and build
```
make menuconfig   # Target: Qualcomm Atheros 802.11ax WiSoC-s → IPQ50xx → Suncomm O2 Pro
make -j3 download && make -j3 V=s 2>&1 | tee build.log
```

## 5. First test (needs the UART adapter, no flash write)
- `bin/targets/qualcommax/ipq50xx/openwrt-*-suncomm_o2-initramfs-uImage.itb` → TFTP → U-Boot `tftpboot` + `bootm` (RAM only)

## Checks before building
- DTS compiles (done: 0 errors with the draft) — redo after TODOs.
- **Disk (checked 2026-11-29): Docker data is on C: (`docker_data.vhdx` 31.5 GB), C: has only 31 GB free** → a 20–30 GB build would nearly fill C:. Options (the owner decides): move Docker's disk image to F: (Docker Desktop → Settings → Resources → Disk image location; F: 839 GB free), or reclaim space (build cache 14 GB, 10.6 GB reclaimable; volumes 11.1 GB, 9.2 GB reclaimable — may include the owner's own projects, so list before deleting).

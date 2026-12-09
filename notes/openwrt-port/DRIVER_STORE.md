# Suncomm O2 Pro (M01M43) driver store (the owner's option B, 2026-12-05)

**For the owner:** in OpenWrt, **System → Software** can install any normal app (from OpenWrt) **and** any driver (from our own store on GitHub), without asking me. You only push the store branch once per new image.

## Why it exists
- Driver packages (`kmod-*`) must match the exact kernel. Ours carries our own patches, so its fingerprint ("vermagic") differs from official OpenWrt.
- `apk` therefore refuses official drivers (proven: without our store, `kmod-usb-printer` → "no such package").
- The store holds **every** driver built for our kernel. This is the same method the official OpenWrt buildbots use: `CONFIG_ALL_KMODS=y`.

## What is where
| Item | Place |
|---|---|
| Build switch | `final-image/features.config`: `CONFIG_ALL_KMODS=y` (drivers are packages, not in the image) |
| Build export | `notes/tools/docker/openwrt_build_finalimg.sh`: `make IGNORE_ERRORS=m` (a failing driver cannot stop the image); copies `bin/targets/qualcommax/ipq50xx/packages` → `recon/openwrt_build_main/driver_store/feed` + `KERNEL_VERMAGIC` |
| Store branch | git branch **`driver-store`** (orphan, separate from main). Local worktree `recon/driver_store/branch/`. One folder per kernel fingerprint, containing `kmod-*.apk` + signed `packages.adb` + `KERNEL_VERMAGIC` |
| Router side | first boot (`99-suncomm-firstboot`) reads its own fingerprint from `/lib/apk/db/installed` (`P:kernel` → `V:6.18.64~<vermagic>-r1`). It adds one line to `/etc/apk/repositories.d/customfeeds.list`: `https://raw.githubusercontent.com/alwaris86/suncomm-o2-pro-m01m43-openwrt/driver-store/<vermagic>/packages.adb` |
| Signature | index signed with the build key (`private-key.pem` in the build tree, never published); the image contains the matching `/etc/apk/keys/public-key.pem` |

**Drivers only (privacy):**
- The build's target folder also contains 20 base packages (base-files, libc, dropbear …).
- These are removed from the public store, and the index is rebuilt and re-signed with `apk mkndx --sign-key` (1261 packages).
- The router gets base packages from OpenWrt as usual.

## Build 2026-12-05 (image factory.ubi 5a45185b…, kernel fingerprint 05682bf1…)
- **Result:** FINAL BUILD OK, **0 driver packages failed**; 1278 target packages → **1261 kmods, 46 MB** in the store.
- **Kernel compared before/after** (`recon/driver_store/kernel_config_before.txt` / `_after.txt`):
  - **nothing removed** from the kernel; 1159 drivers became modules (n → m).
  - **one built-in part became a module:** `PHY_QCOM_QMP_COMBO`. It is only for laptop/phone USB3+DisplayPort PHYs (sc7180, sm8xxx, x1e…); the Suncomm uses `ipq5018-uniphy-pcie/usb3` + `ipq5018-usb-hsphy` → **no effect**.
  - **272 small options added (n → y):** mostly sub-options of the new modules, plus dormant hooks such as NETFILTER_EGRESS (static key), NETPOLL, XFRM, NF_CONNTRACK_LABELS, PAGE_POOL_STATS. Official images carry the same.
  - **Untested on the router:** the speed and stability of this kernel → it is part of the home test (this is now the home-test image).
- **Size:** kernel 5,837,112 → 6,014,360 bytes (+177 KB); squashfs rootfs +47 KB → about 0.25 MB less room for apps.
- **Storage on the router** (measured DR9):
  - OpenWrt slot 62 MB, settings/app area (overlay) 27 MB (reserved 1.3 MB).
  - Used: about 1.5 MB; the black box worst case is about 3–4 MB compressed (4 boots × ≤ 3 MB logs, zstd).
  - **About 20 MB free for apps.** Drivers are 5–100 KB each; big apps like Samba (~10 MB) would fit only once.
  - RAM: 441 MB visible, about 170 MB available even during the full-speed test.
- **Tests** in the built image (arm64 emulation, official feeds online + our store, full signature checks):
  - our signed index is trusted;
  - **all 1261 drivers resolve together without conflicts** (simulated; 193 MB if all were installed);
  - real installs of kmod-usb-storage, kmod-fs-ext4, kmod-usb-printer, kmod-wireguard → `.ko` files in /lib/modules;
  - without our store, official drivers are refused.
- **Not testable before publishing:** the download over https from raw.githubusercontent.com. Check after the push: `apk update` on the router (or the emulated copy) must list the store.

## The owner's steps (once per new image; nothing personal is in this branch)
1. `git push origin driver-store`. The branch only holds driver files + README; about 46 MB.
2. **Later images:** I add the new fingerprint folder to the branch. Keep the old folder until no router runs that image any more.

## Release plan (agreed 2026-12-05, after the final test)
- OpenWrt-style files: kernel (initramfs, rescue), factory (our guided install only, NOT the Suncomm upgrade page), sysupgrade.
- Two builds:
  - **private** (the owner's Wi-Fi etc., never uploaded);
  - **clean public** (OpenWrt defaults). Same kernel → same driver store.
- GitHub **draft** release → the owner checks → publish. Pre-release first, full release after weeks without problems. No nightlies.
- Before the first public release: sysupgrade rehearsal (checklist F7).

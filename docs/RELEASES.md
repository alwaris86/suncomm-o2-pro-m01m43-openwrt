# Releases, drivers and updates

How this project publishes firmware. It follows the way official OpenWrt does it, so it behaves like any other OpenWrt router.

> **Status:** pre-release **v0.2.0** (2026-12-13) = source, patches, tools and docs, **no firmware images**. The first firmware release is a release candidate (`v1.0.0-rc1`). It follows after the update rehearsal (checklist F7) and the move to an OpenWrt stable branch.

## What a release contains

Each release is one page under [Releases](https://github.com/alwaris86/suncomm-o2-pro-m01m43-openwrt/releases). **You only ever flash one file.** Which file depends on your situation.

| File | When to use it |
|---|---|
| `…-squashfs-factory.ubi` | **First install**, from Suncomm, with the guided installer. Do **not** use the Suncomm upgrade page. |
| `…-squashfs-sysupgrade.bin` | **Update** an OpenWrt that is already installed (*System → Backup / Flash firmware*). Settings are kept. |
| `…-initramfs.itb` | **Rescue / try-out** from memory only, through a serial cable or the network. Nothing is written. Advanced users. |
| `SHA256SUMS` | Checksums. Compare them before flashing. |
| `…manifest` | List of every package inside the image. |
| `drivers-<version>.tar.gz` | Offline copy of all drivers for this release. Normally not needed (see below). |
| `CHANGELOG` section | What changed, known problems, and the upgrade notes. |

## Version numbers

- Format: `vMAJOR.MINOR.PATCH`, for example `v1.0.0`. Each release states the OpenWrt version it is built on.
  - **PATCH** (`v1.0.1`): fixes only, including driver fixes. Safe to update.
  - **MINOR** (`v1.1.0`): new features, or a newer OpenWrt service release.
  - **MAJOR** (`v2.0.0`): a new OpenWrt major release. Read the upgrade notes first.
- **Release candidates** (`v1.0.0-rc1`, `-rc2`) are marked *pre-release* on GitHub: for testers.
- A version becomes a normal release after **2–4 weeks without serious problems**.
- **No nightly builds.** Development builds stay private. Like OpenWrt "snapshots", they are not meant for everyday use.

## Drivers

Drivers (`kmod-*` packages) are built for one exact kernel and cannot be mixed between kernels. Official OpenWrt solves this with a separate driver folder per kernel. This project does the same.

- Every release has its own folder in the **driver store**, the `driver-store` branch of this repository. The folder is named after the kernel's fingerprint.
- The router adds its own folder on the first start. *System → Software* then offers every driver; **you only install what you need.**
- The store is signed. The router only accepts drivers signed with this project's key.
- Drivers are **not** attached one by one to a release (there are about 1,300). The release has one offline archive instead.

**When a driver is updated:**
- Drivers do **not** get separate versions. This is the same as official OpenWrt.
- A driver fix ships as a new **firmware PATCH release** (for example `v1.0.0 → v1.0.1`), with its own new driver folder.
- Reason: a driver and its kernel always have to match. Updating them together is the only safe way.
- Old driver folders stay online as long as their release is supported, so nothing breaks for routers that have not updated yet.

## Apps

- Apps (VPN, ad-blocking, file sharing …) come from the **official OpenWrt servers**, exactly as on any other OpenWrt router.
- OpenWrt updates them on its own schedule. You update them in *System → Software*.
- **Release candidates (`v1.0.0-rc…`) are built on OpenWrt's development branch** (decided 2026-12-13). The stable branch 25.12 (Linux 6.12) lacks the switch-chip support this router needs (RTL8367S SGMII/HSGMII), which only exists in the development branch (Linux 6.18).
  - Because the development branch's app servers change every day, an rc points to a **frozen copy of the apps that match it** (planned: published with the rc), so *System → Software* keeps working.
  - Security fixes for apps then arrive with the next project release, not daily.
- **Before the final v1.0.0:** try to move the project's patches to the stable branch (backport the switch support). If that works, v1.0.0 is built on stable and uses the official app servers directly.

## Support

- The newest release gets fixes. The previous release keeps its driver folder for at least 3 months after a newer one appears.
- Problems: [open an issue](https://github.com/alwaris86/suncomm-o2-pro-m01m43-openwrt/issues/new/choose) with your release version and the output of `suncomm-selftest`.

## After installing

1. Connect to the Wi-Fi or a LAN port and open **`https://192.168.100.1`** (your browser warns about the certificate the first time: this is normal for routers).
2. Log in and **set your own password at once** (*System → Administration*). A fresh public image has no password, like official OpenWrt; the web page reminds you until one is set.
3. Check the system: *Status → Overview* (the 5G modem box shows the signal), or run `suncomm-selftest` over SSH. A healthy router shows no FAIL lines.
4. Back to Suncomm at any time: *System → Firmware switch → Start Suncomm*.

## How a release is made (maintainer checklist)

1. **Clean public build:** OpenWrt defaults, no personal Wi-Fi names or keys (the private build is never uploaded). Same kernel → same driver store folder.
2. **Checks:**
   - image contents verified;
   - self-test on a real router;
   - home test with real devices;
   - update rehearsal (old release → new one with `sysupgrade`, settings kept);
   - firmware switch in both directions.
3. **Publish the driver folder** to the `driver-store` branch, then confirm on a router that *System → Software* can download from it.
4. **Draft release** on GitHub: assets, `SHA256SUMS`, changelog, known problems. It is reviewed first, then published as a *pre-release*.
5. **Promotion:** after 2–4 weeks without serious problems it becomes a normal release, with a short announcement in the OpenWrt forum thread.

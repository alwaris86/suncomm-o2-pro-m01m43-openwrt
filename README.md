# Suncomm O2 OpenWrt — app store

Apps (LuCI apps, tools, VPN, disk and network utilities, with everything they need) for the Suncomm O2 OpenWrt images,
built from **the same sources, on the same day, as the image itself**, and signed with the build key inside that image.
The router uses them automatically (System → Software, or `apk add …`); see `suncomm-appstore status` on the router.

| Folder (= store id: tree revision + feed hash) | Image | Packages |
|---|---|---|
| `r0-5b38de0-2c56e735` | NSS build tree r0-5b38de0 (kernel fingerprint b3e9469d…, Linux 6.18.66); first image that names it: the next build after 2026-12-14 | 494 packages, 200M |

- Kernel drivers (kmod-*) are in the `driver-store` branch; `base-files` is not here (it carries the image's own files).
- The system parts that came with the image are locked to their versions, so "upgrade all" cannot mix in parts of another build.
- OpenWrt's daily store can be switched on as well (`suncomm-appstore daily`): newest apps, at your own risk.
- App list and build script: main branch, `hardware/90-system/config/appstore.list`, `notes/tools/docker/build_appstore.sh`,
  documentation `notes/openwrt-port/APP_STORE.md`.

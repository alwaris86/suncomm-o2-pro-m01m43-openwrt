# Suncomm O2 Pro app store ("frozen feed") + system lock (owner 2026-12-14: "can we get latest working sources?")

**For the owner:** *System → Software* installs apps from **our app store**: apps built from the same sources, on the same
day, as the router's own system. They always fit, also months later. The system parts are **locked**, so "upgrade all"
can no longer mix in parts made for another build. Fresh software comes as a **new tested image** (rolling rebuild),
not as daily upgrades.

## Why
- The image is built from frozen sources (tree `r0-5b38de0`, feeds fixed at the first feeds update). OpenWrt's daily store
  moves every day. On 2026-12-14 it already offered 35 newer system parts, incl. the kernel, procd and libuci.
- Test (emulated image, daily store on): **without the lock** a simulated "upgrade all" replaced 34 parts (procd, libuci …);
  **with the lock**: 0. Single apps still install (nano, luci-app-acme).
- The image's own list also names an OpenWrt `nss` feed that does not exist on downloads.openwrt.org → "Update lists"
  always reported an unavailable repository. It is now always off (those packages are in our app store).

## Parts
| Part | Where |
|---|---|
| App list (one package per line, dependencies come along) | `hardware/90-system/config/appstore.list` |
| Build (after an image build, same tree, volume openwrt-nss) | `bash hardware/build_appstore.sh` → `notes/tools/docker/build_appstore.sh` |
| Build safety | refuses if the app list would change the image (a package removed, a new built-in package, a changed option of an image package, kernel/target/BusyBox/libc options) or the kernel fingerprint; `.config` restored at the end |
| Output | `recon/openwrt_build_main/appstore/<id>/`: every package built from these sources except `base-files` (carries the image's own files) and `kmod-*` (driver store); `packages.adb` signed with the build key (the router trusts it) |
| Store id | `<tree revision>-<hash of the feed commits>`, e.g. `r0-5b38de0-2c56e735`; written into the image as `/etc/suncomm-appstore.id` (openwrt_build_nss.sh) |
| Published | git branch **`app-store`** (orphan, like `driver-store`), one folder per id |
| Router | `/usr/sbin/suncomm-appstore` (`status`, `frozen` = default, `daily`, `apply`); `apply` runs from 99-suncomm-firstboot at the first install and after every update |
| Lock | every package that came with the image is pinned to its exact version in `/etc/apk/world` (not kept over updates, so each new image is locked to its own versions) |
| Daily store (optional) | `suncomm-appstore daily` switches OpenWrt's daily store on as well (newest apps, own risk; the lock stays); choice kept over updates (`/etc/suncomm/appstore.daily`) |

## Rolling rebuild (the plan)
About monthly: newest OpenWrt sources → image build → `build_appstore.sh` → automatic test loop on the router → release
(image + its app store folder + driver store folder). Old folders stay until no router uses them.

## First store: r0-5b38de0-2c56e735 (2026-12-14)
- Built 00:21–01:30 (about 70 min): 95 apps from the list selected, **494 packages, 200 MB, 0 failed**; kernel fingerprint
  unchanged (b3e9469d…); image `.config` restored. Not in these sources: `luci-app-minidlna`, `mtr` (left in the list; they
  come back when the sources have them).
- Published: public repo, branch `app-store`, folder `r0-5b38de0-2c56e735` (largest file containerd 32 MB, under GitHub's 100 MB).
- Live router check (read-only, temporary list in /tmp, removed after): index signature trusted, 621 packages seen;
  `add --simulate` OK for luci-app-acme, nano, htop, luci-app-samba4, adguardhome, luci-app-ddns, tcpdump;
  `upgrade --simulate` with only the app store: **nothing to upgrade**.
- The live image does not have `suncomm-appstore` yet: the store line and the lock arrive with the next image build
  (or a live apply, only with the owner's yes).

## Web page + self-repairing lock (2026-12-14, owner: "proceed with switch, can put in next release too")
- **System → App store** (`view/suncomm/appstore.js`): shows both stores and the lock; one button turns OpenWrt's daily store on
  (with a warning first) or off. Afterwards press "Update lists" on the Software page.
- **Gap found and fixed:** `apk add procd` (what "Install" on the Software page runs) changed nothing but dropped the version of
  that part from `/etc/apk/world`; the next "upgrade all" with the daily store on would then have replaced it. `apply` now writes
  an apk hook (`/etc/apk/commit_hooks.d/suncomm-appstore`, post-commit → `relock`) that puts the lock back after every apk action.
- Only packages that came with the image (`/rom/etc/apk/world`) are locked; apps added by the user stay updatable (before, switching
  locked those too).
- Not covered: someone who asks for another version on purpose on the command line (`apk add procd=<newer>`, `apk add -u procd`).
- PC test: `bash notes/tools/appstore_test/run.sh <image folder>` = 24 tool checks + 10 browser checks (real LuCI of the image in an
  emulated container). Run it for every release.
- In the image since rc1 candidate 2026-12-14b (images_rc1_candidate_20261214b, live since 2026-12-14 13:03; the daily-store choice survived that update).

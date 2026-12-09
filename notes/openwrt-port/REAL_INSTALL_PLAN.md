# Real install plan — Suncomm O2 Pro → OpenWrt (final image with NSS + Tailscale)

Written 2026-12-08 for the owner. Nothing in this plan runs without the owner's "yes" for that step.

## In one paragraph
The router has two firmware slots. **Suncomm stays in its slot, untouched, for ever** (it is the safety net).
OpenWrt lives in the other (spare) slot. A small block of U-Boot settings decides which one starts:
"start OpenWrt; if OpenWrt fails to confirm a good start 3 times in a row, start Suncomm".
This is exactly the state the router is in **right now during check (b)**. So the real install is:
**pass check (b) → keep this state → do 4 small finishing steps.** No new kind of flash write is needed.

## Where we are (2026-12-08)
| Item | State | Evidence |
|---|---|---|
| Final image (NSS + Speed tuning page + Tailscale) in the spare slot | done 13:10, read back OK | recon/checkb1/round.txt |
| U-Boot settings = install block v2 (md5 7fdf7589…) | done 13:10 | same |
| OpenWrt start confirmed (fb_count 0) | 13:17 | recon/checkb1/check_5min.txt |
| Feature check | 45 PASS (IPv6 works end to end) | recon/checkb1/featurecheck_1.txt |
| Check (a) web page | 16/16 PASS | recon/web5/ |
| Check (b) 1–2 h real use + 2–3 power cuts | **in progress (owner)** | recon/checkb1/watch.txt |

## The steps
| # | Step | Who | Changes the router? | Undo |
|---|---|---|---|---|
| 1 | Finish check (b): real phone/laptop Speedtest, 1–2 h normal use, 2–3 power cuts (wait for internet each time) | owner (+ Claude watching) | no | — |
| 2 | **Decision: keep OpenWrt.** If yes, Claude simply does NOT run the usual clean-up (no switch back, settings block stays) | owner | no (it is already installed) | step U1 / U2 below |
| 3 | Change the login password (web page → System → Administration). Tell Claude the moment it is changed (tools log in with it) | owner | yes (OpenWrt settings only) | set it again |
| 4 | Save an OpenWrt settings backup to the PC (`sysupgrade -b`, read-only for flash) | Claude | no | — |
| 5 | Optional: "Start OpenWrt" button inside the Suncomm web page (files in notes/openwrt-port/stock-switch/; installed into Suncomm's settings area the next time Suncomm runs) | owner decides | yes (Suncomm settings area only, not its firmware) | remove the 3 files |
| 6 | Update the project records (CLAUDE.md router state, docs, README badges) and commit | Claude | no | — |

## How to go back (all proven many times)
| | What | How |
|---|---|---|
| U1 | **Use Suncomm again, keep OpenWrt installed** | web page → System → Firmware switch → "Start Suncomm", or `suncomm-switch stock`. Router restarts into Suncomm in ~2 min. Back to OpenWrt: the Suncomm-side button (step 5) or Claude's guarded command. |
| U2 | **Remove OpenWrt completely (router exactly as bought)** | from Suncomm: write the original (all-zero) settings block back (guarded, md5 fcd6bcb5…) — done after every test round so far. The spare slot can stay as it is (unused) or get the stock 1.5.2 copy back (N5). |
| U3 | Router won't start at all (never seen) | unplug/plug 3 times within 5 minutes each → the counter brings Suncomm back. Last resort: UART + TFTP (notes/openwrt-port/RESTORE_STOCK.md). |

## What can go wrong, and what happens then
| Risk | What happens | Your action |
|---|---|---|
| OpenWrt freezes or loses the internet | black box repairs the 5G link twice; 3rd time (or 3 min without internet) → Suncomm starts by itself | none; tell Claude (the black box has the reason) |
| OpenWrt fails to start 3 times | U-Boot starts Suncomm by itself | none |
| Power cut while the settings block is written (only during a switch, ~1 s) | U-Boot finds no valid block → starts Suncomm as from the factory | none |
| **Suncomm firmware update** (Suncomm web page or an automatic update while Suncomm runs) | Suncomm writes its update into the **spare slot = OpenWrt** → OpenWrt is gone (Suncomm still works) | **never update Suncomm while OpenWrt is installed**; ask Claude first |
| Updating OpenWrt later | not via OpenWrt's own "Flash new firmware" page (not tested on this board); Claude uses the same guarded method as today from Suncomm | ask Claude |
| Wi-Fi password / Tailscale key | inside the image files on the PC (private, git-ignored) | never share recon/ image files |

## Known limits (honest list)
- The 5G link, not the router, is now the speed limit (~500 Mbit/s seen at the modem).
- CPU 1296 MHz is the maximum (1392 froze the chip, round oc1).
- Modem firmware update R03: postponed (one-way, separate decision).
- LAN ports 1–2 untested with a cable in this image (no cable at home; switch driver proven in earlier rounds).

## Updating Suncomm while OpenWrt is installed (owner's question 2026-12-08)
- The router has only two slots. A Suncomm update **always** goes into the slot that is not running Suncomm, which is OpenWrt's. So no Suncomm update can keep OpenWrt where it is.
- Safe way (Claude runs it; new procedure, needs a rehearsal first): 1) save the OpenWrt settings backup to the PC; 2) start Suncomm and run its update (new Suncomm lands in OpenWrt's slot; the old Suncomm stays as a spare); 3) put OpenWrt into the *other* slot (where the old Suncomm was) with the same guarded method; 4) restore the settings. Needs a second settings block for "OpenWrt in the other slot" (env variant, QEMU + live rehearsal first).
- Simplest: Suncomm 3.4.2 dates from Nov 2024 and updates are rare; **don't update Suncomm** unless there is a real reason, and ask Claude first.

## Apps and updates in OpenWrt (owner's questions 2026-12-08)
- The web interface is the standard OpenWrt one (LuCI, bootstrap theme) plus our pages: Speed tuning, Firmware switch, modem status, Bandwidth Monitor, SQM, Statistics, Watchcat, Adblock, DNS over HTTPS.
- **System → Software** (luci-app-package-manager, apk) installs/removes apps in the web page.
  - Normal apps (no kernel part) come from downloads.openwrt.org. This image is a SNAPSHOT (tree 413c855, 2026-12-03), so most apps install fine, but a very new app may need newer libraries than the image has.
  - **Drivers (kmod-*) and apps that need them do NOT work yet on the NSS image:** our driver store has kernel 05682bf1 (main image) only; the NSS kernel is b5dfe91a. TODO: CONFIG_ALL_KMODS for the NSS build + new store folder.
- **Firmware updates:** official OpenWrt has no image for this router (and no NSS), so updates come from our builds. "System → Backup / Flash Firmware" (sysupgrade) is NOT yet rehearsed on this board (checklist F7, E12/J3) → do not use it yet; Claude updates with the guarded method. LuCI itself updates with the image.

## Next image: decided items (owner 2026-12-08)
- Tailscale web page: **yes** (luci-app-tailscale-community, in the feed).
- Driver store for the NSS kernel (CONFIG_ALL_KMODS + store folder), version label: recommended, pending.
- Default CPU: owner asked whether Automatic reaches 1296 (yes, measured) - decision pending.
- Build only after check (b) results, so its fixes go into the same build.

# Firmware switch buttons (the owner's request, 2026-12-05)

**For the owner:** after the install, each firmware has a button to start the other one.

| In | Where | Button |
|---|---|---|
| OpenWrt | web page → **System → Firmware switch** | **Start Suncomm…** (asks first) |
| Suncomm | `https://192.168.100.1/cgi-bin/luci`, Suncomm login → **System → Firmware switch** | **Start OpenWrt now** (asks first) |

- The router restarts into the other firmware in about 2 minutes.
- Each firmware keeps its own settings.
- **Automatic safety stays on:** if OpenWrt ever fails to start, 3 starts bring Suncomm back by themselves.

## How it works (install design v2, PROVEN-LIVE 2026-12-01)
- One block of U-Boot settings in NOR `0:APPSBLENV` (`env_install_v2`, md5 7fdf7589…) decides what starts:
  - `fb_fell=yes` → plain `bootipq` = **Suncomm 3.4.2** from slot B;
  - otherwise → OpenWrt from slot A, with the 3-start counter `fb_count`.
- **Neither firmware half is ever written by the buttons.**
- Both directions are the same steps that every dress rehearsal already used (PROVEN-LIVE, DR4–DR9):
  - **OpenWrt → Suncomm:** `/usr/sbin/suncomm-switch stock`.
    - Checks: `0:APPSBLENV` found by name, size 65536, block is an install block.
    - Runs `fw_setenv fb_fell yes`, reads it back, then reboots 5 s later.
    - This is the same `fw_setenv fb_fell yes` the black box and the load test used.
  - **Suncomm → OpenWrt:** `/usr/sbin/suncomm-start-openwrt go`. Checks, in this order:
    1. kernel 4.4.60;
    2. mtd10 = `0:APPSBLENV`, 65536 bytes;
    3. mtd16 = `rootfs_1` at 0x80000;
    4. Suncomm running from mtd17;
    5. stored block md5 7fdf7589…;
    6. slot A holds OpenWrt: volumes `kernel` + `rootfs`, and the kernel sha256 equals the fingerprint recorded at install.

    Then it runs `mtd write` of the block, reads back md5 7fdf7589…, and reboots 5 s later from LuCI.
    This is the same guarded write as every rehearsal (CLAUDE.md rule 5 exception).

## Files
| Side | File | In the image / on the router |
|---|---|---|
| OpenWrt | `final-image/files/usr/sbin/suncomm-switch` | in the final image |
| OpenWrt | `final-image/files/www/luci-static/resources/view/suncomm/switch.js`, `usr/share/luci/menu.d/luci-suncomm-switch.json`, `usr/share/rpcd/acl.d/luci-suncomm-switch.json` | in the final image. The ACL allows only `suncomm-switch status` (read) and `suncomm-switch stock` (write) |
| Suncomm | `stock-switch/usr/sbin/suncomm-start-openwrt`, `stock-switch/usr/lib/lua/luci/controller/suncomm_switch.lua`, `stock-switch/usr/lib/lua/luci/view/suncomm_switch.htm` | **not on the router yet.** Installed with `python notes/tools/install_stock_switch.py --yes` **after the real install and only with the owner's yes** (it adds 5 new files to Suncomm's /overlay; `--remove --yes` takes them out again) |

## Tests (2026-12-05, PC only, PROVEN-OFFLINE)
- **OpenWrt script**, in the built OpenWrt rootfs (arm64 emulation), NOR simulated by a file:
  - zeros block → refuses, nothing written;
  - install block → `next=openwrt` → `stock` → `next=suncomm`;
  - result: CRC valid, **only `fb_fell` changed**, bootcmd unchanged.
- **Suncomm script**, in the Suncomm 3.4.2 rootfs from the backup (armv7 emulation, Suncomm's own BusyBox):
  - with OpenWrt in slot A → switches; the block afterwards = 7fdf7589…;
  - **refuses with nothing written** when:
    - slot A holds Suncomm (`ubi_rootfs`);
    - the kernel fingerprint differs;
    - the stored block is damaged;
    - the partition name is wrong.
  - LuCI controller (Lua) loads; the page template compiles with Suncomm's own `luci.template.parser`.
- **OpenWrt page** (node 24, LuCI stand-ins): reads the status, asks first, and runs `suncomm-switch stock` only after "Start Suncomm now".
- **Suncomm LuCI is reachable** (read-only check over Tailscale): `/cgi-bin/luci` answers with its login page ("SMART_5018", HTTP 403 + login form = normal for this old LuCI).
  - Port 80 redirects to https (`redirect_https=1`), so the address is `https://192.168.100.1/cgi-bin/luci`.
  - Login root / the router password.
- **Not testable before the install:** the real buttons on the real router. Check both directions once, right after the install.

# Suncomm stock web UI — how the front end talks to the back end (study 2026-12-10)

Source: the stock 3.4.2 file system copy on the PC (`recon/stock_3.4.2/sq/`, from the flash backup). Offline study only;
nothing on the router was touched. Goal: know enough to improve the Suncomm web UI later.

## Plain-English summary
The web page you see is a ready-built **Vue.js app** (the same kind of app as many modern websites). It never changes the
router itself. Every button sends a small **JSON message** to one address, `/api`, saying *which part* (`module`, e.g.
`lte`, `wifi`) and *which action* (`api`, e.g. `set_band`). On the router, the web server hands that message to a
**Lua script** (`ledeapi`). The script picks the matching Lua file (`lte.lua`, `wifi.lua`, …), which **saves the
setting** in the router's settings files (UCI, `/etc/config/…`) and then runs a **helper script or service** that
applies it (for example `lte-set.sh band`, or the modem service `ledeat` for AT commands).

The good news for changes: the whole back end is **readable Lua text** (about 9,500 lines), not compiled code.
The front end is compiled (minified JavaScript), so changing existing pages is harder, but adding new pages is easy.

```
Browser (Vue app, /www/index.html + /www/js/*.js)
   │  POST /api   {"sid":…, "version":…, "mid":n, "module":"lte", "api":"set_band", "param":{…}}
   ▼
uhttpd (web server, port 80/443)  ── option ubus_prefix /api  (set by /etc/uci-defaults/00_uhttpd_ubus)
   │  Suncomm-modified plugin /usr/lib/uhttpd_ubus.so → runs:  ledeapi web '<the JSON>'
   ▼
/usr/sbin/ledeapi (Lua)  → lede/dispatch.lua
   │  checks sid/version/mid present → loads /usr/lib/lua/lede/api/<module>.lua → calls function <module>_<api>(param, sid)
   ▼
lede/api/lte.lua: lte_set_band()  → auth.auth(sid) (ubus "session get") → uci set lte.band.* + commit
   │                               → util.fork_exec("lte-set.sh band")  (applies it to the modem)
   ▼
Reply JSON {"errcode":0, "result":{…}, "sid":…, "module":…}  → Vue shows it (errcode 0 = OK)
```

## Front end (browser side)
| Item | Detail |
|---|---|
| Files | `/www/index.html`, `/www/js/app.*.js` + ~60 `chunk-*.js` (webpack), `/www/css`, `/www/static`, `/www/img`; 194 files |
| Framework | Vue 2 + Vuex + vue-i18n + **Ant Design Vue**; axios for requests; title "5G Wireless Data Terminal" |
| API client | module `365c` → `post({module, api, param})` adds `sid` (login token or 30 zeros), `version`, `mid` (counter) and POSTs to **`/api`**; module `b775` = axios with `baseURL: location.origin`, header `token: <sid>` |
| Answer handling | `errcode` 0 or 200 = OK → `result` is returned; 40001 / -1006 = session expired → logout; -2000 = wrong password |
| Login | `{module:"login", api:"login", param:{username, password: base64(password)}}` → reply `sid` saved in the browser's `sessionStorage` (`__token`, `__user`) |
| Uploads | firmware file → multipart POST to `/cgi-bin/lede-cgi` (main) or `/cgi-bin/lede-subcgi` (satellite) with `sessionid`, then `{module:"upgrade", api:"upgrade"}` |
| Size of the API | **101** module/api pairs used by the pages; most in `lte` (34), `system` (17), `guide` (13), `wifi` (11), `lan` (7) |

Modules used by the pages: lte, system, guide (setup wizard), wifi, lan, vpn, pforward (port forwarding), ntraffic,
login, ledemqtt, ipv6, upgrade, parent (parental control), zerotier, wan, upnp, ttl, time, snmp, qos, myddns,
fireware (firewall), easycwmp (TR-069), dmz, dhcps, dashboard, clone (MAC clone), topo, admin.

## Back end (router side)
| Item | Detail |
|---|---|
| Web server | uhttpd, HTTP 80 → redirects to HTTPS 443 (self-signed cert); max 3 requests / 10 connections at once; second instance on **8080** serving `/tmp/sfirmware` (firmware download for satellites) |
| `/api` bridge | `uhttpd.main.ubus_prefix=/api`; Suncomm's `uhttpd_ubus.so` contains `ledeapi web failed execl` → it starts `/usr/sbin/ledeapi web '<json>'` **once per request** (a new Lua process each time — this is why the UI feels slow) |
| Entry | `/usr/sbin/ledeapi` (Lua, 60 lines): modes `web` (browser), `p2p` (phone app on the LAN, answer via ubus `p2p api_reply`), `mqtt` |
| Dispatcher | `/usr/lib/lua/lede/dispatch.lua` (114 lines): needs `sid`, `version`, `mid`, `module`, `api`; file must exist `/usr/lib/lua/lede/api/<module>.lua`; function name `<module>_<api>` |
| Login check | `/usr/lib/lua/lede/auth.lua`: `ubus call session get {ubus_rpc_session: sid}` (rpcd sessions); all-zeros sid = not logged in; **`uhttpd.main.no_ubusauth=1` switches the check off** |
| API files | `/usr/lib/lua/lede/api/*.lua`, 32 files, 9,475 lines: biggest `wifi.lua` 1,347, `lte.lua` 1,113, `wan.lua` 738, `ipv6.lua` 722 |
| How they change things | mostly UCI: 523× `uci set`, 408× `get`, 92× `commit`; then helpers: `util.call/exec/fork_exec` (shell), `ubus` calls (`ledeat send` = AT command to the modem, `session`, `ledemqtt`), a few `io.popen`/`os.execute` |
| Helpers | `/usr/sbin/lte-set.sh` (applies band/mode/APN …), `ledeat` (modem AT service, ubus object `ledeat`), `ledetools`, `ledeinfo`, `ledeboard`, `ledenat6`, `lte-traffic-clear` |
| Error codes | `/usr/lib/lua/lede/errcode.lua` (`LEDE_ERRCODE_*`) |

Example — 5G band setting (`lte.lua`):
- `lte_get_band` reads `lte.band.mode`, `lte_band`, `nr5g_band` (or the `def_*` defaults) from `/etc/config/lte`.
- `lte_set_band` saves `lte_band` / `nr5g_band`, commits, then runs `lte-set.sh band` in the background.
- `lte_at_cmd` sends any AT command: `ubus call ledeat send {"cmd": …}` → answer shown in the page (the hidden AT console).

## Things to know (observations, not changes)
- Every request starts a new Lua process → slow under load; max 3 parallel requests.
- Login password is sent base64-encoded (not hashed) — protected only by HTTPS (self-signed).
- The `mqtt` path in the dispatcher skips the login check for topics with `control` in part 4. In 3.4.2 the MQTT
  stack (ledemqtt/mosquitto) is **removed** (it existed in 1.5.2, see findings.md "mesh-management MQTT stack"), so this
  path has no caller in our current firmware.
- The `p2p` path is a LAN phone-app login (findings.md: no vendor cloud phone-home found).

## How the Suncomm web UI could be improved (options, nothing done)
Ordered from easiest/safest:
1. **New back-end action, no page change:** drop a new file `/usr/lib/lua/lede/api/<name>.lua` with functions
   `<name>_<action>(form, sid)` that call `auth.auth(sid)` first, like the existing ones. The dispatcher finds it
   automatically. Test with `curl -k https://192.168.100.1/api -d '{"sid":"<token>","version":"…","mid":1,"module":"<name>","api":"<action>","param":{}}'`.
2. **New page:** a plain HTML/JS file in `/www/` (e.g. `/www/ext/signal.html`) on the same address. It can reuse the
   login token from `sessionStorage.__token` and call `/api` like the Vue app does — no need to rebuild the Vue app.
   Good for: live signal page, band-lock page, AT console with presets, cell info, data usage graph.
3. **Link it into the menu:** the menu is inside the compiled Vue bundle; simplest is a small extra `<script>` in
   `/www/index.html` that adds a link/button. Editing the minified chunks directly is possible but fragile.
4. **Faster API:** replace the per-request `ledeapi` start with a resident handler (uhttpd Lua handler or rpcd plugin) —
   bigger change, only if speed matters.

Where changes would live: the Suncomm root file system is read-only squashfs with a writable overlay (`/overlay`), so new
files survive a restart but are **lost after a Suncomm firmware upgrade / factory reset**. Keep the files in this repo and
a small install script, like the Tailscale autostart.

Safety: changing the Suncomm UI is a change on the router → needs the owner's OK per change (CLAUDE.md rule 2). Our
OpenWrt build already has its own LuCI pages (e.g. the Hardware page), which is the long-term place for new features.

## AT command flow, stock vs. OpenWrt (checked 2026-12-11)
Evidence: stock file system copy `recon/stock_3.4.2/sq` (PROVEN-OFFLINE) + live checks on the router running stock 3.4.2
on 2026-12-11 (PROVEN-LIVE: open files of `ledeat`/`lmonitor`, `/dev/mhi_DUN`, `/dev/ttyUSB2`, `uci get lte.main.atdev`).

### Stock Suncomm: "AT Cmd" page → modem
1. **Browser** (`www/js/chunk-40a822f5.js`): `POST http://192.168.100.1/api` with
   `{sid, ..., module:"lte", api:"at_cmd", param:{cmd:"<typed text>"}}`.
2. **Web server → Lua**: Suncomm's modified `uhttpd` ubus plugin (`ubus_prefix=/api`) runs
   `/usr/sbin/ledeapi web '<json>'`. `ledeapi` is a **Lua script** (not a binary); it loads `lede/dispatch.lua`, which calls
   `/usr/lib/lua/lede/api/lte.lua` → `lte_at_cmd()` (line 861).
3. **Login check + hand-over**: `lte_at_cmd()` checks the session (`g_auth.auth(sid)`), then passes `form.cmd` on with
   **no filtering**: `ubus_r:call("ledeat", "send", {cmd = form.cmd})`. It returns `data.result` (the page shows it as `atResult`).
   The browser never calls ubus itself: the path is `/api` → `ledeapi` → Lua (login check) → ubus.
4. **Modem**: Suncomm's closed daemon `ledeat` writes the command to **`/dev/mhi_DUN`** (AT channel over PCIe/MHI;
   `/etc/config/lte`: `option atdev '/dev/mhi_DUN'`) and returns the answer.
   - ASSUMED / not proven: how `ledeat` combines a `send` with its own polling (closed binary, not disassembled).
   - `/dev/ttyUSB2` (USB AT port) is **not** opened by `ledeat` or `lmonitor` (live fd check), so `o2 at` can use it at the
     same time without fighting over a port. Both are doors into the **same modem**: settings changed through one apply everywhere.
   - `/dev/wwan0at0` does not exist on stock (that name comes from the newer kernel's wwan driver in our OpenWrt build).

### Our OpenWrt build (updated 2026-12-12: final image with P7 + Modem pages)
- **Modem control**: ModemManager 1.24 (`mmcli`) with the mainline MHI + wwan drivers (PCI-ID patch 952). ModemManager
  holds the PCIe AT port `/dev/wwan0at0`; `mmcli --command` (raw AT) is refused unless ModemManager runs with `--debug`.
  Direct writes to that port get no answer while ModemManager owns it (tested live 2026-12-11).
- **Free AT port (P7, PROVEN-LIVE 2026-12-11 round p8a):** the image now switches on the modem's USB link in USB 2.0-only
  mode (3 DTS lines, `hardware/08-modem-5g/dts/modem-5g.dtsi`). The modem shows `/dev/ttyUSB0`–`ttyUSB3` next to the PCIe
  link; `ttyUSB2` is the AT port, exactly like stock. `qmi_wwan` is kept from loading (empty `/etc/modules.d/usb-net-qmi-wwan`),
  so `wwan0` stays the PCIe data link, and a rule tells ModemManager to ignore the USB side (`mmcli -L` shows one modem).
  BusyBox `microcom` + `stty` were added. Evidence: `recon/p8a/extra_before.txt`, `notes/openwrt-port/P7_USB_AT_PORT_PLAN.md`.
- **Web UI**: standard LuCI plus our pages:
  - Status box `15_suncomm_modem.js` (read-only; ACL allows only `mmcli -m any -J` and `--signal-get -J`).
  - `luci-proto-modemmanager`: APN, PIN, allowed modes through ModemManager.
  - **Modem menu (new, `hardware/12-luci-modem-diag`)**: 5G info, Band lock, Cell lock, SMS, TTL, AT console. Details below.

#### Final image (2026-12-12)
- File: `recon/openwrt_build_main/images_nss_public/openwrt-qualcommax-ipq50xx-suncomm_o2-squashfs-sysupgrade.bin`,
  built 2026-12-12 04:01, 30,822,656 bytes, sha256 begins `222cfe659fa2ef1e`. Image check: all Modem menu files present,
  plugin executable, `microcom`/`stty`/`flock`/`jshn` included (`recon/p8e/verify.txt`).
- Router test **round p8e** (2026-12-12 04:02–04:14, guarded spare-slot method, router back on stock afterwards) — PROVEN-LIVE:
  | Page | What was proven on the real modem |
  |---|---|
  | 5G info | live 5G SA values (band n78 + n28 carrier aggregation, RSRP/RSRQ/SINR, PCI, ARFCN, bandwidth, temperatures); parser checked against the real replies |
  | Band lock | reads current + supported bands (LTE 31 bands, 5G SA n28/n78; NSA group empty on this modem) |
  | Cell lock | reads lock state (no lock set) |
  | SMS | list works |
  | TTL | reads on/64, active in the firewall; saving the same value works |
  | AT console | commands answered; two at once handled in turn; bad input and the IMEI-write command refused |
  | All pages | served over HTTPS; menu Modem → 5G info, Band lock, Cell lock, SMS, TTL, AT console |
- Display fixes in this image (from the real replies seen in round p8d): 5G bandwidth shown in MHz, missing temperature
  sensors (0 °C) hidden, empty NSA band group shows a note instead of a box "n0".
- **Not yet tested on the router** (changes the modem; kept for when the owner is home): applying a band lock and
  "Restore original", applying a cell lock (and its 3-minute auto-unlock), sending and deleting an SMS.

#### Modem menu: browser → modem (how it works)
1. **Browser**: LuCI JavaScript view (`/www/luci-static/resources/view/suncomm/modem_*.js`, AT console
   `view/status/modem_diag.js`) calls `ubus` over LuCI's normal JSON-RPC (`/ubus`, logged-in session).
2. **Permission check**: rpcd checks the session against `/usr/share/rpcd/acl.d/luci-app-modem-diag.json`.
   Reading (info, status, bands_get, cell_get, sms_list, ttl_get) and changing (exec, bands_set/restore, cell_set/clear,
   sms_send/delete, ttl_set) are separate rights; only the admin login has both.
3. **Back end**: rpcd runs the shell plugin `/usr/libexec/rpcd/modem-diag` (OpenWrt `jshn` for JSON).
   - AT pages → `ttyUSB2` via `microcom`, one command at a time (`flock` lock; BusyBox `flock` has no wait option,
     so the plugin retries for 5 s — bug found and fixed in round p8a/p8b).
   - SMS → ModemManager (`mmcli --messaging-*`), so ModemManager keeps owning the PCIe side.
   - TTL → rewrites `/etc/nftables.d/10-suncomm-ttl.nft` and reloads the firewall (`fw4`); on a failed reload the old file is put back.
4. **Input checks** (unlike stock, which passes the typed text on unfiltered): AT text must start with `AT`, no shell
   characters, no line breaks, max 256 characters; the IMEI-write command is refused. Band lists must be numbers the modem
   supports; cell-lock values must be numbers; SMS numbers digits only; TTL 1–255.
5. **Safety nets**: band lock saves the original setting on the first change ("Restore original"); a cell lock is removed
   automatically if there is no internet 3 minutes later; a modem reset (`AT+CFUN=1,1`) asks for confirmation and runs
   after the reply is sent.

| | Stock Suncomm | Our OpenWrt build |
|---|---|---|
| Web front end | Vue.js app → `/api` → `ledeapi` (Lua) → `lede/api/*.lua` | LuCI → `/ubus` → rpcd → shell plugin `modem-diag` |
| Modem daemon | `ledeat` (closed) + `lmonitor` watchdog | ModemManager (upstream) |
| AT port used by the daemon | `/dev/mhi_DUN` (PCIe) | `/dev/wwan0at0` (PCIe, wwan driver) |
| Free AT port for you | `/dev/ttyUSB2` (USB) | `/dev/ttyUSB2` (USB, P7) |
| Raw AT from the web UI | yes, AT Cmd page (login only, no filter) | yes, Modem → AT console (login + admin, filtered, IMEI write refused) |
| 5G info / Band lock / Cell lock / SMS / TTL pages | yes | yes, Modem menu (final image 2026-12-12; proven on the router in rounds p8d/p8e: live values, band/cell reads, SMS list, TTL; applying band/cell lock and SMS send still to test with the owner) |
| Toolkit | `o2 at` → `/dev/ttyUSB2` via microcom | `o2 at` → `mmcli --command` (after `--setup debug`); could now use `ttyUSB2` like stock |

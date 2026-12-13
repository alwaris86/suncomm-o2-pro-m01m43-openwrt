# New PC handoff (written 2026-12-12 on the old PC)

For the Claude session on the **new PC**: read this first, then `CLAUDE.md`, `CLAUDE.local.md`, `notes/AUTOPILOT.md` (Log, last lines) and `notes/unfinished_jobs.md` (last lines).
The owner moved the whole project folder from the old PC (Windows 11, i3 2 cores, 7.7 GB RAM, project on an HDD), which was too slow for builds.

## 1. Setup on the new PC (do these with the owner, one step at a time)
1. **Folder location: keep `F:\p-suncomm`.** 18 tracked files and many recon scripts use `F:\p-suncomm` / `/f/p-suncomm`. If the new PC has no F: drive, give the project disk the letter F (Disk Management → Change drive letter), or make `F:` point at the folder with `subst F: D:\` (and add it to start-up). Only change paths in scripts as a last resort.
   **How it was moved:** Windows copy tools (TeraCopy, even as admin) cannot copy the ~2,000 Linux symlinks inside the unpacked router filesystems in `recon/`. So the whole folder was packed on the old PC (Git Bash, 2026-12-12) into one file `F:\p-suncomm_move.tar`: 6,785,597,440 bytes, 63,564 entries (1,996 symlinks), sha256 `ded3d98e5960c8b76e35dc911ee521b1f3bf7dd2bc04da291f429aa8409c9f84` (also in `p-suncomm_move.tar.sha256` next to it).
   Unpack on the new PC (after installing Git for Windows), in Git Bash: `cd /f && sha256sum p-suncomm_move.tar` (must match) then `tar -xf p-suncomm_move.tar` → `F:\p-suncomm`. Check: `find p-suncomm | wc -l` = 63564. Some symlinks may be unpacked as copies or skipped on Windows; they are only inside unpacked firmware evidence folders (re-creatable from the backups), so that is fine. Keep the .tar until the new PC passes section 2.
2. **Check the copy is complete** (the private `recon/` folder alone is ~5.9 GB on the old PC; compare its size after copying):
   - `git status`: should only show the usual local changes.
   - The private folders that are not in git must exist: `recon/` (incl. flash backups, `recon/claude_memory_backup/`), `photos/`, `rm520n/`, `build/`, `dist/`.
   - The private files must exist: `suncomm_settings.json`, `CLAUDE.local.md`, `M01M43-3.4.2-241121-162157-sysupgrade.bin`.
   - Old-PC `Downloads/suncomm_recon_*` folders: copy them too if they exist (never delete them; CLAUDE.md rule 3).
3. **Install:**
   - **Python 3**, then `pip install --user "paramiko<4"` (paramiko 4 cannot talk to the router's dropbear).
   - **Git** for Windows (includes Git Bash; the tools use it).
   - **Docker Desktop** (WSL2 engine).
   - **Node.js** (used for the LuCI page tests).
   - **VS Code** + Claude Code.
   - **Tailscale**: log in, and keep `--accept-routes=false` (otherwise Windows sends the home LAN through the tunnel).
4. **Restore Claude's memory:**
   - The memory lives in the user profile, not in the project. Copy `recon/claude_memory_backup/*.md` into the new memory folder: `C:\Users\<user>\.claude\projects\<project-id>\memory\`.
   - The folder name comes from the project path. For `F:\p-suncomm` it is `f--p-suncomm`.
   - Start one Claude session in the folder first so the folder exists.
5. **Git identity:** the same `git config user.name/user.email` as before. The owner pushes to GitHub herself. `set_github_token.bat` is private: never print its contents.
6. **Docker:**
   - The build folder is a Docker *volume* (`openwrt-nss`, ~30 GB). It is **not** copied; the first build recreates it (`PUBLIC=1 bash hardware/build_nss.sh`).
   - With more CPU cores and RAM, raise the build parallelism in `notes/tools/docker/openwrt_build_nss.sh` (it uses `make -j2` because the old PC had 7.7 GB).
   - Give Docker Desktop ≥ 12 GB RAM (Settings → Resources, or `.wslconfig`).
   - **Done on the new PC (2026-12-12):** build image made (`docker build -t suncomm-openwrt-build -f notes/tools/docker/Dockerfile.openwrt-build notes/tools/docker`); the new empty volume is root-owned, so the first build failed with `could not create work tree dir 'openwrt': Permission denied` → fix once: `MSYS_NO_PATHCONV=1 docker run --rm -u root -v openwrt-nss:/work suncomm-openwrt-build chown builder:builder /work`. Build parallelism is now `-j${JOBS:-$(nproc)}` (8 Docker CPUs on the new PC).
   - New PC: Python 3.13 + paramiko 3.5.1, Node 26.15, Tailscale 1.106.4 via winget; `accept-routes=false` set; user env `SUNCOMM_VIA=auto` (the PC sits on the home Wi-Fi 192.168.0.x, so the router is reached over Tailscale).

## 2. Checks that the new PC works (all read-only)
| Check | Command | Expected |
|---|---|---|
| Router reachable | `python suncomm_run.py "cat /proc/device-tree/model; echo; uptime"` | model + uptime (router is on stock Suncomm) |
| Via Tailscale (away from home) | `SUNCOMM_VIA=ts python suncomm_run.py "uptime"` | same |
| Toolkit | `toolkit\o2.cmd system` | system report |
| Docker | `docker run --rm hello-world` | "Hello from Docker" |
| Node | `node --version` | any recent version |
| First build (long, run in background) | `PUBLIC=1 bash hardware/build_nss.sh` | log ends `NSS BUILD OK` (`recon/openwrt_build_main/build_nss.log`) |

### New-PC pitfalls found 2026-12-12 (round p9a)
- **Python not on the Git Bash PATH** (`python` = Microsoft Store alias). Scripts that call python from bash need
  `export PATH="$HOME/AppData/Local/Programs/Python/Python313:$HOME/AppData/Local/Programs/Python/Python313/Scripts:$PATH"`.
- **Windows sets `PUBLIC=C:\Users\Public`**, so every `bash hardware/build_nss.sh` came out as a *public* image (no
  Tailscale key → router unreachable on OpenWrt over Tailscale). Fixed in `hardware/build_nss.sh`: only `PUBLIC=1` counts.
- **Private build: run `python notes/tools/make_firstboot.py` first.** The private set `recon/firstboot/files/` is a
  snapshot; in a private build it replaces the template, so an old snapshot leaves out newer files (the Modem pages
  were missing). The script refreshes it and keeps the Tailscale state.
- **PC off the router LAN:** rounds run over Tailscale only with a *private* image; in the round copy set
  `owrt()` to `SUNCOMM_VIA=ts` (see `recon/p9a/auto_round.sh`). No PC load test then (the owner gives phone speed numbers).

## 3. Where the project stands (2026-12-12)
- **Router:** on **stock Suncomm** firmware. Boot settings (mtd10 APPSBLENV) = zeros (md5 fcd6bcb5…, read-back 04:13:31). The spare slot holds the last test image.
  - The owner-approved test method is unchanged: `notes/tools/auto_round.sh`, always run from a copy in `recon/<name>/`. Example: `recon/p8e/chain.sh`.
- **Final image:** built 2026-12-12 04:01 (sha256 starts `222cfe65…`), proven in router round **p8e**. It is in `recon/openwrt_build_main/images_nss_public/`.
  - Includes the free AT port ttyUSB2 (P7) and the LuCI **Modem** menu: 5G info, Band lock, Cell lock, SMS, TTL, AT console. Details are in `notes/suncomm_webui.md` and `notes/openwrt-port/P7_USB_AT_PORT_PLAN.md`.
  - Kernel fingerprint `c782ae40…`; it has a driver-store folder.
- **Round p9a (2026-12-12 22:30–23:18, over Tailscale): PASS** — private image with `11b9991` + Bands & mode + APN; phase 0 measured (notes/findings.md). Router back on stock, env zeros.
- **Next work, in order:**
  1. **Rebuild** with `11b9991` and run a router round. Add the "phase 0" measurements (`df /overlay`, VmRSS of tailscaled/dnsmasq/ModemManager, MemAvailable after 30 min) to the round's extra checks.
  2. **Power-user features**: plan in `notes/openwrt-port/POWERUSER_PLAN.md` §5–§7. The owner chose: build everything into the image; keys and accounts as **placeholders** (DDNS `CHANGE_ME` and disabled; SMS forwarding off with empty fields); no alerts; adblock lists next time; guest Wi-Fi undecided. Phase 1 = Tailscale memory cap + zram; then phase 2 and phase 3.
  3. **With the owner at home:** test applying a band lock + restore, a cell lock + the 3-minute auto-unlock, and sending and deleting an SMS. Also the open reminders in memory (Wi-Fi client test, T21 freeze run).
- **Hardware still to buy** (memory reminder): a switchable 1.8/3.3 V UART adapter, a USB-Ethernet adapter (if the new PC has no Ethernet port) and a multimeter.

## 4. Rules that matter most (full list in CLAUDE.md)
- Explain simply, one step at a time; English only.
- No flash writes except the owner-approved guarded spare-slot method and the guarded mtd10 env write with zeros restore. Never write any other NOR partition. Treat ART (mtd13) and ledeinfo (mtd14) as critical.
- Never print passwords, keys, IMEI or ICCID. Private data stays in `recon/`, never in git. The owner pushes herself.
- Run at most one heavy Docker job at a time (the new PC can raise `-j`, but keep one build at a time).

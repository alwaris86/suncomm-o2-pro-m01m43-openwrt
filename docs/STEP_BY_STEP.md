# Step-by-step guide (no coding needed)

This guide is for **router owners who are not programmers**. Every step says what to click, what you should see,
and what to do if you see something else. Take your time; nothing here is a race.

> [!IMPORTANT]
> **Where the project stands:** Parts 1–4 (preparing, connecting, checking and backing up) work **today** and change
> nothing on your router. Part 5 (installing OpenWrt) arrives with the **first release**; until then, stop after Part 4.
> Backing up now is still worth it: you keep a copy of your router exactly as it came from the factory.

**Contents:** [What you need](#what-you-need) · [Part 1 Prepare the PC](#part-1--prepare-the-pc-15-minutes-once) ·
[Part 2 Connect](#part-2--connect-to-the-router-2-minutes) · [Part 3 Check](#part-3--check-the-router-5-minutes) ·
[Part 4 Back up](#part-4--make-a-full-backup-2030-minutes) · [Part 5 Install](#part-5--install-openwrt-first-release) ·
[Part 6 First start](#part-6--first-start-10-minutes) · [Part 7 Switch back](#part-7--switching-between-openwrt-and-suncomm) ·
[Problems](#if-something-goes-wrong) · [Words](#words-used-in-this-guide)

---

## What you need

| | Item | Notes |
|---|---|---|
| 📡 | **Suncomm O2 Pro, model code M01M43** | The code is not on the label. Part 3 below reads it from the router for you ("Device name: M01M43"). Any other code: **stop there**. |
| 💻 | **A PC or laptop with Wi-Fi** | Windows 10/11 is the tested system. Mac/Linux: see the box in Part 1. |
| 🔑 | **The router's admin password** | The password you use on the Suncomm web page (`http://192.168.100.1`). |
| 💾 | **A USB stick (1 GB or more)** and a cloud folder (Google Drive, OneDrive…) | For the two copies of your backup. |
| ⏱️ | **About 1 hour**, mains power that won't be switched off | |

**Programs you will use** (all free):

| Program | What it is for | Where to get it |
|---|---|---|
| **Python 3** | Runs this project's tools | [python.org/downloads](https://www.python.org/downloads/) |
| **Your web browser** | Opens the router's web page and this project | already on your PC |
| **File Explorer** | Unpacks the project and finds your backup | already on Windows |

You do **not** need: a soldering iron, cables, a serial adapter, Linux, or any programming.

---

## Part 1 — Prepare the PC (15 minutes, once)

### 1.1 Install Python
1. Open [python.org/downloads](https://www.python.org/downloads/) and click the yellow **Download Python 3.x** button.
2. Open the downloaded file.
3. ⚠️ On the first screen, **tick "Add python.exe to PATH"** at the bottom. This is the most common mistake.
4. Click **Install Now**, wait, then **Close**.

### 1.2 Download this project
1. Open the project page: **https://github.com/alwaris86/suncomm-o2-pro-m01m43-openwrt**
2. Click the green **`<> Code`** button → **Download ZIP**.
3. Open your *Downloads* folder, right-click the ZIP → **Extract All…** → choose `C:\suncomm` → **Extract**.
4. You now have a folder such as `C:\suncomm\suncomm-o2-pro-m01m43-openwrt-main` with files like `setup_settings.bat`.

> **Mac or Linux?** Install Python 3, open *Terminal*, go to the project folder (`cd` + drag the folder into the window),
> then type the commands shown under each step marked "Mac/Linux".

---

## Part 2 — Connect to the router (2 minutes)

1. Connect the PC to **the Suncomm router's Wi-Fi** (the name and password on the router label, unless you changed them).
2. Check: open the browser and go to `http://192.168.100.1`. The Suncomm login page should appear.
   - No page? Your PC is on another Wi-Fi, or your router uses another address. Fix that first.

---

## Part 3 — Check the router (5 minutes)

1. In the project folder, **double-click `setup_settings.bat`**.
   - Windows may say *"Windows protected your PC"*: click **More info → Run anyway** (the file is plain text; you can open it in Notepad to read it first).
2. A black window opens and asks a few questions. Press **Enter** to accept the suggested values
   (`192.168.100.1`, user `root`). When it asks for the **password**, type the router's admin password and press Enter.
   Nothing appears while you type: that is normal.
3. The tool then tests the connection. **Success looks like this:**
   ```
   Testing connection to the router...
   Device name: M01M43
   Board: Qualcomm Technologies, Inc. IPQ5018/AP-MP03.5-C1
    12:00:00 up 3 days, ...
   ```
   - You see **`M01M43`** and **`IPQ5018/AP-MP03.5-C1`** → ✅ correct router, go on.
   - A different device name or board, or an error → **stop** and look at [If something goes wrong](#if-something-goes-wrong).
   - Also in the Suncomm web page: the firmware files for this router are named `M01M43-<version>…`, so the version or
     upgrade page shows that code too.
4. Press any key to close the window.

The password is saved only on your PC, in `suncomm_settings.json` in this folder. Never share that file.

*Mac/Linux:* `python3 -m pip install --user "paramiko<4"` then `python3 suncomm_config.py`.

---

## Part 4 — Make a full backup (20–30 minutes)

The backup copies the router's two memory chips to your PC. It **only reads**; nothing on the router is changed.

1. Double-click **`suncomm_openwrt_recon_run.bat`**.
2. When it asks *"Choose [3]"*, press **Enter** (3 = information + full backup).
3. Wait. It shows each part as it copies it, then checks each one. **Don't close the window and don't let the PC sleep.**
4. At the end it says where it saved everything: a folder `recon\suncomm_recon_<date>_<time>` and a **`.zip`** file next to it.
5. **Make two copies of that `.zip`:** one on the USB stick, one in your cloud folder.

> [!CAUTION]
> The backup contains your router's identity (MAC addresses, keys, Wi-Fi settings). **Keep it private: never post it
> online or attach it to an issue.** It is the only way to rebuild your router exactly as it was.

*Mac/Linux:* `python3 suncomm_openwrt_recon.py --mode 3`

✅ **You can stop here until the first release.** Your router is unchanged.

---

## Part 5 — Install OpenWrt (first release)

> [!NOTE]
> The installer is in this project (`install_openwrt.bat`); the OpenWrt files come with the first release candidate.
> Watch the project (**Watch → Custom → Releases**) to get an email when it is out.

1. From the release page, download **all three** files `…-factory.ubi`, `…-sysupgrade.bin` and `SHA256SUMS`
   into a folder named **`firmware`** inside the project folder.
2. Connect the PC to the router's Wi-Fi (Part 2). Keep the PC plugged in and awake.
3. Double-click **`install_openwrt.bat`** and press **Enter** (= *1, check only*). It changes nothing and tells you if
   everything is ready, or exactly why not.
4. If it says *"CHECK ONLY: everything is ready"*, double-click it again, choose **2**, read what it will do, then type
   **`INSTALL`** and press Enter.

| Step | What happens | What you do |
|---|---|---|
| 1 | Checks the download (SHA256SUMS), the model, the Suncomm version (3.4.2), the boot loader, the spare slot, and that **your backup exists and belongs to this router** | nothing |
| 2 | Copies OpenWrt to the router and checks it is complete | nothing |
| 3 | Writes OpenWrt into the **spare slot only**, reads it back and compares | wait ~3 min, **don't unplug** |
| 4 | Writes the start-up setting ("start OpenWrt; after 3 failed starts, start Suncomm") and reads it back | nothing |
| 5 | Restarts the router and waits until OpenWrt confirms a good start | wait ~3–5 min |

Your Suncomm firmware stays untouched in the other slot during all of this. If any check or read-back fails, the
installer stops **before** the start-up setting is written, so the router simply keeps starting Suncomm.
Each run leaves a log `install_log_<date>.txt` in the project folder (attach it if you open an issue).

**Installing again and keeping your OpenWrt settings** (for example after going back to Suncomm): first save a settings
backup in OpenWrt (*System → Backup / Flash Firmware → Generate archive*), then choose **4** and drag that file into the window.
It is restored at the first start, the same way OpenWrt's own update keeps settings.

> [!IMPORTANT]
> The installer only accepts the setup it was tested on: Suncomm **3.4.2** running from its second slot, with the
> original boot loader. Anything else, it refuses and changes nothing. Please open an issue with the log then.

---

## Part 6 — First start (10 minutes)

1. Wait about **3 minutes** after the restart. The Wi-Fi comes back with **the same name and password as on Suncomm**
   (OpenWrt copies them from the Suncomm half at first start, without changing Suncomm).
   If Suncomm never had a saved Wi-Fi setting, use the setup network: name **`Suncomm-O2-OpenWrt`**, password
   **`suncomm-o2-setup`**, and change it in *Network → Wireless* after logging in.
   5 GHz may take 1–2 minutes longer (a radar check that the law requires).
2. Open **`https://192.168.100.1`** (with **s**).
   Your browser warns *"Your connection is not private"*. That is normal for a home router (it signs its own certificate):
   click **Advanced → Continue to 192.168.100.1**.
3. Log in: user **`root`**, password **`admin`**.
4. **Change the password now:** *System → Administration → Router Password* → type a new one twice → **Save**.
5. Check the internet: open any website. The first connection after a start can take about a minute.
6. Set your country: *Network → Wireless → Edit* (each radio) → *Advanced Settings → Country Code* → yours → **Save & Apply**.
7. Mobile data settings: *Network → Interfaces → wwan → Edit* → **APN** of your provider → **Save & Apply**.
8. Keep a settings backup: *System → Backup / Flash Firmware → Generate archive*. Store it with your flash backup.

**Where to find things in the OpenWrt web page:**

| You want to… | Go to |
|---|---|
| See signal, speed, connected devices | *Status → Overview* |
| See 5G signal details | *Status → Overview* (5G modem box) or *Network → Cellular* |
| Change Wi-Fi name/password | *Network → Wireless → Edit* |
| Install or remove apps | *System → Software* → **Update lists…** → search → **Install** |
| Block ads | *Services → Adblock* |
| Remote access from anywhere | *Services → Tailscale* |
| Make the CPU faster or slower | *Network → Speed tuning* |
| Go back to Suncomm | *System → Firmware switch* |

---

## Part 7 — Switching between OpenWrt and Suncomm

| From | To | How |
|---|---|---|
| OpenWrt | Suncomm | *System → Firmware switch* → **Start Suncomm**. Back in ~2 minutes with Suncomm's usual settings. |
| Suncomm | OpenWrt | Comes with the first release (a "Start OpenWrt" button on the Suncomm page). |
| OpenWrt won't start | Suncomm | Nothing to do: after 3 failed starts Suncomm starts by itself. |
| Router seems stuck | Suncomm | Unplug the power, wait 10 s, plug in. Repeat 3 times, each within 5 minutes. |
| OpenWrt or Suncomm | Suncomm, **for good** (as bought) | `install_openwrt.bat` → **3** (Uninstall) → type `UNINSTALL`. It switches to Suncomm if needed, then writes back the start-up settings from **your backup**. OpenWrt stays unused in the spare slot. |

> [!WARNING]
> **Never install a Suncomm firmware update while OpenWrt is installed.** Suncomm puts its update into the spare slot,
> which is where OpenWrt lives, and OpenWrt would be erased. Ask in the project's issues first.

### Updating the Suncomm firmware (when Suncomm releases a new version)

Updating Suncomm is allowed, but **OpenWrt is removed by it**, and putting OpenWrt back afterwards needs a newer installer.

| Step | What | Why |
|---|---|---|
| 1 | **Read the project's issues/releases first** | Someone should check the new Suncomm version: a new version could change the boot loader or close the access the installer uses |
| 2 | Make a fresh **backup** (Part 4) after switching to Suncomm | Keeps a copy of the new state too |
| 3 | Remove OpenWrt's start-up setting (`install_openwrt.bat` → **3**, Uninstall) | So the router starts the new Suncomm cleanly |
| 4 | Update Suncomm in its own web page | The new Suncomm goes into OpenWrt's old slot; the old Suncomm stays as a spare |
| 5 | Install OpenWrt again **into the other slot** | Supported by a later installer version (needs testing first); until then, stay on Suncomm |

---

## If something goes wrong

| What you see | What it means | What to do |
|---|---|---|
| `'python' is not recognized` | Python is missing or "Add to PATH" was not ticked | Install Python again and tick **Add python.exe to PATH** |
| `Authentication failed` | Wrong password | Run `setup_settings.bat` again and retype it |
| `timed out` / `No route to host` | The PC is not on the router's Wi-Fi | Connect to the router's Wi-Fi (Part 2) |
| `Incompatible ssh peer` / host key error | A too-new SSH library | In the black window: `python -m pip install --user "paramiko<4"` |
| The device name is not `M01M43` or the board is not `IPQ5018/AP-MP03.5-C1` | Not the right router | **Stop.** This project is not for it |
| The backup stops halfway | Wi-Fi dropped or the PC slept | Run it again; it starts a fresh folder |
| No internet after installing | The 5G link takes ~1 minute; APN may be wrong | Wait 2 minutes; check the APN (Part 6 step 7) |
| Anything else | | [Open an issue](https://github.com/alwaris86/suncomm-o2-pro-m01m43-openwrt/issues/new/choose). Don't include your IMEI, SIM number, passwords or label photos |

---

## Words used in this guide

| Word | Meaning |
|---|---|
| **Firmware** | The software inside the router |
| **OpenWrt** | Free, open router firmware used by millions of devices |
| **Slot** | One of the router's two places for firmware. Suncomm uses one; OpenWrt goes in the other |
| **Backup** | A copy of the router's memory chips, to rebuild it exactly as it was |
| **SSH** | The secure connection the tools use to talk to the router |
| **APN** | Your mobile provider's data setting (for example `internet`) |
| **5 GHz / 2.4 GHz** | The two Wi-Fi bands: 5 GHz is fast close by, 2.4 GHz reaches further but is slower |
| **NSS** | The router's network accelerator chip, which keeps the main processor free |

More words: [GLOSSARY.md](GLOSSARY.md).

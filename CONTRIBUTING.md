# Contributing

Thank you for helping to bring OpenWrt to the Suncomm O2 Pro (IPQ5018) 5G CPE.

## Ways to help
- **Test reports** from your own device (read-only checks first) — use the *Test report* issue form.
- **Hardware facts**: board photos, chip markings, UART pin order (measured with a multimeter).
- **Code**: device tree, kernel patches (switch / WAN / modem), build and test scripts.
- **Docs**: corrections, clearer explanations, translations.

## Rules
1. **Back up first.** Never test anything on a router without a full flash backup that you have verified
   (see `notes/tools/backup_check/`).
2. **Read-only by default.** Anything that writes to flash must be guarded, verified by read-back and undoable,
   and must say so clearly.
3. **No private data** in issues, commits or logs (IMEI/ICCID/IMSI, passwords, keys, full MAC, public IPs).
4. **No binaries** (firmware images, flash dumps, calibration data) in the repository.
5. **Evidence**: say how a claim was proven (live on a router, emulation, build, or inferred).

## Pull requests
- One topic per pull request; describe what changed and how it was checked.
- Scripts: POSIX `sh` for router-side tools (BusyBox), Python 3 for PC-side tools; LF line endings.
- Patches follow the Linux kernel / OpenWrt style and keep their GPL-2.0 license headers.

By contributing you agree that your contribution is licensed under [GPL-2.0](LICENSE).

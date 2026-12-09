# Analysis scripts used in this project

All scripts are read-only: they only read files on the PC (backups, firmware images). None of them talk to the router.

Libraries are in `notes/tools/pylib/` (copied from the session scratchpad on 2026-11-29). To use another folder, set `SUNCOMM_PYLIB`.
Run each with `python -I <script> ...` (`-I` = isolated mode, ignores stray modules in the current folder).

| Script | Purpose | Example | Libraries |
|---|---|---|---|
| `ubi_dump.py` | Extract every UBI volume (kernel, wifi_fw, bt_fw, ubi_rootfs, rootfs_data) from a raw NAND slot dump | `python -I ubi_dump.py mtd17_rootfs.bin out_dir` | ubi_reader 0.8.16, lzallright 0.3.0, zstandard 0.25.0 |
| `sqfs_extract.py` | Unpack a squashfs file system to a folder; symlinks listed in `_symlinks.txt` | `python -I sqfs_extract.py ubi_rootfs.bin fs_dir` | PySquashfsImage 0.9.0 |
| `fdtraw.py` | Minimal Flattened Device Tree parser (helper module) | imported by `fit_list.py` | none |
| `fit_list.py` | List images/configurations inside a FIT package, check crc32/sha1 hashes, save sections, save any trailer | `python -I fit_list.py firmware.bin out_dir` | fdtraw.py |
| `uboot_xref.py` | Find where given strings sit in the U-Boot ELF and which U-Boot command-table entries point at them | `python -I uboot_xref.py mtd11_0_APPSBL.bin` | none |

Other tools used (not scripts):
- `suncomm_run.py` (project root): runs one shell command on the router over SSH with paramiko 3.5.1; blocks commands that could write, unless `--allow-write`. `--stream` (added 2026-11-29) writes output as it arrives and ends with `[TIMEOUT]` (exit 5) after `--timeout` seconds of silence — use it for long jobs.
- `suncomm_openwrt_recon.py` (project root): full recon + mtd backup.
- Python `fdt` 0.3.3: decompiled `device_tree.dtb` → `device_tree.dts`.
- `pyelftools` 0.33: read ELF headers, imports, `.modinfo` of `ledetools`, `ledecore.ko`, U-Boot.
- `capstone` 5.0.9: installed for disassembly; the only attempt was stopped by the safety system before it ran (see findings LIMITS).
- `curl` 8.22.0 (Windows), `sha256sum`, `md5sum`, `xxd`, `grep`, `sed`, `awk` in Git Bash.
- Python 3.14.4, Git 2.56.0, WSL 2.6.3.0 (Docker Desktop present).

#!/usr/bin/env python3
"""Sort the stock Suncomm material per hardware part, for study (read-only on the sources).

Writes recon/hardware_stock/<part>/ (PRIVATE: vendor files and device identity, never in git) with an INDEX.md per part
that lists every file and, for kernel drivers (.ko), the module description, parameters (settings), firmware files
and device IDs read from the driver's .modinfo section.

Usage:  python notes/tools/sort_stock_by_hardware.py <stock rootfs folder> [label]
  e.g.  python notes/tools/sort_stock_by_hardware.py recon/stock_3.4.2/sq 3.4.2
Sources besides the rootfs: the recon folder (live /etc/config, stock device tree, kernel config) and the flash
backup (ART calibration, ledeinfo identity, U-Boot settings).
"""
import fnmatch, os, re, shutil, struct, sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
RECON = os.path.join(ROOT, "recon", "suncomm_recon_20261128_221106")
OUT = os.path.join(ROOT, "recon", "hardware_stock")

# (part, patterns on the path inside the stock rootfs)
RULES = [
 ("07-ethernet", ["*rtl8367*", "*rtl82*", "*qca-ssdk*", "*ssdk*", "*swconfig*", "*/etc/config/network", "*qca_85xx*", "*phy*.ko", "*gsw*"]),
 ("08-modem-5g", ["*mhi*", "*rmnet*", "*qmi*", "*cdc_*", "*cdc-*", "*option.ko", "*usb_wwan*", "*usbserial*", "*quectel*", "*ledeat*",
                  "*lmonitor*", "*/lte*", "*_lte*", "*-lte*", "*modem*", "*sdx*", "*diag*", "*qrtr*", "*/etc/config/ttl", "*wwan*", "*mbim*"]),
 ("09-wifi", ["*/lib/firmware/IPQ5018*", "*/lib/firmware/qcn6122*", "*/lib/firmware/qca/*", "*qca_ol*", "*umac*", "*wifi_3_0*", "*qdf*",
              "*ath1*", "*cfg80211*", "*mac80211*", "*hostapd*", "*wpa_supplicant*", "*wlan*", "*/etc/config/wireless", "*qca_spectral*",
              "*smart_antenna*", "*asf.ko", "*mem_manager*", "*wifi*"]),
 ("11-nss-offload", ["*qca-nss*", "*nss*", "*ecm*", "*shortcut-fe*", "*fast-classifier*"]),
 ("01-soc-cpu", ["*cpufreq*", "*thermal*", "*tsens*", "*qcrypto*", "*crypto*.ko", "*msm_rng*", "*qce*"]),
 ("04-flash-nand", ["*ubi*", "*nand*", "*mtd*"]),
 ("05-boot-dual-slot", ["*fw_env*", "*/lib/upgrade/*", "*sysupgrade*", "*bootconfig*", "*fw_printenv*", "*fw_setenv*"]),
 ("10-leds-buttons", ["*/etc/rc.button/*", "*gpio-button*", "*leds*", "*button*", "*/etc/config/system"]),
 ("06-uart-console", ["*/etc/inittab"]),
]
SKIP_DIRS = ("/proc/", "/sys/", "/dev/", "/tmp/", "/www/luci-static/resources/icons/")


def modinfo(path):
    """read the .modinfo section of an ELF kernel module (32- or 64-bit, little endian)"""
    try:
        d = open(path, "rb").read()
        if d[:4] != b"\x7fELF":
            return {}
        is64 = d[4] == 2
        if is64:
            shoff, = struct.unpack_from("<Q", d, 0x28); shentsize, shnum, shstrndx = struct.unpack_from("<HHH", d, 0x3A)
        else:
            shoff, = struct.unpack_from("<I", d, 0x20); shentsize, shnum, shstrndx = struct.unpack_from("<HHH", d, 0x2E)
        def sh(i):
            o = shoff + i * shentsize
            if is64:
                name, typ, flags, addr, off, size = struct.unpack_from("<IIQQQQ", d, o)
            else:
                name, typ, flags, addr, off, size = struct.unpack_from("<IIIIII", d, o)
            return name, off, size
        _, stroff, _ = sh(shstrndx)
        for i in range(shnum):
            name, off, size = sh(i)
            n = d[stroff + name:d.index(b"\0", stroff + name)].decode()
            if n == ".modinfo":
                info = {}
                for kv in d[off:off + size].split(b"\0"):
                    if b"=" in kv:
                        k, v = kv.decode("utf-8", "replace").split("=", 1)
                        info.setdefault(k, []).append(v)
                return info
    except Exception as e:
        return {"error": [str(e)]}
    return {}


def part_of(rel):
    p = "/" + rel.replace("\\", "/").lower()
    if any(s in p for s in SKIP_DIRS):
        return None
    for part, pats in RULES:
        if any(fnmatch.fnmatch(p, pat.lower()) for pat in pats):
            return part
    return None


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    rootfs = os.path.abspath(sys.argv[1]); label = sys.argv[2] if len(sys.argv) > 2 else os.path.basename(rootfs)
    files = {}
    for dp, dn, fn in os.walk(rootfs):
        for f in fn:
            p = os.path.join(dp, f)
            if os.path.islink(p) or not os.path.isfile(p):
                continue
            rel = os.path.relpath(p, rootfs).replace(os.sep, "/")
            part = part_of(rel)
            if part:
                files.setdefault(part, []).append((rel, p))
    extra = {  # (part) -> [(name, source path)]
        "00-board": [("stock_device_tree.dts", os.path.join(RECON, "device_tree.dts")), ("stock_kernel_config.txt", os.path.join(RECON, "kernel_config.txt"))],
        "03-flash-nor": [(n, os.path.join(RECON, "mtd_backup", n)) for n in ("mtd1_0_MIBIB.bin", "mtd13_0_ART.bin", "mtd14_ledeinfo.bin", "mtd10_0_APPSBLENV.bin")],
        "09-wifi": [("live_config_wireless", os.path.join(RECON, "live_config", "wireless"))],
        "07-ethernet": [("live_config_network", os.path.join(RECON, "live_config", "network"))],
        "08-modem-5g": [("live_config_lte", os.path.join(RECON, "live_config", "lte")), ("live_config_ttl", os.path.join(RECON, "live_config", "ttl")),
                        ("lte-watchdog.sh", os.path.join(RECON, "live_config", "lte-watchdog.sh"))],
        "10-leds-buttons": [("live_config_system", os.path.join(RECON, "live_config", "system"))],
        "05-boot-dual-slot": [(n, os.path.join(RECON, "mtd_backup", n)) for n in ("mtd2_0_BOOTCONFIG.bin", "mtd3_0_BOOTCONFIG1.bin")],
    }
    bdf = os.path.join(ROOT, "recon", "bdf", "stock_wifi_fw")
    if os.path.isdir(bdf):
        extra["09-wifi"] += [(f"board_data/{f}", os.path.join(bdf, f)) for f in sorted(os.listdir(bdf)) if os.path.isfile(os.path.join(bdf, f))]
    os.makedirs(OUT, exist_ok=True)
    for part in sorted(set(files) | set(extra)):
        dst = os.path.join(OUT, part, f"stock_{label}")
        if os.path.isdir(dst):
            shutil.rmtree(dst)
        lines = [f"# {part} — stock Suncomm material ({label})", "",
                 "PRIVATE: vendor files and this router's identity/calibration. Never publish. Read-only copies; the originals stay where they are.", "",
                 "| File | Size | What it is / settings |", "|---|---|---|"]
        for rel, src in sorted(files.get(part, [])):
            t = os.path.join(dst, "rootfs", rel); os.makedirs(os.path.dirname(t), exist_ok=True); shutil.copy2(src, t)
            desc = ""
            if rel.endswith(".ko"):
                mi = modinfo(src)
                bits = []
                if mi.get("description"): bits.append(mi["description"][0])
                parms = [p.split(":", 1) for p in mi.get("parm", [])] or [p.split(":", 1) for p in mi.get("parmtype", [])]   # stock modules: name:type only
                if parms: bits.append("**settings:** " + "; ".join(f"`{a}` {b.strip()}" for a, b in parms[:12]) + (" …" if len(parms) > 12 else ""))
                if mi.get("firmware"): bits.append("firmware: " + ", ".join(mi["firmware"][:6]))
                if mi.get("alias"): bits.append(f"{len(mi['alias'])} device IDs")
                if mi.get("depends") and mi["depends"][0]: bits.append("needs: " + mi["depends"][0])
                desc = " · ".join(bits) or "kernel driver"
            lines.append(f"| `rootfs/{rel}` | {os.path.getsize(src):,} | {desc.replace('|', '/')} |")
        for name, src in extra.get(part, []):
            if os.path.isfile(src):
                t = os.path.join(dst, name); os.makedirs(os.path.dirname(t), exist_ok=True); shutil.copy2(src, t)
                lines.append(f"| `{name}` | {os.path.getsize(src):,} | copy of {os.path.relpath(src, ROOT)} |")
        open(os.path.join(OUT, part, f"INDEX_{label}.md"), "w", encoding="utf-8").write("\n".join(lines) + "\n")
        print(f"{part}: {len(files.get(part, []))} rootfs files, {sum(os.path.isfile(s) for _, s in extra.get(part, []))} extra")


if __name__ == "__main__":
    main()

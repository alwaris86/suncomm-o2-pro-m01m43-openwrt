#!/usr/bin/env python3
"""Assemble the build input folder from the hardware parts.

Each hardware part (hardware/<NN-name>/) holds everything for that part: device-tree piece, kernel patches,
files for the router's file system, package list. The build scripts (notes/tools/docker/openwrt_build*.sh)
expect the older single layout, so this script copies every part into build/port/ in that layout.
build/port/ is generated: never edit it, never commit it (it is git-ignored). Edit hardware/ instead.

Usage (from the project root):
    python hardware/assemble.py                    # writes build/port/ + build/port/MANIFEST.txt
    python hardware/assemble.py --compare DIR      # also compares with an older input folder (dts/ + openwrt-port/)
Then build as before, with   -v F:/p-suncomm/build/port:/port:ro   (instead of notes:/port).
"""
import glob, hashlib, os, re, shutil, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HW = os.path.join(ROOT, "hardware")
OUT = os.path.join(ROOT, "build", "port")
OP = "openwrt-port"

# ---------------------------------------------------------------------------------------------------------
# WHERE EACH KIND OF FILE GOES  (source inside a part  ->  place in build/port/)
#   dts/<board>.dts                -> dts/<board>.dts, with every '#include "<x>.dtsi"' of a part's dtsi inlined
#   dts/variants/*.dts             -> dts/                              (older full test copies, used as they are)
#   dts/nss-wifi.append.dtsi       -> openwrt-port/nss/suncomm-o2-nss-wifi.dtsi   (appended by the NSS build)
#   dts/overclock-test.append.dtsi -> openwrt-port/nss/suncomm-o2-oc.dtsi         (only OCTEST=1 builds)
#   patches/family-d/*             -> openwrt-port/patches-family-d/
#   patches/switch-ver/*           -> openwrt-port/patches-switch-ver/
#   patches/wan/*                  -> openwrt-port/patches-wan/
#   08-modem-5g patches/*.patch    -> openwrt-port/patches-modem/
#   99-tests patches/*.patch       -> openwrt-port/patches-test/
#   plan-b/patches/                -> openwrt-port/patches-modem-planb/
#   plan-b/files/                  -> openwrt-port/planb-files/
#   plan-b/planb.config            -> openwrt-port/final-image/planb.config
#   openwrt/*                      -> openwrt-port/                     (board snippets: 02_network, caldata, image .mk)
#   files/base/                    -> openwrt-port/files/               (all images)
#   files/main/                    -> openwrt-port/final-image/files/   (all images)
#   files/nss/                     -> openwrt-port/nss/files/           (NSS image)
#   config/main.config (all parts, folder order) -> openwrt-port/final-image/features.config
#   config/nss.config  (all parts, folder order) -> openwrt-port/nss/nss.config
#   signal-leds.sh                 -> openwrt-port/final-image/signal-leds.sh
#   suncomm-loadtest.deadline-only.optional -> openwrt-port/nss/
# Anything else in a part (README.md, notes, stock/) is documentation and is not copied.
# ---------------------------------------------------------------------------------------------------------
TREE = {"files/base": f"{OP}/files", "files/main": f"{OP}/final-image/files", "files/nss": f"{OP}/nss/files",
        "plan-b/files": f"{OP}/planb-files", "plan-b/patches": f"{OP}/patches-modem-planb"}
SINGLE = {"dts/nss-wifi.append.dtsi": f"{OP}/nss/suncomm-o2-nss-wifi.dtsi",
          "dts/overclock-test.append.dtsi": f"{OP}/nss/suncomm-o2-oc.dtsi",
          "plan-b/planb.config": f"{OP}/final-image/planb.config",
          "signal-leds.sh": f"{OP}/final-image/signal-leds.sh",
          "suncomm-loadtest.deadline-only.optional": f"{OP}/nss/suncomm-loadtest.deadline-only.optional"}
PATCH_DIRS = {"patches/family-d": "patches-family-d", "patches/switch-ver": "patches-switch-ver", "patches/wan": "patches-wan"}
PATCH_PART = {"08-modem-5g": "patches-modem", "99-tests": "patches-test"}
CONCAT = {"config/main.config": f"{OP}/final-image/features.config", "config/nss.config": f"{OP}/nss/nss.config"}

written = {}


def put(dst_rel, data, src):
    if dst_rel in written:
        sys.exit(f"CONFLICT: {dst_rel} from {src} and {written[dst_rel]}")
    written[dst_rel] = src
    p = os.path.join(OUT, dst_rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    open(p, "wb").write(data)


def read(p):
    return open(p, "rb").read()


def parts():
    return sorted(d for d in os.listdir(HW) if re.match(r"^\d\d-", d) and os.path.isdir(os.path.join(HW, d)))


def dtsi_index():
    idx = {}
    for p in glob.glob(os.path.join(HW, "*", "dts", "*.dtsi")):
        n = os.path.basename(p)
        if n.endswith(".append.dtsi"):
            continue
        if n in idx:
            sys.exit(f"CONFLICT: two parts have {n}")
        idx[n] = p
    return idx


def flatten(path, idx, seen=()):
    out = []
    for line in read(path).decode("utf-8").replace("\r\n", "\n").split("\n"):
        m = re.match(r'^#include "([^"]+\.dtsi)"\s*$', line)
        if m and m.group(1) in idx:
            if m.group(1) in seen:
                sys.exit(f"include loop: {m.group(1)}")
            out.append(flatten(idx[m.group(1)], idx, seen + (m.group(1),)).rstrip("\n"))
        else:
            out.append(line)
    return "\n".join(out)


def main():
    if os.path.isdir(OUT):
        shutil.rmtree(OUT)
    os.makedirs(OUT)
    idx = dtsi_index()
    concat = {k: [] for k in CONCAT}
    for part in parts():
        P = os.path.join(HW, part)
        rel = lambda p: os.path.relpath(p, P).replace("\\", "/")
        for p in glob.glob(os.path.join(P, "dts", "*.dts")):
            put("dts/" + os.path.basename(p), flatten(p, idx).encode("utf-8"), f"{part}/{rel(p)}")
        for p in glob.glob(os.path.join(P, "dts", "variants", "*.dts")):
            put("dts/" + os.path.basename(p), read(p), f"{part}/{rel(p)}")
        for s, d in SINGLE.items():
            if os.path.isfile(os.path.join(P, s)):
                put(d, read(os.path.join(P, s)), f"{part}/{s}")
        for s, d in PATCH_DIRS.items():
            for p in sorted(glob.glob(os.path.join(P, s, "*"))):
                put(f"{OP}/{d}/{os.path.basename(p)}", read(p), f"{part}/{rel(p)}")
        if part in PATCH_PART:
            for p in sorted(glob.glob(os.path.join(P, "patches", "*.patch"))):
                put(f"{OP}/{PATCH_PART[part]}/{os.path.basename(p)}", read(p), f"{part}/{rel(p)}")
        for p in sorted(glob.glob(os.path.join(P, "openwrt", "*"))):
            put(f"{OP}/{os.path.basename(p)}", read(p), f"{part}/{rel(p)}")
        for s, d in TREE.items():
            base = os.path.join(P, s)
            for dp, _, fs in os.walk(base):
                for f in fs:
                    p = os.path.join(dp, f)
                    put(f"{d}/{os.path.relpath(p, base).replace(os.sep, '/')}", read(p), f"{part}/{rel(p)}")
        for s in CONCAT:
            if os.path.isfile(os.path.join(P, s)):
                concat[s].append(read(os.path.join(P, s)).decode("utf-8").replace("\r\n", "\n").rstrip("\n") + "\n")
    for s, d in CONCAT.items():
        put(d, ("\n".join(concat[s])).encode("utf-8"), "+".join(p for p in parts() if os.path.isfile(os.path.join(HW, p, s))))
    with open(os.path.join(OUT, "MANIFEST.txt"), "w", encoding="utf-8", newline="\n") as m:
        m.write("# generated by hardware/assemble.py - do not edit build/port/, edit hardware/\n")
        for d in sorted(written):
            m.write(f"{hashlib.sha256(read(os.path.join(OUT, d))).hexdigest()[:16]}  {d}  <-  {written[d]}\n")
    print(f"build/port: {len(written)} files from {len(parts())} parts")


def cfg_dict(path):
    d = {}
    for line in read(path).decode("utf-8").splitlines():
        m = re.match(r"^(CONFIG_[A-Za-z0-9_+.-]+)=(.*)$", line) or re.match(r"^# (CONFIG_[A-Za-z0-9_+.-]+) is not set$", line)
        if m:
            d[m.group(1)] = m.group(2) if m.lastindex == 2 else "n"
    return d


def compare(old):
    """old = folder with dts/ and openwrt-port/ as they were before the split (e.g. from git archive)"""
    bad = 0
    for dp, _, fs in os.walk(old):
        for f in fs:
            p = os.path.join(dp, f)
            r = os.path.relpath(p, old).replace(os.sep, "/")
            n = os.path.join(OUT, r)
            if r.endswith(".md") or not (r.startswith("dts/") or r.startswith(OP + "/")) or r.startswith(OP + "/upstream") \
                    or r.startswith(OP + "/stock-switch") or r.startswith(OP + "/test-flags"):
                continue
            if not os.path.isfile(n):
                print("MISSING   ", r); bad += 1; continue
            if r.endswith(".config"):
                same = cfg_dict(p) == cfg_dict(n)
                kind = "settings"
            elif r == "dts/ipq5018-suncomm-o2.dts":
                print("DTS       ", r, "(text changed by the split: compare the compiled DTB)"); continue
            else:
                same = read(p).replace(b"\r\n", b"\n") == read(n).replace(b"\r\n", b"\n")
                kind = "bytes"
            if not same:
                print("DIFFERENT ", r, kind); bad += 1
    for f in ("features.config", "nss.config"):
        pass
    # main+nss together (last one wins), as the NSS build uses them
    o = {**cfg_dict(os.path.join(old, OP, "final-image/features.config")), **cfg_dict(os.path.join(old, OP, "nss/nss.config"))}
    n = {**cfg_dict(os.path.join(OUT, OP, "final-image/features.config")), **cfg_dict(os.path.join(OUT, OP, "nss/nss.config"))}
    if o != n:
        print("DIFFERENT  main+nss settings", set(o.items()) ^ set(n.items())); bad += 1
    print("COMPARE:", "IDENTICAL (except the DTS text)" if bad == 0 else f"{bad} problem(s)")
    return bad


if __name__ == "__main__":
    main()
    if "--compare" in sys.argv:
        sys.exit(1 if compare(sys.argv[sys.argv.index("--compare") + 1]) else 0)

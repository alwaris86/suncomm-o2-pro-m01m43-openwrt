import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import os, hashlib, fdtraw
p = sys.argv[1]; out = sys.argv[2] if len(sys.argv) > 2 else None
raw = open(p, "rb").read()
root, tot = fdtraw.parse(raw)
print("file", len(raw), "fit", tot, "trailer", len(raw) - tot)
for k, v in root["props"].items(): print(" /", k, "=", fdtraw.txt(v))
for sect in ("images", "configurations"):
    n = root["nodes"].get(sect)
    if not n: continue
    print("[" + sect + "]", {k: fdtraw.txt(v) for k, v in n["props"].items()})
    for name, c in n["nodes"].items():
        d = c["props"].get("data", b"")
        pr = {k: fdtraw.txt(v) for k, v in c["props"].items() if k != "data"}
        hs = {hn: {k: fdtraw.txt(v) for k, v in h["props"].items()} for hn, h in c["nodes"].items()}
        ok = ""
        for h in hs.values():
            if h.get("algo") == "crc32":
                import zlib; ok = " crc " + ("OK" if hex(zlib.crc32(d)) == h.get("value") else "BAD")
            if h.get("algo") in ("md5", "sha1", "sha256"):
                ok += " " + h["algo"] + (" OK" if hashlib.new(h["algo"], d).hexdigest() == h.get("value") else " BAD")
        print(f" - {name}: {len(d)} B {pr} {hs}{ok}" if sect == "images" else f" - {name}: {pr}")
        if out and d:
            os.makedirs(out, exist_ok=True); open(os.path.join(out, name + ".bin"), "wb").write(d)
if out: open(os.path.join(out, "_trailer.bin"), "wb").write(raw[tot:])

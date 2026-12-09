import sys, os; sys.path.insert(0, os.environ.get("SUNCOMM_PYLIB", os.path.join(os.path.dirname(os.path.abspath(__file__)), "pylib")))
import sys, os, stat
from PySquashfsImage import SquashFsImage
img = SquashFsImage.from_file(sys.argv[1]); out = sys.argv[2]
n = 0; links = []
for i in img:
    rel = i.path.lstrip("/")
    if not rel: continue
    dst = os.path.join(out, rel.replace("/", os.sep))
    try:
        if i.is_dir: os.makedirs(dst, exist_ok=True)
        elif i.is_symlink: links.append((rel, i.readlink()))
        elif i.is_file:
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            with open(dst, "wb") as f: f.write(i.read_bytes())
            n += 1
    except Exception as e: print("skip", rel, e)
with open(os.path.join(out, "_symlinks.txt"), "w", encoding="utf-8") as f:
    for a, b in links: f.write(f"{a} -> {b}\n")
print("files", n, "symlinks", len(links))

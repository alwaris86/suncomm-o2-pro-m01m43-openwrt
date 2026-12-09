import sys, os; sys.path.insert(0, os.environ.get("SUNCOMM_PYLIB", os.path.join(os.path.dirname(os.path.abspath(__file__)), "pylib")))
import sys, os
from ubireader.ubi import ubi as UBI
from ubireader.ubi_io import ubi_file
from ubireader.utils import guess_peb_size, guess_leb_size
src, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
peb = guess_peb_size(src)
uf = ubi_file(src, peb)
u = UBI(uf)
for img in u.images:
    for name, vol in img.volumes.items():
        p = os.path.join(out, name + ".bin")
        with open(p, "wb") as f:
            for blk in vol.reader(u):
                f.write(blk)
        print(name, os.path.getsize(p))

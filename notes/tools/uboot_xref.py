import sys, os, struct, re; sys.path.insert(0, os.environ.get("SUNCOMM_PYLIB", os.path.join(os.path.dirname(os.path.abspath(__file__)), "pylib")))
raw=open(sys.argv[1],"rb").read(); FO=0x3000; BASE=0x4a920000
img=raw[FO:FO+0x5b0fa]
v=lambda off: BASE+off
o=lambda va: va-BASE
def sva(s):
    i=img.find(s.encode()+b"\0")
    while i>0 and img[i-1]!=0: i=img.find(s.encode()+b"\0",i+1)
    return v(i) if i>=0 else None
words={}
for i in range(0,len(img)-3,4): words.setdefault(struct.unpack("<I",img[i:i+4])[0],[]).append(i)
for s in ["bootrecovery","start recovery","bootrecovery from net","bootipq","ipqgpio","lede-firmware.bin","spi plus nand recovery","Hit any key to stop autoboot: %2d ","bootdelay"]:
    va=sva(s); refs=words.get(va,[]) if va else []
    print(f"{s!r:40} str@{hex(va) if va else None}  pointer-refs at {[hex(v(r)) for r in refs]}")
    # U-Boot cmd_tbl: name, maxargs, repeatable, cmd, usage, help
    for r in refs:
        name,maxa,rep,fn,usage,help_=struct.unpack("<6I",img[r:r+24])
        if 0<maxa<64 and rep in (0,1) and BASE<=fn<BASE+len(img):
            print(f"   cmd_tbl: maxargs={maxa} repeatable={rep} handler={hex(fn)}")

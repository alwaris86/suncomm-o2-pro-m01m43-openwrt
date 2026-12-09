#!/usr/bin/env python3
"""Disassemble selected U-Boot command handlers (Thumb-2) from the APPSBL backup, read-only.
Resolves PC-relative literal loads to strings and annotates BL targets.
Usage: uboot_disasm.py <mtd11_0_APPSBL.bin> <handler_va> [<handler_va> ...]  (va with Thumb bit ok)
Image layout from uboot_xref.py: file offset 0x3000 = VA 0x4a920000.
"""
import struct, sys
from capstone import Cs, CS_ARCH_ARM, CS_MODE_THUMB

raw = open(sys.argv[1], 'rb').read(); FO = 0x3000; BASE = 0x4a920000
img = raw[FO:]
md = Cs(CS_ARCH_ARM, CS_MODE_THUMB); md.detail = False


def cstr(va):
    off = va - BASE
    if not (0 <= off < len(img)):
        return None
    end = img.find(b'\0', off)
    s = img[off:end]
    if 3 <= len(s) < 120 and all(32 <= c < 127 or c in (9, 10) for c in s):
        return s.decode().replace('\n', '\\n')
    return None


def word(va):
    off = va - BASE
    return struct.unpack('<I', img[off:off + 4])[0] if 0 <= off < len(img) - 3 else None


def dis(va, maxlen=0x400):
    va &= ~1
    out = []
    for ins in md.disasm(img[va - BASE:va - BASE + maxlen], va):
        note = ''
        if ins.mnemonic.startswith('ldr') and '[pc' in ins.op_str:
            try:
                imm = int(ins.op_str.split('#')[-1].rstrip(']'), 0)
                lit = ((ins.address + 4) & ~3) + imm
                w = word(lit)
                s = cstr(w) if w else None
                note = f'  ; =0x{w:08x}' + (f' "{s}"' if s else '') if w is not None else ''
            except ValueError:
                pass
        elif ins.mnemonic in ('bl', 'blx'):
            note = '  ; call'
        out.append(f'{ins.address:08x}: {ins.mnemonic:8} {ins.op_str}{note}')
        if ins.mnemonic in ('pop', 'pop.w') and 'pc' in ins.op_str:
            break
        if ins.mnemonic == 'bx' and ins.op_str == 'lr':
            break
    return out


for a in sys.argv[2:]:
    va = int(a, 16)
    print(f'===== handler 0x{va:08x}')
    print('\n'.join(dis(va)))

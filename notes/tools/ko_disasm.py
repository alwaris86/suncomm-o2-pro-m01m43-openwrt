#!/usr/bin/env python3
"""Disassemble functions of an ARM32 Linux kernel module (.ko), read-only, with relocations resolved.
Calls (R_ARM_CALL/JUMP24/THM_CALL) and literal words (R_ARM_ABS32) are named after their target symbol.
Usage: ko_disasm.py <module.ko> <function> [<function> ...]
"""
import sys
from elftools.elf.elffile import ELFFile
from elftools.elf.relocation import RelocationSection
from capstone import Cs, CS_ARCH_ARM, CS_MODE_ARM, CS_MODE_THUMB

f = ELFFile(open(sys.argv[1], 'rb'))
symtab = f.get_section_by_name('.symtab')
syms = list(symtab.iter_symbols())
secs = list(f.iter_sections())

# relocations per target section index: offset -> symbol name (+ addend for ABS32 into sections)
rel = {}
for s in secs:
    if isinstance(s, RelocationSection):
        tgt = s['sh_info']
        d = rel.setdefault(tgt, {})
        for r in s.iter_relocations():
            sym = syms[r['r_info_sym']]
            name = sym.name or secs[sym['st_shndx']].name if sym['st_shndx'] not in ('SHN_UNDEF', 'SHN_ABS') else sym.name
            d[r['r_offset']] = name

def func(name):
    for s in syms:
        if s.name == name and s['st_info']['type'] == 'STT_FUNC':
            return s
    return None

for fn in sys.argv[2:]:
    s = func(fn)
    if not s:
        print('== not found', fn); continue
    sec = secs[s['st_shndx']]
    thumb = s['st_value'] & 1
    start = s['st_value'] & ~1
    data = sec.data()[start:start + s['st_size']]
    md = Cs(CS_ARCH_ARM, CS_MODE_THUMB if thumb else CS_MODE_ARM); md.skipdata = True
    r = rel.get(secs.index(sec), {})
    print(f'===== {fn} ({sec.name}+0x{start:x}, {s["st_size"]} bytes, {"thumb" if thumb else "arm"})')
    for ins in md.disasm(data, start):
        note = ''
        if ins.address in r:
            note = f'  ; -> {r[ins.address]}'
        elif ins.mnemonic.startswith('ldr') and '[pc' in ins.op_str:
            try:
                imm = int(ins.op_str.split('#')[-1].rstrip(']'), 0)
                lit = ((ins.address + (4 if thumb else 8)) & ~3) + imm
                w = int.from_bytes(sec.data()[lit:lit + 4], 'little')
                note = f'  ; =0x{w:x}' + (f' ({r[lit]})' if lit in r else '')
            except (ValueError, IndexError):
                pass
        print(f'{ins.address:06x}: {ins.mnemonic:8} {ins.op_str}{note}')

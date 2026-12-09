"""Read-only disassembly of stock /usr/sbin/ledeat (ARM32, PIE) with string-reference annotation.
Usage: python -I ledeat_disasm.py <ledeat> <out.txt>"""
import sys, re
from elftools.elf.elffile import ELFFile
from capstone import Cs, CS_ARCH_ARM, CS_MODE_ARM, CS_MODE_THUMB
data=open(sys.argv[1],'rb').read()
elf=ELFFile(open(sys.argv[1],'rb'))
text=elf.get_section_by_name('.text'); ro=elf.get_section_by_name('.rodata')
ta,to,ts=text['sh_addr'],text['sh_offset'],text['sh_size']
ra,rs=ro['sh_addr'],ro['sh_size']
def cstr(a):
    if ra<=a<ra+rs:
        o=ro['sh_offset']+a-ra; e=data.index(b'\0',o); return data[o:e].decode('latin1')
def word(a):
    for s in elf.iter_sections():
        if s['sh_addr']<=a<s['sh_addr']+s['sh_size'] and s['sh_type']!='SHT_NOBITS':
            o=s['sh_offset']+a-s['sh_addr']; return int.from_bytes(data[o:o+4],'little')
thumb = bool(elf['e_entry'] & 1)
md=Cs(CS_ARCH_ARM, CS_MODE_THUMB if thumb else CS_MODE_ARM); md.skipdata=True
out=open(sys.argv[2],'w')
out.write(f"mode={'thumb' if thumb else 'arm'} text={ta:#x}+{ts:#x} rodata={ra:#x}+{rs:#x}\n")
regs={}
for i in md.disasm(data[to:to+ts], ta):
    note=''
    m=re.match(r'(r\d+|ip|lr), \[pc, #(-?0x[0-9a-f]+|-?\d+)\]', i.op_str)
    if i.mnemonic.startswith('ldr') and m:
        pcv=(i.address+4)&~3 if thumb else i.address+8
        lit=word(pcv+int(m.group(2),0)); regs[m.group(1)]=lit; note=f' ; lit={lit:#x}' if lit is not None else ''
    m2=re.match(r'(r\d+|ip), (?:pc, (r\d+|ip)|pc)$', i.op_str)
    if i.mnemonic.startswith('add') and m2:
        r=m2.group(1); src=m2.group(2) or r
        if src in regs and regs[src] is not None:
            pcv=i.address+(4 if thumb else 8); a=(regs[src]+pcv)&0xffffffff; s=cstr(a)
            note=f' ; ={a:#x}'+(f' "{s}"' if s is not None else '')
    out.write(f"{i.address:#08x}: {i.mnemonic:8s} {i.op_str}{note}\n")

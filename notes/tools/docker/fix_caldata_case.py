#!/usr/bin/env python3
"""Make sure the Suncomm O2 Pro QCN6122 (5 GHz) caldata entry sits in the firmware-name case the kernel really asks for.

Finding (N4-auto run 5, 2026-11-30, real router): ath11k requested
    ath11k/QCN6122/hw1.0/cal-ahb-b00a040.wifi.bin  -> "qmi failed to load CAL data file ... failed to load board data file: -12"
but our entry had been inserted under the cal-ahb-b00b040 case (AX830 style). This script adds the same entry to the
b00a040 case (idempotent; the old b00b040 entry is left in place, it is harmless).
Usage: fix_caldata_case.py <path to 11-ath11k-caldata>
"""
import sys

p = sys.argv[1]
s = open(p).read()
case = '"ath11k/QCN6122/hw1.0/cal-ahb-b00a040.wifi.bin")\n\tcase "$board" in\n'
entry = ('\tsuncomm,o2)\n'
         '\t\t# QCN6122 5 GHz caldata: ART 0x4c000, 0x20000 (kernel asks for b00a040, proven on the RAM test)\n'
         '\t\tcaldata_extract "0:ART" 0x4c000 0x20000\n'
         '\t\tlabel_mac=$(mtd_get_mac_binary ledeinfo 0x18)\n'
         '\t\tath11k_patch_mac $(macaddr_add $label_mac 2) 0\n'
         '\t\tath11k_remove_regdomain\n'
         '\t\tath11k_set_macflag\n'
         '\t\t;;\n')
assert case in s, 'b00a040 case not found in ' + p
i = s.index(case) + len(case)
nxt = s.find('\n"', i)                      # end of this firmware case block
block = s[i:nxt if nxt > 0 else len(s)]
if 'suncomm,o2)' in block:
    print('caldata: suncomm,o2 already in the b00a040 case')
else:
    s = s[:i] + entry + s[i:]
    open(p, 'w').write(s)
    print('caldata: suncomm,o2 added to the b00a040 case')

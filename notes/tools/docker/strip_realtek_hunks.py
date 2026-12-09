#!/usr/bin/env python3
"""Plan C (NSS): drop the parts of fork kernel patches that edit drivers/net/dsa/realtek/* (our patches 950-956 own
that driver). Shared parts (include/net/dsa.h tag IDs, net/dsa/tag_* files, Kconfig/Makefile) are kept, because later
fork patches (e.g. 0959 AN8855 tagger) build on them. A patch with nothing left is deleted.
Usage: strip_realtek_hunks.py <patch dir>  -> prints one line per changed/removed patch."""
import os, re, sys
d = sys.argv[1]
for name in sorted(os.listdir(d)):
    if not name.endswith('.patch') or re.match(r'95[0-6]-', name):
        continue
    p = os.path.join(d, name); txt = open(p, encoding='utf-8', errors='surrogateescape').read()
    if 'drivers/net/dsa/realtek/' not in txt:
        continue
    # split into header + per-file sections at "diff --git" or "--- a/" lines
    parts = re.split(r'(?m)^(?=diff --git |--- a/)', txt)
    head, secs = parts[0], parts[1:]
    # merge "--- a/" sections that directly follow their own "diff --git" line
    files = []
    for s in secs:
        if s.startswith('--- a/') and files and files[-1].startswith('diff --git') and '\n--- ' not in files[-1]:
            files[-1] += s
        else:
            files.append(s)
    keep = [s for s in files if not re.search(r'(?m)^\+\+\+ b?/?.*drivers/net/dsa/realtek/', s)]
    if len(keep) == len(files):
        continue
    if not keep:
        os.remove(p); print('removed', name)
    else:
        open(p, 'w', encoding='utf-8', errors='surrogateescape').write(head + ''.join(keep)); print('stripped', name, f'({len(files) - len(keep)} realtek file sections dropped, {len(keep)} kept)')

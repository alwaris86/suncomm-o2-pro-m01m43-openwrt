#!/bin/sh
# Binwalk signature + entropy scan of every backup section. /in is mounted read-only.
for f in /in/mtd*.bin; do
    n=$(basename "$f" .bin)
    binwalk -B "$f" > "/out/$n.sig.txt" 2>&1
    binwalk -E -N "$f" > "/out/$n.entropy.txt" 2>&1
    c=$(grep -cE '^[0-9]+ ' "/out/$n.sig.txt")
    echo "$n: $c signatures"
done

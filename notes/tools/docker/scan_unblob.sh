#!/bin/sh
# Unblob extraction of every backup section into /out/<name>/ with a JSON report.
# /in is mounted read-only.
for f in /in/mtd*.bin; do
    n=$(basename "$f" .bin)
    mkdir -p "/out/$n"
    unblob -e "/out/$n" --report "/out/$n.report.json" -d 4 "$f" > "/out/$n.log" 2>&1
    files=$(find "/out/$n" -type f | wc -l)
    echo "$n: exit $? , $files extracted files"
done

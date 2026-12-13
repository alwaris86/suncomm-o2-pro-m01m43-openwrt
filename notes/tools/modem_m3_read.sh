#!/bin/bash
# Modem step M3 (private/modem/STATUS.md): read-only copy of every modem /dev/mtdN over ADB -> router -> PC, md5 both sides.
# Needs: router on Suncomm, modem ADB on, /tmp/adb/run + adb server (ADB_LIBUSB=0 nodaemon) running. Output: recon/modem_r01a06/mtd/
cd "$(dirname "$0")/../.."
export MSYS_NO_PATHCONV=1
O=recon/modem_r01a06/mtd; mkdir -p $O; L=recon/modem_r01a06/m3_read.log
r() { ( unset SUNCOMM_PASS; SUNCOMM_VIA=ts python suncomm_run.py "$@" ); }
N=$(grep -c '^mtd[0-9]' recon/modem_r01a06/m3_proc_mtd.txt)
for i in ${PARTS:-$(seq 0 $((N - 1)))}; do
	name=$(sed -n "s/^mtd$i: [0-9a-f]* [0-9a-f]* \"\(.*\)\"/\1/p" recon/modem_r01a06/m3_proc_mtd.txt)
	f=$O/mtd${i}_$name.bin
	if [ -s $f.ok ]; then continue; fi
	m=$(r --timeout 600 "/tmp/adb/run shell md5sum /dev/mtd$i" | tr -d '\r' | awk '{print $1}' | tail -1)
	case "$m" in [0-9a-f][0-9a-f][0-9a-f][0-9a-f]*) ;; *) echo "$(date +%T) STOP at mtd$i: no md5 from modem ($m) - router restarted?" | tee -a $L; break;; esac
	r --timeout 3600 --out $f "/tmp/adb/run exec-out cat /dev/mtd$i" >/dev/null 2>>$L
	p=$(md5sum $f | cut -d' ' -f1); s=$(stat -c %s $f)
	if [ -n "$m" ] && [ "$m" = "$p" ]; then echo "$m" > $f.ok; st=OK; else st=MISMATCH; fi
	echo "$(date +%T) mtd$i $name size=$s modem=$m pc=$p $st" | tee -a $L
done
echo "$(date +%T) M3 done: $(ls $O/*.ok 2>/dev/null | wc -l)/$N OK" | tee -a $L

#!/bin/bash
# Copy modem efs2 (mtd2) for the owner's record (owner 2026-12-10: "just copy efs2 for my record").
# Same steps as M2-M4 (private/modem/STATUS.md): go to Suncomm, ADB on, read efs2 in 1 MiB pieces (md5 per piece, pauses),
# ADB off, back to OpenWrt. A full read of efs2 on 2026-12-10 20:47 coincided with a router restart, hence the small pieces.
# Output: recon/modem_r01a06/mtd/mtd2_efs2.bin (private, not in git). Usage: bash notes/tools/modem_efs2_visit.sh
cd "$(dirname "$0")/../.."
export MSYS_NO_PATHCONV=1
OUT=recon/modem_r01a06; R=$OUT/efs2_visit.log; F=$OUT/mtd/mtd2_efs2.bin
say() { echo "$(date +%T) $*" | tee -a $R; }
stock() { ( unset SUNCOMM_PASS; SUNCOMM_VIA=ts python suncomm_run.py "$@" ); }
AT='at(){ dd if=/dev/ttyUSB2 bs=1 count=4096 iflag=nonblock >/dev/null 2>&1; echo -e "$1\r" | microcom -t 3000 /dev/ttyUSB2 2>/dev/null | tr -d "\r"; };'
# wait until Suncomm answers and the modem shows $1 USB interfaces (5 = ADB on, 4 = off)
waitif() { t=0; while [ $t -lt 480 ]; do sleep 15; t=$((t + 15))
	n=$(stock --timeout 20 "cat /sys/bus/usb/devices/1-1/bNumInterfaces 2>/dev/null; uname -r" 2>/dev/null | tr -d '\r ' | tr '\n' ' ')
	[ "$n" = "$1 4.4.60 " ] && { sleep 60; n=$(stock --timeout 20 "cat /sys/bus/usb/devices/1-1/bNumInterfaces; uname -r" 2>/dev/null | tr -d '\r ' | tr '\n' ' '); [ "$n" = "$1 4.4.60 " ] && return 0; }
	done; return 1; }
adbup() {
	( unset SUNCOMM_PASS; SUNCOMM_VIA=ts python notes/tools/router_put.py recon/tools_adb/adb_min_armv7.tar.gz /tmp/adb.tgz >/dev/null ) || return 1
	stock --allow-write --timeout 90 'mkdir -p /tmp/adb && cd /tmp/adb && tar -xzf /tmp/adb.tgz && rm /tmp/adb.tgz; printf "#!/bin/sh\nA=/tmp/adb\nexport HOME=/tmp/adb ADB_LIBUSB=0\nexec \$A/lib/ld-musl-armhf.so.1 --library-path \$A/lib:\$A/usr/lib \$A/usr/bin/adb \"\$@\"\n" > /tmp/adb/run; chmod 755 /tmp/adb/run; (/tmp/adb/run nodaemon server >/tmp/adb/server.log 2>&1 </dev/null &); sleep 5; /tmp/adb/run get-state' | tr -d '\r' | tail -1; }
modem_restart() { stock --allow-write --timeout 20 '(sleep 2; echo -e "AT+CFUN=1,1\r" > /dev/ttyUSB2) </dev/null >/dev/null 2>&1 & echo sent' >/dev/null 2>&1; say "modem restart sent (router usually restarts too)"; sleep 60; }

say "=== efs2 visit start"
bash notes/tools/modem_visit.sh go || { say "STOP: could not reach Suncomm"; exit 1; }

# ---- ADB on (as M2) ----
K=$(sed -n 's/^adb_KEY: *//p' $OUT/quectel_keys.txt | tr -d '\r ')
A=$(stock --allow-write --timeout 40 "$AT"' at "AT+QADBKEY=\"'"$K"'\""; at "AT+QCFG=\"usbcfg\",0x2C7C,0x0801,1,1,1,1,1,1,0"; at "AT+QCFG=\"usbcfg\""' | tr -d '\r' | sed "s/$K/<adb key>/g")
echo "$A" >> $R
echo "$A" | grep -q '"usbcfg",0x2C7C,0x0801,1,1,1,1,1,1,0' || { say "STOP: ADB setting not accepted - going back"; bash notes/tools/modem_visit.sh back; exit 1; }
modem_restart
waitif 5 || say "WARN: modem did not show 5 interfaces within 8 min"

# ---- read efs2 in 1 MiB pieces ----
ST=$(adbup); say "adb: $ST"
if [ "$ST" = device ]; then
	SZ=$(sed -n 's/^mtd2: \([0-9a-f]*\) .*/\1/p' $OUT/m3_proc_mtd.txt); NP=$(( 0x$SZ / 1048576 ))
	mkdir -p $OUT/efs2_parts; ok=0
	for i in $(seq 0 $((NP - 1))); do
		p=$OUT/efs2_parts/p$(printf %02d $i)
		[ -s $p.ok ] && { ok=$((ok + 1)); continue; }
		m=$(stock --timeout 120 "/tmp/adb/run shell 'dd if=/dev/mtd2 bs=1048576 skip=$i count=1 2>/dev/null | md5sum'" | tr -d '\r' | awk '{print $1}' | tail -1)
		case "$m" in [0-9a-f][0-9a-f][0-9a-f][0-9a-f]*) ;; *) say "STOP at piece $i: no answer (router restarted?)"; break;; esac
		stock --timeout 300 --out $p "/tmp/adb/run exec-out 'dd if=/dev/mtd2 bs=1048576 skip=$i count=1 2>/dev/null'" >/dev/null 2>>$R
		[ "$(md5sum < $p | cut -d' ' -f1)" = "$m" ] && { echo $m > $p.ok; ok=$((ok + 1)); } || say "piece $i md5 mismatch"
		sleep 3
	done
	say "efs2 pieces OK: $ok/$NP"
	if [ $ok = $NP ]; then cat $OUT/efs2_parts/p?? > $F; md5sum $F | cut -d' ' -f1 > $F.ok; say "efs2 saved: $F ($(stat -c %s $F) bytes, md5 $(cat $F.ok))"; fi
fi
[ "$(stock --timeout 20 'cat /sys/bus/usb/devices/1-1/bNumInterfaces' | tr -d '\r ')" = 5 ] || say "router restarted during the copy - ADB still to be switched off"

# ---- ADB off (as M4) ----
for try in 1 2 3; do
	B=$(stock --allow-write --timeout 40 "$AT"' at "AT+QCFG=\"usbcfg\",0x2C7C,0x0801,1,1,1,1,1,0,0"; at "AT+QCFG=\"usbcfg\""' | tr -d '\r')
	echo "$B" >> $R
	echo "$B" | grep -q '"usbcfg",0x2C7C,0x0801,1,1,1,1,1,0,0' && break; sleep 30
done
echo "$B" | grep -q '"usbcfg",0x2C7C,0x0801,1,1,1,1,1,0,0' || { say "STOP: could not switch ADB off - router stays on Suncomm, check by hand"; exit 1; }
say "ADB off accepted"
modem_restart
waitif 4 || { say "STOP: modem did not come back with 4 interfaces - router stays on Suncomm"; exit 1; }
say "after restart: $(stock --timeout 40 "$AT"' at "AT+QCFG=\"usbcfg\"" | grep usbcfg\",; ping -c 2 -W 3 1.1.1.1 >/dev/null && echo data-ok || echo no-data' | tr -d '\r' | tr '\n' ' ')"

# ---- back to OpenWrt ----
bash notes/tools/modem_visit.sh back
say "=== efs2 visit done"

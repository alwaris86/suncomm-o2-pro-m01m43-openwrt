#!/bin/sh
# S3: boot OUR kernel (from the build-5 initramfs .itb) in qemu-system-aarch64 "virt" with QEMU's own DTB.
# Our kernel only has the Qualcomm MSM serial driver (QEMU has no model of it), so it runs without a visible
# console. After a fixed time we save guest RAM through the QEMU monitor and read the kernel log text
# (printk ring buffer) and procd messages straight out of memory.
# Runs in debian:bookworm-slim. Mounts: /img (images, ro), /out (results).
set -u
apt-get -qq update >/dev/null && apt-get -qq install -y --no-install-recommends qemu-system-arm u-boot-tools binutils socat >/dev/null 2>&1
ITB=$(ls /img/*initramfs-uImage.itb | head -1)
dumpimage -l "$ITB" > /out/itb_list.txt
KIDX=$(awk '/^ Image [0-9]+/ {i=$2; gsub(/[()]/,"",i)} /Type: *Kernel Image/ {print i; exit}' /out/itb_list.txt)
dumpimage -T flat_dt -p "${KIDX:-0}" -o /tmp/kernel.bin "$ITB" >/dev/null
file_type=$(od -An -tx1 -N2 /tmp/kernel.bin | tr -d ' ')
if [ "$file_type" = "1f8b" ]; then gunzip -c /tmp/kernel.bin > /tmp/Image 2>/dev/null || zcat /tmp/kernel.bin > /tmp/Image; else cp /tmp/kernel.bin /tmp/Image; fi
# arm64 Image header: magic "ARMd" at offset 0x38
echo "kernel part $KIDX: $(stat -c %s /tmp/kernel.bin) B packed, $(stat -c %s /tmp/Image) B Image, magic: $(dd if=/tmp/Image bs=1 skip=56 count=4 2>/dev/null)" > /out/s3_result.txt

T=${T:-150}
qemu-system-aarch64 -M virt -cpu cortex-a53 -smp 2 -m 512 -nographic -serial none -nic none \
	-monitor unix:/tmp/mon,server,nowait -kernel /tmp/Image \
	-append "console=ttyMSM0,115200n8 earlycon loglevel=8" > /out/qemu_stdout.txt 2>&1 &
QP=$!
sleep "$T"
(echo "pmemsave 0x40000000 0x20000000 \"/tmp/mem.bin\""; sleep 60) | socat -t 5 - unix-connect:/tmp/mon > /out/pmem_reply.txt 2>&1; ls -l /tmp/mem.bin >> /out/pmem_reply.txt 2>&1; df -h /tmp >> /out/pmem_reply.txt
sleep 5
echo "info registers" | socat - unix-connect:/tmp/mon > /out/qemu_regs.txt 2>&1
echo quit | socat - unix-connect:/tmp/mon >/dev/null 2>&1; sleep 1; kill $QP 2>/dev/null
echo "ran ${T}s, RAM dump $(stat -c %s /tmp/mem.bin 2>/dev/null) B" >> /out/s3_result.txt

strings -n 6 /tmp/mem.bin | grep -v "%" > /tmp/str.txt; grep -E "Booting Linux on physical CPU 0x|Machine model: [a-z]|Memory: [0-9]|smp: Brought up [0-9]|Run /init as|procd: -|Kernel panic - not syncing: [A-Za-z]|Unable to handle kernel [a-z]|Internal error: [A-Z]|Freeing unused kernel memory: [0-9]|Trying to unpack|Unpacking initramfs|CPU features: detected: [A-Z]|psci: PSCIv[0-9]|Kernel command line|clocksource|sched_clock|rcu: |Hardware name: [A-Z]|Call trace|  [a-z_0-9.]++0x" /tmp/str.txt | head -400 > /out/s3_real_log.txt
grep -E "Linux version 6\.|Booting Linux on physical CPU|Machine model|psci:|CPU features|smp: Brought up|Memory: [0-9]+K|Unpacking initramfs|Freeing initrd|Freeing unused kernel memory|Run /init|procd: |init: |Kernel panic|Unable to handle|Oops|BUG:|Internal error|rcu: INFO|soft lockup|Hardware name" /tmp/str.txt \
	| sed 's/[^[:print:]]//g' | awk '!seen[$0]++' | head -120 > /out/s3_kernel_log.txt
echo "--- markers found:" >> /out/s3_result.txt
for m in "Linux version 6.18" "Booting Linux on physical CPU" "smp: Brought up" "Unpacking initramfs" "Freeing unused kernel memory" "Run /init" "procd: " "Kernel panic" "Oops"; do
	printf '%-32s %s\n' "$m" "$(grep -c -F "$m" /out/s3_kernel_log.txt)" >> /out/s3_result.txt
done
cat /out/s3_result.txt

#!/bin/bash
# Auto-queue: wait for the final-image test build, free Docker VM memory, then run the QEMU software test.
set -u
# keep the PC awake for the whole queue (max 2 h), then release
powershell.exe -NoProfile -Command "Add-Type -TypeDefinition 'using System;using System.Runtime.InteropServices;public static class A{[DllImport(\"kernel32.dll\")]public static extern uint SetThreadExecutionState(uint f);}'; [A]::SetThreadExecutionState([uint32]2147483649) | Out-Null; Start-Sleep -Seconds 7200" &
AWAKE=$!
R=/f/p-suncomm/recon
docker wait openwrt-build-final >/dev/null 2>&1
echo "$(date '+%F %T') final build container ended: $(grep -E 'FINAL TEST BUILD|missing after' $R/openwrt_build_main/build_final_test.log | tail -2 | tr '\n' ' ')"
docker run --rm --privileged alpine sh -c 'sync; echo 3 > /proc/sys/vm/drop_caches' >/dev/null 2>&1
MSYS_NO_PATHCONV=1 docker run --rm --memory 768m -e DEBIAN_FRONTEND=noninteractive -v "F:/p-suncomm/build/port:/port:ro" -v "F:/p-suncomm/notes/tools/docker:/s:ro" \
  -v "F:/p-suncomm/recon/qemu_openwrt_test:/out" debian:bookworm-slim bash -c \
  'apt-get -qq update >/dev/null && apt-get -qq install -y --no-install-recommends qemu-system-arm python3-pexpect ca-certificates >/dev/null 2>&1 && python3 /s/qemu_openwrt_test.py' \
  > $R/qemu_openwrt_test/run.txt 2>&1
echo "$(date '+%F %T') QEMU test ended: $(tail -1 $R/qemu_openwrt_test/run.txt)"
kill $AWAKE 2>/dev/null

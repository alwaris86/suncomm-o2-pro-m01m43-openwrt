#!/bin/bash
# TEST build of the FINAL (to-be-flashed) image = RAM-test config (openwrt_build.sh) + final-image/features.config.
# Run only after openwrt_build.sh has prepared the tree (board files, patches 950-954, DTS) in volume openwrt-main.
# Output: /out/images_final_test/ (does NOT touch /out/images). The next openwrt_build.sh run rewrites .config itself.
set -euo pipefail
LOG=/out/build_final_test.log
log() { echo "$(date '+%F %T') $*" | tee -a "$LOG"; }
cd /work/openwrt
log "final-image test build: base config + features.config"
# Base = the RAM-test config block from openwrt_build.sh (same CFG heredoc)
sed -n "/^cat > .config <<'CFG'/,/^CFG$/p" /scripts/openwrt_build.sh | sed '1d;$d' > .config
cat /port/openwrt-port/final-image/features.config >> .config
make defconfig >>"$LOG" 2>&1
log "checking that every requested package survived defconfig"
missing=0
for p in $(grep -E '^CONFIG_PACKAGE_[A-Za-z0-9_.+-]+=y' /port/openwrt-port/final-image/features.config | sed 's/=y//'); do
    grep -q "^$p=y" .config || { log "MISSING after defconfig: $p"; missing=$((missing+1)); }
done
log "packages missing after defconfig: $missing"
make -j2 download >>"$LOG" 2>&1 || make -j1 download >>"$LOG" 2>&1
if make -j2 >>"$LOG" 2>&1; then log "FINAL TEST BUILD OK"; else log "FINAL TEST BUILD FAILED (see log)"; fi
mkdir -p /out/images_final_test
cp -a bin/targets/qualcommax/ipq50xx/*suncomm* /out/images_final_test/ 2>/dev/null || true
ls -la /out/images_final_test | tee -a "$LOG"
log "done"

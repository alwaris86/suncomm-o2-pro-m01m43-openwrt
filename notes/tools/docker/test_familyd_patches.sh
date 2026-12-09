#!/bin/sh
# Test whether the RTL8367D (family D, RTL8367S-VB 0x6642) patches apply on top of OpenWrt main's
# rtl8365mb patch stack (Linux v6.18 + generic backport/pending/hack-6.18, realtek driver files only).
# /fd = notes/openwrt-port/patches-family-d (read-only), /out = results. Light job (sparse clones).
set -u
cd /tmp
log() { echo "$*" | tee -a /out/familyd_apply.log; }
: > /out/familyd_apply.log
command -v patch >/dev/null || (apt-get -qq update && apt-get -qq install -y patch >/dev/null 2>&1)
command -v patch >/dev/null || { log "ERROR: GNU patch not available"; exit 2; }
log "patch: $(patch --version | head -1)"
git clone -q --depth 1 --branch v6.18 --filter=blob:none --sparse https://github.com/torvalds/linux.git linux
(cd linux && git sparse-checkout set drivers/net/dsa/realtek include/linux include/net >/dev/null 2>&1)
git clone -q --depth 1 --branch main --filter=blob:none --sparse https://github.com/openwrt/openwrt.git openwrt
(cd openwrt && git sparse-checkout set target/linux/generic >/dev/null 2>&1)
log "openwrt main $(cd openwrt && git log -1 --format='%h %cd')"
cd linux; git config user.email t@t; git config user.name t; git add -A >/dev/null; git commit -qm base >/dev/null
for dir in backport-6.18 pending-6.18 hack-6.18; do
  for p in ../openwrt/target/linux/generic/$dir/*.patch; do
    grep -q '^+++ b/drivers/net/dsa/realtek/' "$p" || continue
    # GNU patch handles git renames; hunks for files outside the sparse checkout are just skipped
    patch -p1 -f -s < "$p" > /tmp/e 2>&1
    rej=$(grep -c FAILED /tmp/e)
    log "main rejects=$rej $dir/$(basename $p)"
    [ "$rej" = 0 ] || grep FAILED /tmp/e | head -3 | tee -a /out/familyd_apply.log
  done
done
git add -A >/dev/null; git commit -qm main-stack >/dev/null
for p in /fd/*.patch; do
  patch -p1 -f --dry-run < "$p" > /tmp/e 2>&1
  if ! grep -q FAILED /tmp/e; then patch -p1 -f -s < "$p" >/dev/null; log "FAMILY-D OK   $(basename $p)"
  else log "FAMILY-D FAIL $(basename $p):"; sed 's/^/    /' /tmp/e | head -25 | tee -a /out/familyd_apply.log; fi
done
git add -A >/dev/null; git diff --cached --stat HEAD | tail -3 | tee -a /out/familyd_apply.log
ls drivers/net/dsa/realtek/ | tee -a /out/familyd_apply.log

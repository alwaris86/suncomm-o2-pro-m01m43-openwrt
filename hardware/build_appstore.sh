#!/bin/bash
# App store ("frozen feed") for the last image build: bash hardware/build_appstore.sh
# Output recon/openwrt_build_main/appstore/<id>/ (signed packages.adb + .apk), log recon/openwrt_build_main/build_appstore.log
set -e
cd "$(dirname "$0")/.."
ROOT=$(pwd -W 2>/dev/null || pwd)
export MSYS_NO_PATHCONV=1
docker rm openwrt-build-appstore >/dev/null 2>&1 || true
docker run -d --name openwrt-build-appstore -v openwrt-nss:/work -v "$ROOT/hardware/90-system/config:/cfg:ro" \
  -v "$ROOT/notes/tools/docker:/scripts:ro" -v "$ROOT/recon/openwrt_build_main:/out" \
  suncomm-openwrt-build bash /scripts/build_appstore.sh >/dev/null
echo "app store build started (container openwrt-build-appstore); log: recon/openwrt_build_main/build_appstore.log"
docker wait openwrt-build-appstore
grep -E 'APP STORE OK|REFUSE|not in the sources|failed:' recon/openwrt_build_main/build_appstore.log | tail -5

#!/bin/bash
# Build the NSS image from the hardware parts (Git Bash on Windows, or Linux).
#   bash hardware/build_nss.sh            normal (final) image
#   LOADTEST=1 / OCTEST=1 / WEBTEST=1     test variants (see notes/tools/docker/openwrt_build_nss.sh)
#   PUBLIC=1                              release image for everyone: no private inputs (recon/firstboot is not even
#                                         mounted); Wi-Fi name/password + board data come from the router's Suncomm half
# Steps: 1) hardware/assemble.py writes build/port/  2) Docker build reads it as /port (read-only)
# Private inputs stay in recon/ (never in git): recon/firstboot (Wi-Fi, Tailscale), recon/bdf/out (Wi-Fi board data).
set -e
# Windows itself sets PUBLIC=C:\Users\Public: only PUBLIC=1 means a public build (2026-12-12)
[ "${PUBLIC:-}" = 1 ] || unset PUBLIC
cd "$(dirname "$0")/.."
ROOT=$(pwd -W 2>/dev/null || pwd)
export MSYS_NO_PATHCONV=1
python hardware/assemble.py
docker rm openwrt-build-nss >/dev/null 2>&1 || true
FBDIR="$ROOT/recon/firstboot"
if [ -n "${PUBLIC:-}" ]; then FBDIR="$ROOT/build/empty"; mkdir -p build/empty; fi
docker run -d --name openwrt-build-nss -e LOADTEST -e OCTEST -e WEBTEST -e PUBLIC \
  -v openwrt-nss:/work -v "$ROOT/build/port:/port:ro" -v "$ROOT/notes/tools/docker:/scripts:ro" \
  -v "$ROOT/recon/bdf/out:/bdf:ro" -v "$FBDIR:/firstboot:ro" -v "$ROOT/recon/openwrt_build_main:/out" \
  suncomm-openwrt-build bash /scripts/openwrt_build_nss.sh >/dev/null
echo "build started (container openwrt-build-nss); log: recon/openwrt_build_main/build_nss.log"
docker wait openwrt-build-nss
grep -E 'NSS BUILD|MANIFEST MISSING|CONFIG MISSING|REFUSE' recon/openwrt_build_main/build_nss.log | tail -5

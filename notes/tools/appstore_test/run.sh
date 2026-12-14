#!/bin/bash
# PC test of the app store tool + its web page (System > App store), in an emulated copy of a built image. Never touches the router.
#   bash notes/tools/appstore_test/run.sh recon/openwrt_build_main/images_rc1_candidate_20261214
# Needs: Docker (image suncomm-openwrt-build, volume openwrt-nss), internet, Python + playwright, Microsoft Edge. Screenshots: build/appstore_test/
set -e
export MSYS_NO_PATHCONV=1
IMG=$(cd "$1" && (pwd -W 2>/dev/null || pwd)); cd "$(dirname "$0")/../../.."; ROOT=$(pwd -W 2>/dev/null || pwd)
W=build/appstore_test; TAG=suncomm-rootfs-test:local; rm -rf $W; mkdir -p $W/new
trap 'docker rm -f appstore-web >/dev/null 2>&1; docker rmi $TAG >/dev/null 2>&1; rm -f $W/rootfs.tar' EXIT
docker run --rm -v openwrt-nss:/work:ro -v "$IMG:/i:ro" -v "$ROOT/$W:/o" suncomm-openwrt-build bash -ec '
	cd /tmp; tar -xf /i/*sysupgrade.bin; U=$(ls /work/openwrt/staging_dir/host/bin/unsquashfs* | head -1)
	$U -d r sysupgrade-*/root >/dev/null 2>&1 || [ -s r/etc/apk/world ]; tar -C r -cf /o/rootfs.tar .'
docker import --platform linux/arm64 $W/rootfs.tar $TAG >/dev/null
(cd hardware/90-system/files/main && tar -cf - $(find . -type f -name '*appstore*')) | tar -xf - -C $W/new
RUN="--platform linux/arm64 -v $ROOT/notes/tools/appstore_test:/t:ro -v $ROOT/$W/new:/new:ro"
docker run --rm $RUN $TAG /bin/sh /t/tool_test.sh
docker run -d --name appstore-web -p 127.0.0.1:18080:80 $RUN $TAG /bin/sh /t/web.sh >/dev/null
sleep 15; python notes/tools/appstore_test/ui_test.py

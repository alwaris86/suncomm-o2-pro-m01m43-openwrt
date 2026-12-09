#!/bin/sh
# Build "toolbox 2" for the router (Alpine 3.20 armv7, run inside: docker run --platform linux/arm/v7 alpine:3.20)
# Output: /out/alpine_toolbox2_armv7.tar.gz + package list. Runs on the router from /tmp/alpine2 via the
# Alpine loader (like toolbox 1). Nothing here touches the router.
set -u
WANT="pciutils mtd-utils-nor mtd-utils-misc htop iotop-c python3 iw iproute2-ss iproute2-minimal procps-ng lsof curl ca-certificates sysstat ethtool"
echo "== availability"
apk update >/dev/null 2>&1
OK=""
for p in $WANT; do
    if apk search -x "$p" 2>/dev/null | grep -q "^$p-[0-9]"; then OK="$OK $p"; echo "  yes $p"; else echo "  NO  $p"; fi
done
mkdir -p /r
apk add --no-cache --root /r --initdb --keys-dir /etc/apk/keys --repositories-file /etc/apk/repositories \
    alpine-baselayout-data musl busybox $OK > /out/alpine_toolbox2_apk.log 2>&1
echo "apk exit $?"
apk --root /r info -v 2>/dev/null | sort > /out/alpine_toolbox2_packages.txt
du -sh /r
cd /r && tar -czf /out/alpine_toolbox2_armv7.tar.gz . && ls -la /out/alpine_toolbox2_armv7.tar.gz

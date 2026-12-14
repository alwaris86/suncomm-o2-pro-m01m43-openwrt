#!/bin/bash
# App store ("frozen feed") for the image built in the same tree (volume openwrt-nss): builds the apps in
# /cfg/appstore.list from the SAME sources and feeds as the image, then exports a signed apk feed.
#   /work = volume openwrt-nss (after an image build), /cfg = hardware/90-system/config (ro), /out = recon/openwrt_build_main
# Safety: the image's own selection (=y) and the kernel fingerprint must not change; .config is restored at the end.
set -euo pipefail
LOG=/out/build_appstore.log; : > "$LOG"
log() { echo "$(date '+%F %T') $*" | tee -a "$LOG"; }
cd /work/openwrt
REV=$(./scripts/getver.sh)
FEEDS=$(for f in feeds/*/; do git -C "$f" rev-parse HEAD 2>/dev/null; done | sha256sum | cut -c1-8)
ID="$REV-$FEEDS"
VM0=$(cat build_dir/target-*/linux-qualcommax_ipq50xx/linux-*/.vermagic)
log "=== app store for tree $REV, feeds $FEEDS, kernel $VM0"
cp .config /tmp/config.image
trap 'cp /tmp/config.image .config; log "image .config restored"' EXIT
grep '=y$' .config | sort > /tmp/y.before
n=0; while read -r p; do case "$p" in ''|\#*) continue;; esac
	grep -q "^CONFIG_PACKAGE_$p=y" .config || { echo "CONFIG_PACKAGE_$p=m" >> .config; n=$((n+1)); }
done < /cfg/appstore.list
make defconfig >> "$LOG" 2>&1
grep '=y$' .config | sort > /tmp/y.after
# new apps may add their OWN options (=y); the image's selection must not change: nothing removed, no new built-in
# package, kernel, target, BusyBox, libc or signing option
gone=$(comm -23 /tmp/y.before /tmp/y.after)
# image packages = the manifest of the last image build (public or normal, whichever is newer)
MAN=$(ls -t /out/images_nss_public/*.manifest /out/images_nss/*.manifest 2>/dev/null | head -1)
[ -f "$MAN" ] || { log "REFUSE: no image manifest"; exit 1; }
cut -d' ' -f1 "$MAN" | sort -u > /tmp/img.pkgs
new_img=$(comm -13 /tmp/y.before /tmp/y.after | while read -r l; do
	case "$l" in
	CONFIG_KERNEL_*|CONFIG_TARGET_*|CONFIG_BUSYBOX_*|CONFIG_LIBC*|CONFIG_USE_*|CONFIG_SIGNED*|CONFIG_ALL*) echo "$l";;
	CONFIG_PACKAGE_*) x=${l#CONFIG_PACKAGE_}; x=${x%=y}
		while read -r ip; do [ "$x" = "$ip" ] || [ "${x#"$ip"_}" != "$x" ] && { echo "$l (image package $ip)"; break; }; done < /tmp/img.pkgs;;
	esac; done)
log "image manifest: $MAN ($(wc -l < /tmp/img.pkgs) packages)"
if [ -n "$gone$new_img" ]; then log "REFUSE: the app list changes the image selection:"; echo "$gone$new_img" | head -20 | tee -a "$LOG"; exit 1; fi
log "app-only options added: $(comm -13 /tmp/y.before /tmp/y.after | wc -l)"
missing=""; while read -r p; do case "$p" in ''|\#*) continue;; esac
	grep -qE "^CONFIG_PACKAGE_$p=(y|m)" .config || missing="$missing $p"; done < /cfg/appstore.list
log "selected $n new apps; not in the sources:${missing:- none}"
log "packages to build (m): $(grep -c '^CONFIG_PACKAGE_.*=m$' .config)"
make -j"$(nproc)" download >> "$LOG" 2>&1 || make -j1 download >> "$LOG" 2>&1 || true
make -j"$(nproc)" IGNORE_ERRORS=m package/compile >> "$LOG" 2>&1 || log "package/compile returned an error (failed packages are skipped)"
log "failed: $(grep -oE 'ERROR: package/[^ ]+ failed' "$LOG" | sort -u | tr -s '[:space:]' ' ')"
VM1=$(cat build_dir/target-*/linux-qualcommax_ipq50xx/linux-*/.vermagic)
[ "$VM0" = "$VM1" ] || { log "REFUSE: kernel fingerprint changed ($VM0 -> $VM1)"; exit 1; }
# export: every app + library package built from these sources (bin/packages/<arch>/<feed>/), one flat folder.
# Not exported: base-files (carries the image's own files), kmods (driver store) and our board's NSS feed internals.
O=/out/appstore/$ID; rm -rf "$O"; mkdir -p "$O"
for f in bin/packages/*/*/*.apk; do b=${f##*/}
	case "$b" in base-files-*|kmod-*) continue;; esac
	cp -a "$f" "$O/"; done
( cd "$O" && /work/openwrt/staging_dir/host/bin/apk mkndx --root /work/openwrt --keys-dir /work/openwrt --allow-untrusted \
	--sign /work/openwrt/private-key.pem --output packages.adb *.apk >> "$LOG" 2>&1 )
echo "$ID" > "$O/APPSTORE_ID"; echo "$VM0" > "$O/KERNEL_VERMAGIC"
log "APP STORE OK: $ID, $(ls "$O"/*.apk | wc -l) packages, $(du -sh "$O" | cut -f1)"

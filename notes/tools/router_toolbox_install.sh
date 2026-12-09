#!/bin/sh
# Re-install the RAM-only toolbox on the router (it disappears on every router restart).
# Run from F:\p-suncomm in Git Bash:  sh notes/tools/router_toolbox_install.sh
# Puts BusyBox 1.36.1 at /tmp/tools/busybox and Alpine 3.20 tools under /tmp/alpine,
# with /tmp/tools/arun as the launcher:  /tmp/tools/arun /tmp/alpine/usr/bin/tcpdump ...
# Nothing is written to flash.
set -e
cd "$(dirname "$0")/../.."
T=recon/router_tools
sha256sum -c "$T/SHA256SUMS"
MSYS_NO_PATHCONV=1 python notes/tools/router_put.py "$T/busybox-1.36-armv7-static" /tmp/tools/busybox --exec
MSYS_NO_PATHCONV=1 python notes/tools/router_put.py "$T/alpine_toolbox_armv7.tar.gz" /tmp/tools/alpine_toolbox_armv7.tar.gz
python suncomm_run.py --allow-write --timeout 120 'mkdir -p /tmp/alpine && /tmp/tools/busybox tar -xzf /tmp/tools/alpine_toolbox_armv7.tar.gz -C /tmp/alpine && rm /tmp/tools/alpine_toolbox_armv7.tar.gz; printf "#!/bin/sh\nA=/tmp/alpine\nexec \$A/lib/ld-musl-armhf.so.1 --library-path \$A/lib:\$A/usr/lib \"\$@\"\n" > /tmp/tools/arun; /tmp/tools/busybox chmod 755 /tmp/tools/arun; /tmp/tools/arun /tmp/alpine/usr/bin/tcpdump --version 2>&1 | head -1; df -h /tmp | tail -1'
# Toolbox 2 (lspci, iw, ss, mpstat, ps, curl+OpenSSL3, python3, htop, lsof …) streamed into /tmp/alpine2, launcher /tmp/tools/arun2
MSYS_NO_PATHCONV=1 python notes/tools/router_put.py "$T/alpine_toolbox2_armv7.tar.gz" /tmp/alpine2 --untar
python suncomm_run.py --allow-write 'printf "#!/bin/sh\nA=/tmp/alpine2\nexec \$A/lib/ld-musl-armhf.so.1 --library-path \$A/lib:\$A/usr/lib \"\$@\"\n" > /tmp/tools/arun2; /tmp/tools/busybox chmod 755 /tmp/tools/arun2; printf "#!/bin/sh\nexec /tmp/tools/arun /tmp/alpine/usr/sbin/mtr-packet \"\$@\"\n" > /tmp/tools/mtr-packet; /tmp/tools/busybox chmod 755 /tmp/tools/mtr-packet; /tmp/tools/arun2 /tmp/alpine2/usr/bin/lspci --version; free -m | sed -n 2p'

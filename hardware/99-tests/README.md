# 99 · Test tools (not in normal images)

| File | Used by |
|---|---|
| `files/main/usr/sbin/suncomm-loadtest`, `files/nss/etc/suncomm-loadtest.*` | `LOADTEST=1` builds: timed load test, then back to Suncomm |
| `files/nss/…suncomm-octest` | `OCTEST=1`: overclock ladder (found the 1296 MHz limit) |
| `files/nss/…suncomm-webtest` | `WEBTEST=1`: Speed tuning page test through LuCI's own API |
| `patches/990-TEST-ONLY-regmap-debugfs-write.patch` | register-write test builds only |
| `config/*.config` | test tools kept in the image: ip-full, veth, ethtool, iperf3 |

Normal builds remove the test triggers (see `notes/tools/docker/openwrt_build_nss.sh`).

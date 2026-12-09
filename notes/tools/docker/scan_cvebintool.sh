#!/bin/sh
# cve-bin-tool on the stock rootfs program folders (read-only). Database cached in /cache (docker volume).
set -u
python3 -m venv /opt/cbt >/dev/null 2>&1 && /opt/cbt/bin/pip install -q --no-cache-dir "git+https://github.com/intel/cve-bin-tool.git" >/out/cvebintool_install.log 2>&1
mkdir -p /scan && for d in bin sbin usr/bin usr/sbin lib usr/lib; do mkdir -p /scan/$d; cp -a /fs/$d/. /scan/$d/ 2>/dev/null; done
/opt/cbt/bin/cve-bin-tool --version > /out/cvebintool_version.txt 2>&1
export PATH="/opt/cbt/bin:$PATH"
# 2026-11-29 history: run 1 gsutil missing (exit 21); run 2 OSV ran out of memory (exit 137);
# run 3 json-mirror gave an empty database (exit 33) and the cache was never kept (tool uses $HOME/.cache).
# Run 4: api2 failed — 3.4 reads an NVD dashboard URL that now returns HTML (ContentTypeError).
# Run 5: development version from GitHub main, same options.
export HOME=/cache
/opt/cbt/bin/cve-bin-tool -n api2 --disable-data-source "OSV,GAD,REDHAT,EPSS" -u now -f csv -o /out/cvebintool_stock_3.4.2.csv /scan > /out/cvebintool_run.log 2>&1
echo "exit $?" >> /out/cvebintool_run.log

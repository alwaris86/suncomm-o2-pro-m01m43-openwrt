#!/bin/sh
# Inspect the cve-bin-tool cache and test the data servers it needs.
du -sh /cache 2>/dev/null
find /cache -maxdepth 3 | head -12
for u in https://cveb.in/ \
         "https://services.nvd.nist.gov/rest/json/cves/2.0?resultsPerPage=1" \
         https://epss.cyentia.com/epss_scores-current.csv.gz \
         https://nvd.nist.gov/feeds/json/cve/1.1/nvdcve-1.1-2024.meta; do
    printf '%s -> ' "$u"
    curl -s -o /dev/null -w '%{http_code} %{size_download}B %{time_total}s\n' --max-time 30 -r 0-1000 "$u"
done

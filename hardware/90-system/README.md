# 90 · System software (not a hardware part)

Everything that is not tied to one chip.

| File | What it does |
|---|---|
| `files/main/etc/uci-defaults/99-suncomm-firstboot` | first-start settings: LAN 192.168.100.1/24, DHCP, Wi-Fi names/security (placeholders filled at build), IPv6 /64, time zone, HTTPS, temporary password `admin` |
| `files/main/usr/sbin/suncomm-selftest` | ~24 checks (LAN, Wi-Fi, 5G, IPv6, password …) |
| `suncomm-diag` (init + script) | black box: records problems, repairs the 5G link, returns to Suncomm if it can't |
| `files/nss/…97-suncomm-tailscale`, `suncomm-tailscale-prefs` | Tailscale interface/firewall zone; re-applies routes at every start |
| `files/nss/…96-suncomm-feeds` | removes the non-existent "nss" package source |
| `files/nss/…98-suncomm-version` | version label on the status page |
| `files/nss/…90-suncomm-after-timesync` | after the first time sync: reload Adblock (and nlbwmon if present) |
| `config/main.config` | apps: SQM, watchcat, DNS over HTTPS, statistics, HTTPS web page, Adblock, Tailscale, tools, driver store (ALL_KMODS) |
| `config/nss.config` | Tailscale page; Bandwidth Monitor off on NSS |

Splitting `99-suncomm-firstboot` per part (Wi-Fi, network, modem) is a later step.

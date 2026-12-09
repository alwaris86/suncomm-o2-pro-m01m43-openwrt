# Security and privacy policy

## Reporting
If you find **private data** in this repository (IMEI, ICCID, IMSI, passwords, Wi-Fi keys, VPN or Tailscale keys,
full MAC addresses, public IP addresses, serial numbers) or an instruction that could **damage a router**, please do
**not** open a public issue with the details. Use GitHub's private
[security advisory](https://github.com/alwaris86/suncomm-o2-pro-m01m43-openwrt/security/advisories/new) form instead.
It will be handled as soon as possible.

## What this project never publishes
- Flash backups, calibration data (`0:ART`), identity data (`ledeinfo`), firmware images or test images that
  contain personal settings.
- Secrets of any kind. Example values in the docs are masked (e.g. `58:48:xx:xx:xx:xx`, `<tailscale-ip>`).

## Safety of the procedures
All procedures here were developed on one router with a full, verified flash backup. The boot chip (NOR) of this
board has **no spare copy**; a wrong write can make the router unbootable without an SPI programmer. Every write in
the tools is guarded (device, size, checksum), verified by read-back and has a documented undo — but you use them
**at your own risk** (see the GPL-2.0 "NO WARRANTY" section in [LICENSE](LICENSE)).

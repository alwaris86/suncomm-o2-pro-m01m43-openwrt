# IPv6 for LAN devices on OpenWrt (Suncomm O2 Pro (M01M43), 5G)

Written 2026-11-29 for the final image. **Nothing here has been run yet.** Everything is applied only on OpenWrt (RAM test E11 or after the flash), each step with the owner's yes. The stock router is not touched.

## In plain English
Your operator gives the router **one /64 block** of IPv6 addresses (for example `2402:b400:xxxx:xxxx::/64`). Your phones and PCs need addresses from that block, and the router must know that replies for those addresses go to the LAN, not back to the modem.

On stock, this failed: the devices got addresses, but the router sent the replies back to the modem. There are three ways to fix it on OpenWrt. Try them in this order and keep the first one that works:

| # | Method | Devices get | Good | Weak point |
|---|---|---|---|---|
| 1 | **Prefix on LAN** ("server" mode with the carrier /64) | real public IPv6 | simplest, no tricks, standard for 3GPP (RFC 7278) | depends on the modem protocol passing the /64 as a prefix (the code says it does, see below) |
| 2 | **Relay** (odhcpd relay) | real public IPv6 | The owner's first choice; same as the stock test | the router must learn every device (see "why stock failed"); may need the same fix again |
| 3 | **NAT66** (fallback) | private `fd..` address, translated | always works | not "real" IPv6 end-to-end (like IPv4 NAT) |

Names used below:
- `wwan` = the OpenWrt interface for the modem (`proto modemmanager` in the final image). Check the real name with `ifstatus wwan`. With the "static" IPv6 method (MBIM/QMI), ModemManager puts IPv6 on `wwan` itself. With the "dhcp" method, it creates `wwan_6`. `ifstatus wwan_6` tells which one you have.
- The firewall zone `wan` must list both: `uci add_list firewall.@zone[1].network='wwan'` / `'wwan_6'` (check `uci show firewall | grep zone`).
- The IPv6 TTL fix is already in the image: `/etc/nftables.d/10-suncomm-ttl.nft` sets hop limit 64 on `wwan*` (not ICMPv6). Keep it for every method.

---

## Why the stock 2016 odhcpd failed (evidence)
Stock test 2026-11-29 (`recon/ipv6_test_20261129/`, findings "IPv6 relay test on stock"):
- The relayed RA worked: the PC got `2402:…` by SLAAC.
- The router had only `2402:…::/64 dev rmnet_mhi0.1` (and its own /128 on br-lan). It had **no /128 route for any client on br-lan**, and `ip -6 neigh show proxy` was empty.
- **The neighbour table on br-lan held only link-local entries** (`fe80::… lladdr … STALE/REACHABLE`), with no client `2402:…` address (`diag1.txt`).
- odhcpd version `2016-10-09-801cfeea…`, modem link `rmnet_mhi0.1` = `NOARP` (raw IP).

How odhcpd's NDP relay learns a client. The code below is **current odhcpd** (`src/ndp.c`, version 2026-11-28 `bbba3f7c`, the one in our OpenWrt main build; copy in `recon/agent_20261129/odhcpd_src/ndp.c`):
1. **A route is only added from a kernel neighbour entry.** `ndp_netevent_cb()`, lines 286–302: on `NETEV_NEIGH6_ADD` for a relay interface, in state REACHABLE/STALE/DELAY/PROBE/PERMANENT/NOARP, it calls `setup_addr_for_relaying()` (proxy-NDP entry on the other relay interfaces) and `setup_route()` → `netlink_setup_route(addr, 128, iface, …, 1024)` (lines 436–437, when `ndproxy_routing`/`learn_routes` = 1, the default).
2. **A neighbour solicitation (NS) arriving on the master (wan) side** makes odhcpd ping the target on the LAN (`handle_solicit()`, lines 407–411). The kernel then resolves the client on br-lan, which creates the neighbour entry, then rule 1 applies. On a raw-IP modem link (NOARP), the operator never sends an NS, so **this trigger never fires**.
3. **A DAD NS from a client on the LAN** (`ns_is_dad`, line 374) does **not** add a route. It only pings the target on the *other* relay interfaces (`iface != c`, line 408), i.e. towards the modem. So the claim "newer odhcpd learns clients from DAD on the LAN side" (findings, stock test) is **not accurate**. The correct statement: modern odhcpd learns a client only when the **kernel** has a neighbour entry for the client's global address on br-lan (rule 1).
4. Relayed RAs have the on-link flag cleared (`router.c` lines 1333–1334: "relayed == not on-link"). So clients send everything through the router, and their neighbour solicitation for the router usually carries their **global** source address. The kernel then creates a STALE entry for that address, and rule 1 adds the /128 route. Linux clients do this; Windows did not on stock (only `fe80::` entries were seen).

**Conclusion:** stock and modern odhcpd use the same mechanism (kernel neighbour entries). Relay on a raw-IP 5G link works only if the clients make the kernel learn their global address. That is not guaranteed (stock proves it can fail with Windows). That is why **method 1 is listed first**: it needs no learning at all.

Why method 1 should work. These are lines in our build tree. Copies: `recon/agent_20261129/proto_ipv6_names.txt`.
- ModemManager proto (`feeds/packages/net/modemmanager/files/lib/netifd/proto/modemmanager.sh`, `modemmanager_connected_method_static_ipv6`, lines 244–245):
  - `proto_add_ipv6_address "${address}" "128"` puts only a /128 on the modem link (no /64 on-link route there, unlike stock).
  - `proto_add_ipv6_prefix "${address}/${prefix}"` hands the /64 to netifd as a **prefix** that LAN can use.
- umbim proto (`package/network/utils/umbim/files/lib/netifd/proto/mbim.sh`, lines 281–291): `ip6addr` + `ip6prefix` with the modem's address = the same idea.
- 3GPP gives the whole /64 to the device. Extending it to a LAN is the standard trick (RFC 7278).

---

## Method 1 — carrier /64 on the LAN (server mode) — try first
```sh
# LAN takes the /64 the modem protocol published as a prefix
uci set network.lan.ip6assign='64'
uci set network.lan.ip6ifaceid='::1'
# odhcpd serves LAN itself (SLAAC + stateless DHCPv6)
uci set dhcp.lan.ra='server'
uci set dhcp.lan.dhcpv6='server'
uci set dhcp.lan.ra_flags='other-config'
uci set dhcp.lan.ndp='disabled'
# no relay sections
uci -q delete dhcp.wwan
uci commit network; uci commit dhcp
service network reload; service odhcpd restart
```
Check:
- `ifstatus wwan | jsonfilter -e '@["ipv6-prefix"]'` shows the `2402:…/64` prefix. If it is empty, method 1 cannot work: go to method 2.
- `ip -6 addr show dev br-lan` shows `2402:…::1/64`.
- `ip -6 route | grep 2402` shows `2402:…/64 dev br-lan`, and **no** `/64` on `wwan0` (only the router's /128).

Undo: `uci delete network.lan.ip6assign; uci set dhcp.lan.ra='disabled'; uci set dhcp.lan.dhcpv6='disabled'`, commit, reload.

Note: if the /64 changes on reconnect, netifd re-assigns it automatically. Devices see the new prefix in the next RA; old addresses expire.

## Method 2 — relay (the owner's choice; what was tried on stock)
```sh
uci set dhcp.wwan=dhcp
uci set dhcp.wwan.interface='wwan'      # or 'wwan_6' — the interface that holds the IPv6 address
uci set dhcp.wwan.master='1'
uci set dhcp.wwan.ra='relay'
uci set dhcp.wwan.dhcpv6='relay'
uci set dhcp.wwan.ndp='relay'
uci set dhcp.lan.ra='relay'
uci set dhcp.lan.dhcpv6='relay'
uci set dhcp.lan.ndp='relay'
uci -q delete network.lan.ip6assign     # relay does not assign a prefix
uci commit dhcp; uci commit network
service network reload; service odhcpd restart
```
Optional debug logging (do **not** run `odhcpd -h` or start a second odhcpd): `uci set dhcp.odhcpd.loglevel='7'; uci commit dhcp; service odhcpd restart; logread -f -e odhcpd`. Look for "Learning proxy routing for 2402:… on lan".

Undo: `uci delete dhcp.wwan; uci set dhcp.lan.ra='server'; uci set dhcp.lan.dhcpv6='server'; uci delete dhcp.lan.ndp`, commit, restart.

If devices get addresses but no traffic (same as stock): look at `ip -6 neigh show dev br-lan`. If only `fe80::` entries appear, the learning problem is back. Use method 1 or 3.

## Method 3 — NAT66 (fallback)
```sh
# LAN uses only the private ULA prefix (fd..::/48 from network.globals.ula_prefix, auto-created)
uci set network.lan.ip6assign='64'
uci set network.lan.ip6class='local'
uci set dhcp.lan.ra='server'
uci set dhcp.lan.dhcpv6='server'
uci set dhcp.lan.ra_default='1'          # announce a default route although LAN has only ULA
uci -q delete dhcp.wwan
# masquerade IPv6 on the wan zone (fw4 option)
uci set firewall.@zone[1].masq6='1'      # @zone[1] = wan; check with: uci show firewall.@zone[1].name
# IMPORTANT for ModemManager: its default IPv6 route is source-filtered to the modem's own /64
# (modemmanager.sh line 252). ULA sources would not match it, so turn the filter off:
uci set network.wwan.sourcefilter='0'
uci commit network; uci commit dhcp; uci commit firewall
service network reload; service odhcpd restart; service firewall restart
```
Undo: `uci delete firewall.@zone[1].masq6; uci delete network.lan.ip6class; uci delete dhcp.lan.ra_default; uci delete network.wwan.sourcefilter`, commit, restart.

Note: with NAT66, devices prefer IPv4 over a ULA-only IPv6 for some sites (RFC 6724 rules). That is fine. IPv6-only services still work.

---

## How to test (same for every method)
On the router:
1. `ip -6 addr show dev wwan0` (router's own `2402:…/128` or /64), `ip -6 route show default`.
2. `ip -6 route show dev br-lan` — method 1: one `/64`; method 2: **one /128 per device** (`metric 1024`, added by odhcpd); method 3: the `fd…/64`.
3. `ip -6 neigh show dev br-lan` — global entries for devices (method 2 needs them).
4. `ping6 -c3 ipv6.google.com` from the router itself.
5. Hop limit: `tcpdump -ni wwan0 -c 5 ip6 and not icmp6 -v` → `hlim 64`.

On a PC/phone (WiFi or cable):
1. Windows: `ipconfig` shows a `2402:…` address (methods 1/2) or `fd…` (3), and a default gateway `fe80::…`.
2. `ping -6 ipv6.google.com` → replies.
3. Browser: https://test-ipv6.com → 10/10 (methods 1/2); with NAT66 it shows IPv6 working (the score may be lower).
4. `curl -6 https://api64.ipify.org` → the public IPv6 (method 3 shows the router's address).

Pass criteria for checklist E11: steps router 1–5 and client 1–3 OK for 10 minutes, and IPv4 still fine.

## Proposed change to the plan
E11 order: **method 1 → method 2 → method 3**, instead of "relay → NAT66". Method 1 is new (found in the protocol code on 2026-11-29). It is the cleanest fix for exactly the stock failure. The owner decides.

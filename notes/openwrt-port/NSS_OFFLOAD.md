# Qualcomm NSS hardware offload on the Suncomm O2 Pro (M01M43) — compatibility report (2026-12-01)

## In plain English
The IPQ5018 has a small extra processor (the **NSS core**) that moves network packets so the main CPU does not
have to. Stock Suncomm firmware uses it for everything, **including the 5G modem traffic**. Official OpenWrt does
not use it at all. A community project makes it work on some IPQ5018 routers for cable and Wi-Fi traffic, but
**nobody has made it work for a 5G modem yet**. Today OpenWrt on this router already moves 77–84 Mbit/s over 5G
with the CPU almost idle, so NSS is a "nice to have", not a blocker.

## What stock uses (evidence: unpacked stock 3.4.2 rootfs, live counters 2026-11-29)
| Part | Stock 3.4.2 | Role |
|---|---|---|
| NSS firmware | `lib/firmware/qca-nss0-retail.bin` | program running on the NSS core |
| `qca-nss-drv`, `qca-nss-dp` | loaded (modules.d 31/32) | NSS driver + NSS ethernet data plane |
| `ecm.ko` | present | decides which connections are offloaded |
| **`rmnet_nss.ko`** | **loaded (modules.d 42-rmnet-nss)** | **puts the 5G modem's data (rmnet over PCIe/MHI) on the NSS path** |
| `qca-nss-drv-pppoe/gre/l2tpv2/map-t/pptp/vxlanmgr/lag-mgr` | loaded | tunnel offloads |
| Live counters | n2h 188 M packets / 46.4 GB since boot | NSS really carries the traffic |
| CPU while forwarding 105–194 Mbit/s | peak 21 % busy | findings §D |

## What OpenWrt can do (three levels)
| Level | What | Compatibility | Status for this router |
|---|---|---|---|
| **1 — software flow offloading** (official OpenWrt, `firewall.@defaults[0].flow_offloading=1`) | established connections skip most of the firewall/routing code in the kernel; meant for every interface; the 5G `wwan0` is a raw-IP device (no Ethernet header) → **whether it is offloaded there must be measured** | **fully compatible** (mainline, no blobs) | **recommended for the final image**; test in a run: flowtable counters (`nft list flowtables`) + CPU with 8–16 streams |
| **2 — NSS via the community fork** `kuncy7/openwrt-nss-edma` (branch `c3po-tag-8021q`, feed `kuncy7/nss-packages` branch `ipq50xx-rebase`, kernel 6.18, NSS FW 12.5-210 or 12.2-156) | NSS core accelerates routed IPv4 NAT, PPPoE, VLAN, SQM qdiscs, ath11k Wi-Fi (both radios) between **Ethernet/Wi-Fi** ports | **partly compatible** | possible, not tried. Same tree our switch patches 950/951 came from. **AX55 v1 = RTL8367S on a 2.5G CPU port** (like ours) is validated via the `rtl8365mb-8021q` tagger. Does **not** cover the 5G modem path |
| **3 — stock-like full NSS** (NSS + `rmnet_nss` for the PCIe/MHI 5G modem) | modem data on the NSS path, as stock | **not available** | nobody has it on modern OpenWrt; the fork author: "never touched the rmnet path … no modem on PCIe to try". Our OpenWrt modem path is mainline MHI + `wwan0` (MBIM), not Qualcomm's `rmnet_mhi`, so `rmnet_nss` does not fit as is |

## Why level 2 is only "partly" for us (risks found)
- **The 5G link is not accelerated** — and that is the main traffic of this router.
- **QCN6122 (our 5 GHz chip):** on a Linksys MX2000 (also QCN6122) the NSS firmware crashes ("NSS FW coredump: bringing system down") as soon as the 5 GHz radio forwards traffic; root cause open (forum page 6).
- **Not upstream:** proprietary NSS firmware blob + out-of-tree kernel patches; the author says it is "not upstreamable". Updates depend on one community fork.
- **Board work needed:** `ipq5018-nss.dtsi` include (`nss@40000000`), 16 MiB NSS memory at 0x40000000, `gcc_ubi0_core_clk` CLK_IGNORE_UNUSED for Wi-Fi offload, CMN-PLL clock fix (in main as `86b584bd0994` per author), warm-reboot patch 0136, DSA `tag_8021q` (the normal Realtek tag cannot be parsed by the NSS firmware).
- **Boot-loop reports** on some boards before the clock fixes; serial console recommended for a new board → our **cable-free N4-auto method** can do the first tests instead (spare slot, one-shot, watchdog, logs to flash).

## Level 1 measured on the router (run 9c, 2026-12-01)
- `flow_offloading=1` **does offload the 5G netdev `wwan0`**: 4 of 4 LAN-client connections in the flowtable (`[OFFLOAD]` in conntrack).
- 4 parallel HTTPS downloads via 5G from the virtual LAN client: 54.6 → 55.5 Mbit/s, **CPU busy 59 % → 44 %** (the client runs on the same CPU, so its own TLS work is included; real LAN devices load the router less).
- → Level 1 is **fully compatible and useful** for this router; enable it in the final image.

## Is it needed? (numbers)
- OpenWrt (no NSS) on this router: **4 streams 77–84 Mbit/s at CPU load ≤ 0.3**, single stream 26–27 (runs 8d/8e/8f). The CPU is not the limit at these speeds.
- Stock reached 160–240 Mbit/s with many streams on other days (signal/cell load vary). A same-time A/B test (stock vs OpenWrt, same hour, same number of streams) is the fair comparison — open.

## Plan (solutions)
1. **Now (final image):** enable level 1 software flow offloading; keep `irqbalance`/packet steering defaults; measure CPU + speed with 8–16 streams (run with the virtual LAN client) and compare with stock at the same hour. → expected: fully compatible, CPU still far from 100 %.
2. **Optional research track (level 2):** build `kuncy7/openwrt-nss-edma` for `suncomm,o2` (our DTS + `ipq5018-nss.dtsi`), test **only** with the cable-free RAM method: (a) NSS core starts, (b) LAN↔Wi-Fi routing offloaded, (c) **5 GHz QCN6122 stability** (the MX2000 crash). Never as the installed firmware until all three pass.
3. **Research only (level 3):** NSS for the 5G path would need an `rmnet_nss`-style bridge for the mainline MHI `wwan0` netdev — no public code; report to the fork's forum thread as an open question.

## Sources
- kuncy7/openwrt-nss-edma README (branch c3po-tag-8021q): https://github.com/kuncy7/openwrt-nss-edma/blob/c3po-tag-8021q/README.md
- Forum thread "IPQ5018: NSS offload on kernel 6.18 with the upstream ethernet stack (GL-B3000)": https://forum.openwrt.org/t/ipq5018-nss-offload-on-kernel-6-18-with-the-upstream-ethernet-stack-gl-b3000/253014 (page 6: https://forum.openwrt.org/t/ipq5018-nss-offload-on-kernel-6-18-with-the-upstream-ethernet-stack-gl-b3000/253014?page=6)
- NSS packages feed (fork of kuncy7/nss-packages): https://github.com/tribhoon/nss-packages
- Stock evidence: `recon/suncomm_recon_20261128_221106/unpacked/rootfs/fs` (modules.d, lib/firmware), findings.md (NSS counters, CPU §D)

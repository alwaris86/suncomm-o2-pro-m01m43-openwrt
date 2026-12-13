# 07 · Ethernet — Realtek RTL8367S-VB switch + RTL8221B-VB-CG 2.5G WAN PHY

**What it is:** the cable sockets. The SoC talks to a Realtek switch over one 2.5 Gbit/s link; the switch drives LAN1,
LAN2 and, through a separate 2.5G chip, the WAN socket.

```
SoC gmac1 ── uniphy0 (2500base-x) ── switch CPU port 6 ── port 1 = LAN1, port 0 = LAN2
                                                     └── port 7 (SerDes 1, HSGMII 2.5G) ── RTL8221B PHY ── WAN socket
```

| Setting | Value | Proof |
|---|---|---|
| Switch chip | RTL8367S-VB, **family D**, chip id 0x6642, ver 0x0050 | dmesg on the router |
| Switch address / bus | MDIO1 address 29 (0x1d), pins GPIO 36/37 | |
| Switch reset | **GPIO 39, active low** (not 33) | marker test, run 6 |
| CPU port | port 6, 2500base-x, **headerless** (no DSA tag; frames arrive untagged) | runs 18–22 |
| WAN PHY | RTL8221B-VB-CG, ID 0x001cc849, MDIO1 address 6, Linux Realtek PHY driver | 2.5 Gbit/s with an ASUS, run 24b |
| Sockets | LAN1 = port 1, LAN2 = port 0, WAN = port 7 | owner's cable test 2026-11-29 |
| MAC address | from `ledeinfo` (base) | |
| Network | `br-lan` = eth0 (the WAN socket's traffic arrives in br-lan, as on Suncomm) | |

**Kernel patches** (mainline rejects family-D chips):
- `family-d/946` → built as 950: add RTL8367D family support (gusfm, from kuncy7/openwrt-nss-edma)
- `family-d/947` → 951: VLAN support for RTL8367D
- `switch-ver/955`: accept all family-D revisions (this unit is ver 0x0050)
- `wan/953`: SerDes 1 for external interface 1 (port 7) — written from the stock driver's disassembly
- `wan/954`: port 7 rate limits and line-rate bypass
- `wan/956`: optional headerless CPU port (`realtek,headerless-cpu-port`)

**Files:** `dts/ethernet.dtsi`, `openwrt/02_network.snippet` (port names), `files/main/etc/modules-boot.d/30-dsa-notag`,
`files/main/etc/uci-defaults/96-suncomm-switchports`, `config/main.config` (kmod-dsa-notag).

**Open:** LAN1/LAN2 not yet tested with a cable in the current image.

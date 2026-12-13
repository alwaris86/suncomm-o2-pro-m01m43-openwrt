# 08 · 5G modem — Quectel RM520N-GL

**What it is:** the 5G/4G modem card. It sits on PCIe1 (data, via Qualcomm MHI) and on USB 2.0 (spare control ports).
It keeps its own settings and identity inside itself; OpenWrt only reads them.

| Setting | Value | Notes |
|---|---|---|
| PCI ID | 17cb:0308, subsystem 17cb:5201 | needs patch 952 to bind the Quectel RM5xx profile |
| Power | **GPIO 27 high** (gpio-hog) | without it: "Device not found" (run 5) |
| PCIe reset / wake | GPIO 18 (active low) / GPIO 19 | |
| Firmware | RM520NGLAAR01A06M4G (unchanged) | update R03 postponed |
| Data | MBIM over MHI (`wwan0`), ModemManager | APN `yes` on the owner's network |
| Modem-side settings | NR5G only, bands n28/n78, kept inside the modem | survive any router flash |
| Runtime power-save | off (`suncomm-modem-awake`) | M3 suspends were part of the T21 freeze |
| Speed | 469–585 Mbit/s on a phone with NSS (owner's SIM/place) | stock 425 |

**Kernel patches**
- `952`: add the RM520N-GL Qualcomm-ID variant to `mhi pci_generic`
- `957`: RM5xx own config with larger data rings; MBIM refills receive buffers early
- `958`: MBIM receive through gro_cells (NAPI) — +52 % throughput
- `962`: download channel without burst mode — the freeze fix (T21)

**Files:** `dts/modem-5g.dtsi`; `files/base/…10-suncomm-ttl.nft` (TTL rule); `files/main/…` (modem PCIe helper,
receive steering, sysctl, modem status box on *Status → Overview*); `files/nss/…` (modem awake, GRO off with NSS);
`config/main.config` (ModemManager, MBIM/QMI tools, MHI drivers); `ipv6.md` (how home devices get IPv6).
`plan-b/`: alternative QMI + QMAP data path (patches 959–961, ModemManager multiplex), **not used** by the normal image.

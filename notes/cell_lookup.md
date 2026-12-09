# Cell / tower lookup sheet (for the owner) — 2026-11-29

**Private:** these values point to your location. Use them only yourself (CellMapper website/app, OpenCellID). Do not post them publicly.

## What to search
| Field | Value |
|---|---|
| Country / network | Malaysia — MCC **502**, MNC **152** ("yes 5g advanced") |
| Technology | 5G NR, standalone (SA) |
| Tracking Area Code (TAC) | **5135** (hex 0x140F) |
| gNB (tower) ID | **1702561** (24-bit split — strong evidence; see below) |
| Sectors seen | **310** (cell ID 0x19FAA1136 on 3410 MHz) and **210** (0x19FAA10D2 on 3311 MHz) |
| PCI (physical cell ID) | **364** (main); n28 neighbour PCI **132** |
| Carriers | n78 ARFCN **627360 = 3410.40 MHz**, n78 ARFCN **620736 = 3311.04 MHz**, n28 ARFCN **152670 = 763.35 MHz** |
| Typical signal at the router | RSRP −102 dBm, RSRQ −11 dB, SINR 16 dB |

If the 24-bit split is wrong on CellMapper, try: 22-bit → gNB 425640; 26-bit → gNB 6810244; 28-bit → gNB 27240977.

## How (CellMapper)
1. cellmapper.net → Map → Provider: choose Malaysia **Yes (502-152)**, Network type **NR**.
2. Search box: enter the gNB **1702561** (or TAC 5135).
3. Check the tower position, its sectors (210/310) and the bands listed.
4. Optional: the CellMapper Android app on a phone with a Yes SIM near the router logs the same cell and helps confirm.

## What it tells us
- Distance and direction to the tower → best spot/orientation for the router.
- Whether other towers nearby use n78 → whether moving the router could improve SINR.

# Helper agent 2 report — 2026-11-29 evening (22:28–22:41)

Raw files: `recon/agent2_20261129/`. Everything on the router was read-only or temporary in `/tmp`. The RAM toolbox was removed afterwards. `/tmp` now shows exactly the same list as before the work. The router was not restarted (uptime continuous, 4 h 26 min at the end) and no setting was changed.

## Summary for the owner (plain English)
1. **Speed and processor load on today's stock firmware (your reference for later).**
   - One download at a time: **185–205 Mbit/s**.
   - Three downloads at once: about **240 Mbit/s** in total.
   - The router's processor was at most about **one third busy** (35 %). Almost all of that work was on the first of its two cores.
   - Total data used: about 150 MB.
2. **Temperature.** I ran 60 seconds of heavy WiFi traffic between your PC and the router. This used no mobile data.
   - The chip went from 64–65 °C to at most **67 °C**.
   - The speed setting stayed at full speed (1008 MHz).
   - It never got close to the first warning level (70 °C).
   - So stock has no heat problem.
3. **The link to the 5G modem inside the router** runs at "PCIe Gen 2, 1 lane". This is a deliberate limit in stock, and the OpenWrt plan uses exactly the same setting. Nothing changes here.
4. **What the modem reports (questions only, nothing changed).**
   - Quectel RM520N-GL, firmware unchanged.
   - Locked to 5G only, bands n28 + n78, 4G-assisted 5G off.
   - Internet profile "yes", connected to "yes 5g advanced".
   - **New finding:** the modem's USB connection carries only control ports, not internet data. Internet data goes only over the internal PCIe link. So the "USB backup data path" in the plan does not exist with the modem's current setting (details below). The OpenWrt image still contains everything it needs for the PCIe path.
5. **Signal log** (19:02–22:37 so far, 23 readings, still running until tomorrow ~19:00):
   - Always the same mast (PCI 364), always 5G.
   - Signal −101 to −105 dBm.
   - Quality (SINR) 14–19 dB on n78. One reading on n28 at 19:31 had a poor SINR of 3 dB.
   - Modem 54–59 °C, router 64–66 °C. No errors.
   - One reading at about 22:05 is missing.
6. **What is left needs the USB-serial adapter or OpenWrt running.** See section E.

---

## A. Stock performance + thermal reference (E9 / E10)
### A1. Forwarded internet download (PC on O2 5 GHz ch 128, link 433/325 Mbit/s) — `perf_stock_20261129_2229.txt`
Router side, read-only:
- `mpstat -P ALL 1` from toolbox 2, every 1 s, both cores;
- `rmnet_mhi0.1` rx bytes, sampled about every 1.5 s;
- tsens zones + cpufreq every 5 s.

PC side: `curl` of Cloudflare `__down?bytes=25000000`.

| Phase | PC result | Router CPU (1 s samples) |
|---|---|---|
| Idle | — | all 2–5 % busy (CPU0 softirq 2–4 %) |
| Round A: 3 × 25 MB one after another | **184.6 / 204.9 / 188.2 Mbit/s** (≈1.0–1.1 s each) | all **23–27 %**; CPU0 40 % busy (**softirq 31–36 %**); CPU1 ~15 % (softirq 12–13 %) |
| Round B: 3 × 25 MB in parallel | ≈ **240 Mbit/s** aggregate (75 MB in ≈2.5 s; B3 = 79.6 Mbit/s alone) | peak all **35 %**; **CPU0 49 % (softirq 47 %)**; CPU1 21 % |

- Temps during the test: 63–65 °C.
- cpufreq stayed at 1008/1008 MHz.

Comparison with earlier numbers:
- Earlier results were 15–21 % CPU at 160–166 Mbit/s, measured as 2-s `/proc/stat` averages.
- With 1-s sampling the true peak is visible: **≈ 25 % at ~190 Mbit/s and ≈ 35 % at ~240 Mbit/s**.
- This is not a regression. The earlier figure was a dilution of short bursts, as findings already suspected.

Where the load sits:
- The load is mostly **softirq on CPU0**.
- `/proc/interrupts`: all WiFi copy-engine IRQs (`pci1_wlan_ce_*`) are on CPU0. The modem MHI IRQs (`mhi` 92–94) are on CPU1.
- So even stock handles the WiFi side in host softirq. NSS does not take all of the per-packet work.

**For E10 on OpenWrt (no NSS):**
- Expect clearly more CPU use at the same speed.
- Enable `network.globals.packet_steering=1` and/or irqbalance, and check that WiFi IRQs and MHI IRQs end up on different cores.
- Compare against: **≈190 Mbit/s single stream at ≈25 % (CPU0 ≈40 %)** and **≈240 Mbit/s with 3 streams at ≈35 % (CPU0 ≈50 %)**.
- Run the same script for a like-for-like comparison: `recon/agent2_20261129/perf_test.sh`. It needs the toolbox's mpstat; on OpenWrt use the native `mpstat`/`sysstat`.

Small glitch:
- The per-file timings for B1/B2 were lost. Three background `curl` processes appended to one file in Git Bash at the same time, and on Windows those appends are not atomic.
- The aggregate figure comes from the router's rx counter and B3's duration.
- Fix for next time: give each parallel job its own output file.

### A2. 60 s sustained load for thermal (no mobile data) — `thermal_iperf_20261129_2232.txt`, `…_2234.txt`
Setup:
- Router: toolbox iperf3 3.17.1 as a **one-shot server** (`-s -1`, plus `busybox timeout 110`). It exits by itself. Checked afterwards: no iperf3 process left.
- PC client: container `iperf3 -c 192.168.100.1 -t 60 -R` (router sends to PC over 5 GHz), `--memory 96m`.

| Run | Throughput | Router CPU | Temps (4 tsens zones) |
|---|---|---|---|
| 1 (ARM `alpine:3.20` image under emulation) | 104 Mbit/s, 0 retransmits | all ≈ 18 % (CPU0 softirq 25–28 %, CPU1 ≈ 7 %) | 64 64 65 64 → max **66 65 67 65** → back to 64 within 20 s |
| 2 (native amd64 `alpine:3.21`, removed afterwards) | 84 Mbit/s (67–99 per 10 s) | all ≈ 18 %, CPU0 ≈ 29 % busy | max **66 65 67 65** |

- cpufreq 1008 MHz throughout. Trip points: 70 °C "configurable_low", 80 °C hi, 100 °C critical. No throttling.
- **E9 stock reference: +2 °C under 60 s of load, peak 67 °C.**
- Note: traffic that the router itself terminates (iperf3 on the router) is slower than forwarded traffic (84–104 vs 190–240 Mbit/s) at low CPU use. That is a stock software-path effect, not a WiFi limit.
- **On OpenWrt, measure E10 with forwarded traffic (internet download, or iperf3 to a LAN host), not iperf3 to the router itself.**
- Caveat: 60 s is short for thermal equilibrium. The 24 h logger shows the long-run idle-to-light-use range (64–66 °C).

## B. PCIe facts (E6 / L13) — `pcie_detail.txt` (full `lspci -vv`, sysfs, `/proc/interrupts`)
| | Modem RM520N-GL (domain 0000, `01:00.0`, 17cb:0308 sub 17cb:5201, class ff00) | QCN6122 (domain 0001, `01:00.0`, 17cb:1106 rev 01, class 0280) |
|---|---|---|
| Root port | 17cb:1004, LnkCap 8 GT/s ×1, ASPM not supported, BAR0 0x80700000 | 17cb:1004, LnkCap 8 GT/s ×2, L0s/L1 |
| **Root port LnkCtl2 Target Link Speed** | **5 GT/s** | **5 GT/s** |
| Device LnkCap | 16 GT/s ×2, ASPM L0s L1 | 8 GT/s ×1, ASPM L0s L1 |
| LnkSta | 5 GT/s ×1 (downgraded) | 5 GT/s ×1 (downgraded) |
| ASPM / L1 substates | disabled / supported but all off | disabled / all off |
| MSI | Enable+, **4/32 vectors**, 64-bit (IRQs 91–94 "mhi", on CPU1) | Enable+, 32/32, 32-bit (CE IRQs on CPU0) |
| MaxPayload / MaxReadReq | 128 / 256 B (device cap 256) | 128 / 512 B |
| BARs | 0x80300000 + 0x80301000 (4K each) | 0xa2000000 (32M), 0xa1000000 (2M) |
| runtime PM | control=on, active | control=on, active |
| driver | `mhi_q` (Quectel out-of-tree) | stock qcawifi (host-driven PCIe) |

Interpretation:
- The Gen2 limit is **set by the host** (Target Link Speed 5 GT/s), not caused by bad signalling.
- Mainline `ipq5018.dtsi` (`notes/upstream/ipq5018.dtsi`): `pcie1: pcie@80000000` has `num-lanes = <1>`, `max-link-speed = <2>`, and memory ranges starting at 0x80300000. This is **identical to stock's live state and to the modem's BAR addresses**, which confirms that the modem sits on mainline `&pcie1` (as our DTS has it).
- Expect 5 GT/s ×1 on OpenWrt too. That is about 4 Gbit/s raw, far above 5G speeds, so it is not a bottleneck. **No DTS change needed.**
- The stock kernel drives the QCN6122 PCIe link from Linux (`pcie@a0000000` window, BARs 0xa1/0xa2…). Our DTS correctly leaves `&pcie0` disabled, because on OpenWrt the Q6 user-PD owns it (GL-B3000 model).
- ASPM is off on stock. Keep the default (no `pcie_aspm=force`). If you later try L1 for power saving, the modem advertises it, but test stability first.

## C. Modem read-only facts (E6 / E6b) — `modem_at_read_raw.txt`
Queries only. The method was the `dd` drain plus `microcom -t 2500` on `/dev/ttyUSB2`, done between signal-logger samples. No IMEI or ICCID was asked for.

| Query | Answer | Meaning |
|---|---|---|
| AT+GMI / GMM / QGMR | Quectel / RM520N-GL / RM520NGLAAR01A06M4G_01.001.01.001 | unchanged (I1) |
| AT+QCFG="usbcfg" | `0x2C7C,0x0801,1,1,1,1,1,0,0` | USB VID:PID 2c7c:0801. Enabled: DIAG, NMEA, AT, modem, rmnet. ADB and UAC off. |
| AT+QCFG="pcie/mode" | 0 | PCIe endpoint (EP) |
| AT+QCFG="data_interface" | 1,0 | **network data over PCIe**, DIAG over USB |
| AT+QCFG="usbnet" | 0 | USB net type = QMI/RmNet (only matters if data were on USB) |
| AT+QMBNCFG="list" / "autosel" | ROW_Commercial selected + activated (0x0A010809); 28 other MBNs inactive; AutoSel = 1 | MBN chosen automatically |
| AT+QNWPREFCFG="mode_pref" | NR5G | 5G-only lock (H5) |
| AT+QNWPREFCFG="nr5g_band" | 28:78 | band lock (H5) |
| AT+QNWPREFCFG="nsa_nr5g_band" | 0 | no NSA band list |
| AT+QNWPREFCFG="nr5g_disable_mode" | 2 | NSA disabled, SA on (H5 "nsa off") |
| AT+CGDCONT? | cid1 IPV4V6 "yes"; cid2 "ims"; cid3 "sos" (emergency flag) | H4 unchanged |
| AT+CGACT? | cid1 active, 2/3 inactive | — |
| AT+COPS? | `0,0,"yes 5g advanced",11` | automatic selection, AcT 11 = NR connected to 5GC (SA) |
| AT+CFUN? / AT+CPIN? | 1 / READY | — |

USB vs PCIe ports on stock (`modem_ports_stock.txt`, sysfs read):
- USB `1-1` (2c7c:0801, USB 2.0 480 Mbit/s) has **only interfaces 0–3**, all bound to `option`:
  - if0 ff/ff/30 = DIAG → ttyUSB0
  - if1 ff/00/40 = NMEA → ttyUSB1
  - if2 = AT → ttyUSB2
  - if3 = modem/PPP → ttyUSB3
- **There is no USB network interface (no if4 / rmnet / qmi_wwan).** `data_interface=1,0` keeps data on PCIe.
- Stock MHI channels: `mhi_BHI`, `mhi_DIAG`, `mhi_DUN`, `mhi_LOOPBACK`, **`mhi_QMI0`**. Stock uses QMI over PCIe plus `rmnet_mhi0`.

What OpenWrt will see:
- Mainline `quectel-rm5xx` profile (patch 952) = the em1xx channel set in `pci_generic.c` (6.18.64 copy, lines 420–434): NMEA, SAHARA, DIAG, **MBIM (12/13)**, **DUN (32/33)**, FIREHOSE, **IP_HW0_MBIM (100/101)**.
- So OpenWrt gets `/dev/wwan0mbim0`, `/dev/wwan0at0` (DUN), `wwan0nmea0`, `wwan0qcdm0` and a `wwan0` netdev (MBIM data). That matches the GL-X3000 precedent with the same 17cb:5201 card.
- The USB side gives `ttyUSB0–3` again: `kmod-usb-serial-option` is in the build-5 manifest.

**Consequences (please merge into the checklist):**
1. **E6 "Fallback: USB QMI (qmi_wwan/uqmi)" does not work as-is.**
   - With `data_interface=1,0` the USB side has no network interface. The USB fallback is AT-only (`ttyUSB2`; PPP on `ttyUSB3` is theoretically possible but slow).
   - Switching data to USB would need `AT+QCFG="data_interface",0,0`, a modem NVM write plus a modem restart. That needs the owner's approval and is not planned.
   - Real fallbacks for data: umbim on `wwan0mbim0` if ModemManager fails, or the 1G-fallback image. Both use PCIe.
2. **E6b "one modem in `mmcli -L`" risk is real.**
   - The PCIe device (MBIM + DUN) and the USB device (option AT/modem ports, Quectel VID 2c7c, so MM's Quectel plugin claims it) are two different physical devices for MM. Expect **two modem objects**.
   - Suggested fix (verify on first boot): an MM ignore rule for the USB device, for example `/lib/udev/rules.d/78-mm-suncomm-ignore-usb.rules`:
     `ACTION!="add|change|move|bind", GOTO="mm_suncomm_end"` / `SUBSYSTEMS=="usb", ATTRS{idVendor}=="2c7c", ATTRS{idProduct}=="0801", ENV{ID_MM_DEVICE_IGNORE}="1"` / `LABEL="mm_suncomm_end"`.
   - OpenWrt's MM is built without udev and uses its built-in rules parser, which reads `*-mm-*.rules` from its udev rules dir. Check the exact directory in the built package (`/lib/udev/rules.d/`) before relying on it.
   - Alternative: leave MM as it is and pin the interface with `option device '/sys/devices/platform/…/0000:01:00.0'` (PCIe sysfs path) in the modemmanager proto. That is simpler and also needs verification.
3. MM plugin choice for 17cb:0308:
   - The PCIe device does not have the Quectel VID, but `AT+GMI` answers "Quectel" on the DUN port. So MM should pick the Quectel plugin via the AT probe; if not, it uses generic MBIM.
   - Either is fine for `--set-allowed-modes=5g` over MBIM. Check on boot (E6b).
4. The current modem state (NR5G only, 28:78, NSA disabled, ROW_Commercial auto) is stored in the modem. Keep `option allowedmode '5g'` (M1) so MM does not reset it to "any".

## D. Signal log so far (O12) — `recon/signal_log/signal_20261129.csv` (logger NOT touched)
- 23 samples, 19:02:11 → 22:37:02 (3 h 35 min of 24 h; ends ~19:02 on 2026-11-30). `error` column empty in all rows.
- **One missed sample:** 21:55 → 22:17 (22 min gap, no error row). Probably one SSH call hung or the PC paused. Not serious. Note: `signal_logger.py` writes an error row only on an exception or non-zero rc.
- `state` = NOCONN in every row. This is `AT+QENG` "NOCONN" = RRC idle at the moment of sampling (normal between bursts), **not** "no internet". COPS shows registered SA.
- Carriers (all SA, all PCI 364 = same gNB):

| Band / NR-ARFCN | Samples | Share | RSRP (min/max/avg) | SINR |
|---|---|---|---|---|
| n78 / 620736 (3311 MHz) | 19 | 83 % | −105 / −101 / −103.4 dBm | 17–19 (avg 17.4) dB |
| n78 / 627360 (3410 MHz) | 3 (19:41, 19:50, 20:57) | 13 % | −104 / −102 / −103.0 | 14–15 dB |
| n28 / 152670 (≈763 MHz) | 1 (19:31) | 4 % | −103 | **3 dB** |

- RSRQ −11 to −13 dB.
- Modem temp 54–59 °C (avg 55.6), SoC 64–66 °C (avg 65.5).
- load1 2.00–2.32. The 2.00 floor comes from the two `[gsw_link]` D-state threads, as known.
- Data counter on rmnet over the window: +3.14 GB rx / +0.27 GB tx. This includes today's tests; it is a wide-area counter, not only the owner's use.
- So the operator still balances between its two n78 carriers. The 3311 MHz carrier has the better SINR (≈17 vs ≈15 dB). n28 is a rare, low-quality fallback.
- With the 5G LED rule (blue = RSRP ≥ −105 and SINR ≥ 10), every n78 sample would be blue and the n28 sample orange.

## E. Remaining open items and what each needs
Nothing more on the open lists can be done usefully read-only on stock tonight. Each item needs one of the following:

| Item | Needs | Why not on stock |
|---|---|---|
| E1, C3/C4/D14 live, E2/E3c/E5 live, J3/E12 live | UART adapter + RAM boot | must run the new kernel |
| E3 / E3b switch probe + reset GPIO 33 vs 39 marker test | RAM boot (writes switch reg + toggles GPIO) | GPIO toggle / switch register writes are forbidden on stock |
| E4, D16 WAN link/PHY address (mdio1 addr 0 vs 6), R9 SDS1 register values | RAM boot (mdio-tools) | stock driver owns the bus; userspace MDIO would race it |
| E6 / E6b MBIM session, MM modem count, allowedmode 5g | OpenWrt (build 4/5 has MM) | stock has no MBIM/MM; section C gives the predictions |
| E7, E7b DFS, E7c 5 GHz survey, I5 tx power | OpenWrt | stock qcawifi has no survey; 5 GHz scan denied by the classifier |
| E8 Reset/MESH press | RAM boot | Reset press on stock = factory-reset risk |
| E9 / E10 OpenWrt numbers | OpenWrt | stock references are now in section A |
| E11, E11b | OpenWrt | proven feasible on stock; needs the MM/umbim proto |
| H7 NOR 0x3b0000–end, NAND last 3.5 MB | UART (U-Boot `sf read`/`nand read`) | stock kernel's mtd map does not cover them |
| O15 64-bit openssl/WireGuard speed | OpenWrt | — |
| C10 BOOTCONFIG rehearsal, B5, H9, K1–K5, A3 2nd copy | The owner | — |
| A8 / B1 adapter, programmer | hardware purchase | — |
| K2 cve-bin-tool | The owner present (raise WSL RAM) | PC memory |
| O12 signal log | time (finishes ~19:02 on 2026-11-30) | still running |

## F. Suggested edits for the main session (I did not edit these files)
**PREFLASH_CHECKLIST.md**
- **E6:**
  - Add "Stock (2026-11-29 22:3x): usbcfg 2c7c:0801 DIAG/NMEA/AT/modem/rmnet; **USB has no network interface while data_interface=1,0** → USB fallback = AT only; data fallback = umbim on wwan0mbim0 (same PCIe channel)".
  - Replace "Fallback: USB QMI (qmi_wwan/uqmi)".
  - Note the OpenWrt ports: wwan0mbim0, wwan0at0 (DUN), wwan0nmea0, wwan0qcdm0, wwan0.
- **E6b:** Add "two modem objects expected (PCIe + USB option ttys); fix = MM ignore rule for 2c7c:0801 or pin `option device` to the PCIe sysfs path — verify on boot".
- **E9:** "Stock reference: idle 64–65 °C, 60 s load max 67 °C (+2), 1008 MHz, no throttling (trip 70) — `recon/agent2_20261129/thermal_iperf_*`".
- **E10:**
  - Update the baseline: "single stream 185–205 Mbit/s at ≈25 % (CPU0 ≈40 %, softirq), 3 streams ≈240 Mbit/s at ≈35 % (CPU0 ≈50 %); WiFi CE IRQs on CPU0, MHI on CPU1 — use `recon/agent2_20261129/perf_test.sh`; enable packet_steering".
  - Note that router-terminated iperf3 is not representative (84–104 Mbit/s on stock).
- **K5 / new L13 note:** "PCIe Gen2 ×1 is host-imposed (Target Link Speed 5 GT/s) and equals mainline `max-link-speed = <2>`, `num-lanes = <1>` on &pcie1; modem MSI 4 vectors; no DTS change".

**unfinished_jobs.md**
- O12: "23 samples by 22:37, no errors, one missed sample 21:55→22:17; summary in agent2 report §D".
- New small item: "perf_test.sh round B per-file timings lost (parallel appends in Git Bash) → write one file per job next time" (cosmetic; aggregate known).
- R10: add the two-modem / USB-ignore note from §C.

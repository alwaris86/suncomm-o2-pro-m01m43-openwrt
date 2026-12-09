# Plan C — NSS hardware offload (started 2026-12-06 23:xx, owner: "start plan C NSS reading now")

## In plain English
The router chip has an extra network processor (NSS). Suncomm uses it; OpenWrt does not. A community tree now runs
it on IPQ5018 with the same Linux (6.18) we use. **New since our 2026-12-01 report (NSS_OFFLOAD.md):** the
community package feed now has code that puts **5G modem traffic (MHI / MBIM / rmnet "raw-IP" devices) on the NSS
path**, and someone runs it with a Quectel RM551 modem over MHI + rmnet — the same kind of path as our Plan B.
Tonight our phone tests showed both CPU cores at ~92 % at ~370 Mbit/s, so NSS is the only way to get much more.

## Sources read (PC only; local copies in recon/planc/src/, not in git)
- Tree: https://github.com/kuncy7/openwrt-nss-edma branch `c3po-tag-8021q` (README.ipq50xx.md, 1167 lines).
- Feed: https://github.com/kuncy7/nss-packages branch `ipq50xx-rebase` (HEAD d52b55b "qca-nss-drv: create RMNET stats once and skip busy interfaces").

## Findings (with evidence class)
| # | Finding | Class |
|---|---|---|
| 1 | NSS core on IPQ5018 runs with upstream stmmac (no nss-dp/ssdk); routed IPv4 NAT ~900 Mbit/s with host >90 % idle (GL-B3000). | INFERRED (author's README) |
| 2 | **Wi-Fi offload now works on both radios incl. QCN6122** (our 5 GHz chip): the earlier crashes were `gcc_ubi0_core_clk` gated at boot, fixed by marking it CLK_IGNORE_UNUSED; "11 lives / 0 deaths" on cold boots. 734/447 Mbit/s over 5 GHz, host ~90 % idle. Warm-reboot results are not trustworthy. | INFERRED (README "Wi-Fi") |
| 3 | **Modem offload code exists:** nss-drv 0117 (Julius Bairaktaris) binds every raw-IP WAN netdev (rmnet, MHI, MBIM → ARPHRD_RAWIP; QMI raw-IP ARPHRD_NONE + parent bus) to the firmware via a netdevice notifier — "a cellular WAN therefore never accelerated" before it. 0148 fixes egress framing (downloads stopped after one window). ECM 0045 classifies header-less modems. | INFERRED (patch text) |
| 4 | 0154 (Georg Seema): "On an RM551 using mhi_net and rmnet …" GSO/GRO aggregates are passed to the normal stack, only plain packets go to NSS → **real users run NSS with a Quectel 5G modem over MHI**. Consequence for us: our GRO patch 958 (mbim) would send most download packets around NSS → test with GRO off on the modem link. | INFERRED |
| 5 | Firmware supports it on our chip: stock DT nss@40000000 has `qcom,rmnet_rx-enabled` (single core, id 0), and the fork's ipq5018-nss.dtsi has the same flag. Feed Config: NSS_DRV_RMNET_ENABLE depends on ipq807x **or ipq50xx**. | PROVEN-OFFLINE (stock DT recon/suncomm_recon_20261128_221106/device_tree.dts:684) |
| 6 | Realtek switch: two routes. (a) **headerless CPU port** (`fabric='none'`, EX511 v2 / RTL8367D) — we already use our own headerless patch 956; DSA user ports cannot receive, so all sockets become one flat LAN and the WAN socket turns into a LAN port (we do not use the WAN socket: internet is the modem). (b) `rtl8367s-nss` module (family D 0x6642 only) re-arms the fabric after unbinding rtl8365mb (AX55 v1). | INFERRED |
| 7 | 16 MB reserved for NSS (we have 512 MB); debug-aids commit must be reverted for a deployable build. | INFERRED |
| 8 | Not upstream, one community tree; boards report boot loops before the clock fixes. Our spare-slot method + 60 s watchdog + black box handle a failed test without UART. | — |

## Plan (each step: PC first; router only with the guarded spare-slot method)
- **C1 (PC):** port our board into the fork tree: our DTS (+ `#include "ipq5018-nss.dtsi"`), image recipe, base files, patches 946/947/953/954/955/956 (switch), 952/957/962 (modem; check overlap with the fork), caldata. List conflicts. Build in a **new Docker volume** (`openwrt-nss`), no ALL_KMODS, after DR16 (max 1–2 heavy jobs).
- **C2 (router, test only):** boot the NSS image from the spare slot. Checks: NSS core up (`nss_stats`/status), fw_mask, ECM rules for wwan0 flows, rmnet_rx/raw-IP counters, CPU idle under the laptop load test, freeze watch (black box + PC watchdog 60 s).
- **C3:** Wi-Fi offload on/off A/B (`nss.general.wifi_offload`), cold boots ×3 (power cycle needs the owner) — warm reboots are not proof.
- **C4:** owner phone Speedtest (router Wi-Fi + ASUS) vs tonight's 356–377 / 410–459 and stock.
- Decision: NSS only becomes the main image if C2–C4 pass with no freeze; otherwise the current image (offloading + RPS) stays.

## Log
### 2026-12-07 C1 build (tries 1–7)
| Try | Problem | Fix |
|---|---|---|
| 1 | Docker volume owned by root | `chown 1000:1000 /work` |
| 2–3 | fork's own rtl8365mb patches (762, 777-xx, 778, 779, …) clash with our 950–956 | remove them (by name, then by content) |
| 4 | removing 762 whole broke 0959 (AN8855 tagger uses 762's dsa.h IDs) | `strip_realtek_hunks.py`: drop only the drivers/net/dsa/realtek/ parts |
| 5 | nss-tools-dwmac needs kmod-rtl8367s-nss | dependency line deleted (we use fabric none) |
| 6 | DTS: labels q6_wcss_pd1/pd3 do not exist in the fork | Wi-Fi binding in the fork's style (`nss/suncomm-o2-nss-wifi.dtsi`) |
| 7 | — | **NSS BUILD OK** (all NSS packages in the manifest) |

### 2026-12-07 round nss1 (spare slot, automatic) — PROVEN-LIVE, evidence recon/nss1/
- **NSS core booted:** firmware 12.5-210, eth0 on the NSS data plane (phys_if 1). First time the NSS network processor runs on this router under OpenWrt.
- **5 GHz Wi-Fi did not come up:** the QCN6122 was started as "userPD2", but our DT gave UPD ID 3 → Q6 crash `err_smem_ver`. Fix: UPD ID 2 (as the fork's GL-B3000).
- **Modem unusable:** ModemManager "Transaction timed out … modem is unusable"; MHI "Did not enter M3 state … failed to suspend device: -5" at 62 s (runtime suspend). Fix: `/etc/init.d/suncomm-modem-awake` (START=11) sets PCI power/control=on for 17cb:0308 before ModemManager.
- Black box worked as designed: no data 5 min → stage 1 → back to stock at 434 s. Router on stock, env zeros (fcd6bcb5).
- Next: round nss2 with both fixes (chain `ROUND=nss2 recon/planc/chain_c1c2.sh`).

### 2026-12-07 round nss2 — PROVEN-LIVE, evidence recon/nss2/
- **Modem fix worked:** internet (DATA OK) at 63 s, no MHI suspend error. Router-local load test (6 phases, 1 min each): **0 freezes**; 72–101 Mbit/s without flowtable, 273–298 with it (router-local downloads do not pass ECM/NSS, so this is the host path, not the NSS result).
- **Wi-Fi: both radios started on the NSS path** (ath11k "nss init … userpd_id 1" and "userpd_id 2" — the UPD ID fix worked), **but no access point was created**: on this image ath11k is loaded late by the fork's nss-dwmac-up (after the NSS core, ~40 s), so on the first boot our uci-defaults found no radios; OpenWrt then wrote its default Wi-Fi config (APs disabled). The PC could not join, so no PC load test.
- The router-local test ended with "back to stock" at 589 s (flag suncomm-loadtest.auto) — by design.
- **Fixes for nss3:** (1) private hotplug `/etc/hotplug.d/ieee80211/20-suncomm-wifi-late` re-applies our Wi-Fi block once when both radios exist, then wifi24-late + network reload; (2) new flag `/etc/suncomm-loadtest.deadline-only` keeps the 35-min deadline but skips the router-local test, so the PC test through Wi-Fi (the real NSS forwarding test) gets its window.
- 07:0x owner sleeps the PC at 07:30 → chain stopped before round nss3 (it could not finish in time); the NSS build continues. Next: `ROUND=nss3 bash recon/planc/round_only.sh` when the PC is on the router Wi-Fi. Tailscale checked: PC up (accept-routes false), stock router reachable via SUNCOMM_VIA=ts.
- 07:19 NSS build for nss3 OK (all NSS packages in the manifest). Images in recon/openwrt_build_main/images_nss/, ready for round nss3.

### 2026-12-07 08:56–09:16 round nss3 (remote over Tailscale, blind: owner away) — PROVEN-LIVE, evidence recon/nss3/
- Whole round ran over Tailscale: preflight, spare-slot write, env, reboot; router back on stock by itself at ~10 min (self-test end); black box copied; env zeros fcd6bcb5.
- **Wi-Fi fix worked:** "suncomm-wifi: settings applied after the late radio load (45 s)"; 5 GHz ch 128 DFS CAC passed → **AP-ENABLED at ~100 s**; 2.4 GHz AP-ENABLED at 131 s (wifi24-late). Both radios on the NSS offload path, no firmware crash. No client joined (nobody home) → NSS forwarding still not measured.
- Modem: DATA OK at 63 s; router-local self-test 6 phases **0 freezes**; 61–75 Mbit/s without flowtable, 102–129 with it (nss2 same phases 273–298 at 06:30 — router-local downloads are host-path only; difference likely time-of-day/cell load, not NSS — to be checked by a forwarded test).
- Small tidy-up for later: wifi24-late was started twice (hotplug + init) — harmless (2.4 GHz started once at 131 s).
- **Next (needs a client):** PC at home on the router Wi-Fi (`ROUND=nss4 bash recon/planc/round_only.sh` after re-adding `nss/suncomm-loadtest.deadline-only.optional` as files/etc/suncomm-loadtest.deadline-only), or the owner's phone Speedtest (C4).

### 2026-12-07 prepared: settings matrix (owner: "combine NSS with the balancing")
- Why it can still help: with NSS the host CPU still receives every modem packet (MHI DMA → skb), NSS takes over routing/NAT and Wi-Fi/eth TX. So the modem-RX core split (RPS/IRQ) still matters.
- Stock runs both cores fixed at 1008 MHz (governor userspace, checked live 2026-12-07); OpenWrt uses schedutil (800↔1008 MHz). 1008 MHz is the chip's maximum (no overclock).
- New `/usr/sbin/suncomm-tune` (runtime only, nothing saved): A NSS only · B + RPS cpu0/modem IRQ cpu1 · C + governor performance · D + GRO on. `suncomm-tune sample` = per-core busy/softirq, wwan0 Mbit/s, ECM/NSS counters.
- `MATRIX="A B C D"` mode in auto_round.sh; home run: `bash recon/planc/matrix_nss4.sh` (PC on router Wi-Fi, ~35 min). Image back to `suncomm-loadtest.deadline-only` (PC test window).
- wifi24-late double start fixed (hotplug only holds 2.4 GHz; the boot waiter starts it at 130 s).
- 11:25 matrix image built OK (all NSS packages). Home run: `bash recon/planc/matrix_nss4.sh`.

### 2026-12-07 18:48–19:05 round nss4 (matrix, PC at home on router Wi-Fi) — PROVEN-LIVE, evidence recon/nss4/
- PC reached OpenWrt over the router Wi-Fi (first real client on the NSS image); data at 58 s; router back on stock, env zeros fcd6bcb5.
- **Profile A (NSS only): wwan0 278 Mbit/s with cpu0 29 % / cpu1 43 % busy** (main image at this speed: both cores ~92 %). **NSS/ECM offload of the modem→Wi-Fi path works.** PC avg 239 Mbit/s (laptop Wi-Fi limit ~250–280).
- Profile B: 336 Mbit/s but cpu 85/88 % — not valid: the router's own self-test was running in parallel (its phases O1/O1S switch the nft flowtable on, which takes flows away from ECM), and at its end (589 s) it rebooted to stock, so C/D did not run.
- Cause: the image takes /usr/sbin/suncomm-diag from the private set recon/firstboot/files, which did not have the deadline-only check. Synced; rebuild started 19:1x (nss5 = matrix again).
- Notes: OpenWrt showed the CPU at **1296 MHz** (stock fixed 1008) — check the OPP table; SQM cake is on wwan0 upload only (20 Mbit/s, download not shaped) — profile A still offloaded, so it does not block ECM.
- **CPU 1296 MHz (checked offline, 2026-12-07):** the mainline ipq5018.dtsi CPU table has two steps, 1008 MHz and **1296 MHz, both at 1.10 V**, with no speed-bin check. Stock QSDK 4.4 offers only 800/1008 MHz and pins 1008 (governor userspace). So OpenWrt (main image too, schedutil) runs the cores up to **29 % faster than stock** under load. Open question (INFERRED risk, no evidence of harm yet): is this chip binned for 1.0 GHz only (Qualcomm brief: "up to 1.0 GHz")? To check: an A/B with `scaling_max_freq=1008000` (runtime only) for speed and stability; also whether any past silent reset (T9b) correlates. Not changed yet.
- Owner 2026-12-07: "if it can go up to 1296 it would be good, but need to check stability, heat". Baseline stock (1008 MHz, light load, 19:2x): tsens 70/70/71/70 °C. Matrix nss5 now logs temperatures + CPU frequency per profile (C/D = 1296 MHz fixed). Later: a long soak at 1296 vs 1008 (temps, resets, freezes).

### 2026-12-07 19:53–20:15 round nss5 (matrix, PC at home) — PROVEN-LIVE, evidence recon/nss5/
- Self-test stayed off (fix worked); flowtable 0 in all profiles; data at 63 s; back on stock, env zeros fcd6bcb5. No MHI/NSS/ath11k errors in dmesg.
| Profile | wwan0 (10 s sample) | cpu0 / cpu1 busy | Temp (4 sensors, °C) | CPU MHz | PC avg (3 min) |
|---|---|---|---|---|---|
| A NSS only | 180 | 11 % / 33 % | 69–71 | 1008 (schedutil) | 136 |
| B + RPS cpu0 | 192 | 15 % / 30 % | 70–72 | 1296 (schedutil) | 147 |
| C + 1296 fixed | 19 | 6 % / 11 % | 72–73 | 1296 | 36 |
| D + GRO on | 32 | 10 % / 12 % | 74–75 | 1296 | 30 |
- **Heat at 1296 MHz fixed: +2–5 °C** over 1008 (72–75 °C at the end, rising slowly over 16 min). Stock at idle 70–71 °C.
- **C/D low speed is NOT explained yet:** the drop to ~30 Mbit/s began at 20:04:51, ~10 s into C (0 Mbit/s for 2 s at the switch, then 0 again, then a steady 20–45). Cores idle, signal unchanged (5G RSRP −105 dBm all along), no kernel errors. A PC test on **stock right after (20:18) averaged only 80 Mbit/s with stretches of 20–40** → the evening network was slow too. Cannot tell yet whether C (performance governor) has a real effect. INCONCLUSIVE.
- Next: repeat at a quiet hour (morning) with the order changed (C, A, D, B) so a time-of-day drop cannot line up with one profile.
- Next matrix (nss6): order C A E D B; **E = NSS only + CPU fixed 1296 MHz** (owner's question), set at runtime by auto_round (no rebuild). Run: `ROUND=nss6 bash recon/planc/matrix_nss4.sh` (~40 min).

### 2026-12-07 20:25–20:51 round nss6 (matrix C A E D B, PC at home) — PROVEN-LIVE, evidence recon/nss6/
| Profile | wwan0 (10 s) | cpu0 / cpu1 busy | Temp °C | CPU MHz | PC avg (3 min) |
|---|---|---|---|---|---|
| C NSS + RPS + 1296 fixed | 363 | 21 % / 42 % | 70–71 | 1296 | 291 |
| A NSS only | 315 | 19 % / 38 % | 71–72 | 1008 | 289 |
| E NSS only + 1296 fixed | 306 | 9 % / 38 % | 72–73 | 1296 | 285 |
| D C + GRO on | 322 | **81 % / 64 %** | 76–77 | 1296 | 299 |
| B NSS + RPS | 330 | 19 % / 39 % | 74–75 | 1296 | 298 |
- **C is fine** when run first (363 Mbit/s) → the nss5 C/D slowdown was the evening network. 0 freezes, no errors; back on stock, env zeros fcd6bcb5.
- With NSS the cores stay at 9–42 % at 300–360 Mbit/s (main image: ~92 % at ~280). The PC (~290–300) is limited by the laptop's own Wi-Fi link, not the router.
- **GRO on (D) sends traffic back to the host CPU** (81/64 %) — keep GRO off with NSS (confirms feed patch 0154).
- **1296 MHz fixed gives no measurable gain with NSS** (cores mostly idle); heat +1–3 °C. Max seen 77 °C (in D, host path). 1296 itself caused no problem in ~16 min.
- Recommendation for an NSS main image: NSS + RPS cpu0 (B), GRO off, governor schedutil (rises to 1296 by itself under load). Open: phone Speedtest (C4), long soak + cold boots (C3).

### 2026-12-07 21:03–21:27 round nss7 — C4 phone Speedtests (owner, router Wi-Fi) — PROVEN-LIVE, evidence recon/nss7/ (phone_cpu.txt)
| Setting | Owner phone (Mbit/s) | Router during tests |
|---|---|---|
| Stock (before, 20:5x–21:0x) | 294, 298, 286 → later 425, 426 | — |
| NSS B (RPS cpu0, schedutil) | 436, 453, 445 | wwan0 456–481, cpu 27–37 % / 51–57 % |
| NSS C (B + 1296 MHz fixed) | 491, 473, 474 | wwan0 495–524, cpu 35–38 % / 52–57 %, 67–68 °C |
| NSS B again | 463, 464, 470, 438, 459 | — |
| NSS C again | 469, 468, 500 | — |
- **NSS beats stock on the owner's phone** (~460–500 vs 425) and the main image (356–377 on 2026-12-06). Cores ≤ 57 % busy at ~500 Mbit/s → the router is no longer the limit; the 5G link is (~500–524 at the modem).
- 1296 MHz fixed: +~20 Mbit/s over schedutil (alternated B/C/B/C), cool (67–68 °C). Owner asked for more than 1296: not recommended (no OPP above 1296, CPU half idle).
- Proposed NSS main-image defaults: NSS + RPS cpu0 + GRO off + governor performance (1296). Still open before it can replace the main image: C3 long soak + cold power cycles.
- 2026-12-07 21:2x: owner asked for the tuning options in the web UI → new page **Network → Speed tuning** (LuCI JS view + /etc/config/suncomm-tune + procd service suncomm-tune with reload trigger + hotplug re-apply on wwan up). Options: CPU speed (fixed 1296 default / automatic / 1008 stock cap), core balancing, GRO. Live status: MHz, °C, per-core busy. Build started 21:24 (nss8).
- **CORRECTION (2026-12-07 21:4x) — where 1296 MHz comes from:** NOT mainline Linux. It is the NSS fork's own patch
  `target/linux/qualcommax/patches-6.18/0974-arm64-dts-qcom-ipq5018-let-the-CPU-boost-to-1296-MHz.patch` (kuncy7):
  "Add 1296 MHz **above the rated 1008 MHz** … The boards have no CPU regulator, so the voltage stays at 1.1 V at both
  rates … The cpu-thermal passive trip at 100 C throttles through cpufreq." So 1296 = a mild overclock at fixed 1.1 V.
  Our main (non-NSS) image runs the mainline table (max 1008). Evidence that 1008 is the rated speed: this patch text,
  stock QSDK max 1008 (live 2026-12-07), vendor board specs "1.0 GHz"; an OpenWrt forum build calls 1.3 GHz an overclock
  (https://forum.openwrt.org/t/25-12-2-ipq5018-1-3ghz-overclocked-build/248857). Qualcomm's datasheet is not public (NDA).
  Measured here: 1296 fixed 16+20 min, max 77 °C, no errors; phone +~20 Mbit/s. Default for the web page changed to
  "Automatic" (1008 normally, 1296 only under load) until a long soak + cold-boot test passes — owner decides.

## Overclock ladder test oc1 (2026-12-07, owner: "increase more clock like 1.5 GHz with good approach")
- Same CPU PLL (Stromer Plus, rate = L x 24 MHz): 1392 MHz = L58, 1488 MHz = L62. The driver has no VCO limit check, and IPQ5332 runs the same PLL type at 1.5 GHz. The board has no CPU regulator, so the voltage stays fixed at 1.1 V (no extra voltage = low damage risk; the risk is instability).
- Build variant `OCTEST=1` (notes/tools/docker/openwrt_build_nss.sh): appends notes/openwrt-port/nss/suncomm-o2-oc.dtsi (1392/1488 as `turbo-mode` boost steps, used only when cpufreq boost = 1) and enables /etc/init.d/suncomm-octest. Output: recon/openwrt_build_main/images_nss_oc. The normal build is unchanged.
- /usr/sbin/suncomm-octest: 150 s after boot; 1296 (reference) -> 1392 -> 1488 MHz, 8 min each. Both cores run sha256 checks of a 24 MB file against a reference. Stops at once on: temperature >= 90 C, any checksum mismatch, a new kernel oops/BUG/RCU stall, or the clock not reaching the step. Log /overlay/diag/octest.txt; at the end it reboots to stock (fb_fell). A hang -> watchdog/U-Boot fallback -> stock; the black box keeps the log.
- Round script mode `OCWAIT=1` (auto_round.sh): watch only (live copy of octest.txt), never interrupts; then the usual stock clean-up. Chain: recon/planc/chain_octest.sh.
- A step only counts if it passes; nothing above 1296 is offered in the web page unless it passes with margin.
- **Result oc1 (2026-12-07 23:31 – 12-08 00:13): 1392 MHz FAILS - the router freezes the moment the clock is raised from 1296 to 1392 MHz, 3 times out of 3.**
  - Each boot: the 1296 MHz step passed (480 s, ~1190 sha256 checks, 0 bad, 71–72 C max). The next log line ("STEP 1392 MHz: set") was never written, and the black box samples stop at the same second (both cores 100 % busy, no error, no oops). The watchdog restarted the router, the test ran again, and after the third failed start U-Boot returned to stock (fb_count=3) - recovery worked exactly as designed.
  - Router back on stock; APPSBLENV zeros (fcd6bcb5); black box copied (recon/oc1/, octest log recon/oc1/ex/diag/octest.txt).
  - Cause can't be split without a UART: either the chip can't run 1392 at the fixed 1.1 V, or the PLL relock (patches 0973/0975) fails at L58. Either way **1296 MHz is the limit on this board**; 1488 was never reached.
  - Decision: no overclock steps above 1296 in the main image or the web page. The OCTEST build variant stays off (default). The 1296 MHz step itself stays proven (now ~44 min more under full load, 0 errors).

## Check (a): Speed tuning web page (2026-12-08) — PASS
- web2 (PC on the router LAN, 06:40): 12/14 PASS. Login, page, menu, all 7 Save&Apply settings take effect within seconds (cpu performance/stock/schedutil -> 1296/1008/1296 max, RPS 0/1, GRO on/off), defaults saved. FAIL: the 2 status reads (CPU MHz, temperature) -> rpcd checks the ACL against the REAL path (sysfs links: cpu0/cpufreq -> cpufreq/policy0, thermal_zone0 -> devices/virtual/thermal). ACL fixed (policy*/scaling_cur_freq, virtual/thermal/thermal_zone*/temp).
- web5 (remote over Tailscale, 09:39-10:06; WEBTEST=1 image images_nss_web; router-side test /usr/sbin/suncomm-webtest through https://127.0.0.1/ubus = same uhttpd + rpcd ACL path as the browser): **16/16 PASS, 3 times** (3 starts, see below). Evidence recon/web5/ex/diag/webtest.txt, tool also notes/tools/webui_tune_test.py (PC version, https).
- Found: suncomm-octest/suncomm-webtest returned to stock with a bare `fw_setenv` -> failed (no /etc/fw_env.config yet) -> the router started OpenWrt again; the U-Boot 3-start counter brought stock back (fb_count=3) in both oc1 and web5. Fixed: both now call `suncomm-switch stock --no-reboot` (writes fw_env.config, verifies) before reboot. The oc1 result still stands: each oc1 boot logged no "STEP 1392" line and restarted ~30 s after the switch with no reboot command = hang + watchdog.
- Build notes: normal builds now drop the octest/webtest files (OCTEST=1 / WEBTEST=1 variants only). Sleeping the PC pauses Docker builds; the PC must be on the router LAN only for LAN rounds (remote rounds via SUNCOMM_VIA=auto).
- Build rule (2026-12-08): normal NSS build = FINAL image (no load-test/octest/webtest flags, router stays on OpenWrt). Test rounds must build with -e LOADTEST=1 (35-min deadline back to stock) or OCTEST=1 / WEBTEST=1.

## Final candidate image (2026-12-08 11:46) — for check (b) and the real install
- Normal NSS build, verified: test files 0, overclock steps 0, default CPU Automatic, ACL fix in, Speed tuning page + menu, suncomm-switch, load-test flags 0 (router stays on OpenWrt).
- Copy kept in recon/openwrt_build_main/final_candidate_20261208/ (factory.ubi sha256 cb87dbec…, sysupgrade c39dff68…). Build log build_nss_try18_final.log.

## Tailscale in the final image (2026-12-08, owner: "yes, add tailscale and build")
- Same node identity as stock (suncomm-o2): recon/firstboot/files/etc/tailscale/tailscaled.state = copy of recon/tailscale_state_20261130 (md5 7178aaee…, identical to the router's /overlay/tailscaled.state, checked 2026-12-08). Private: recon/ is git-ignored; the image files now contain the key - never share them.
- notes/openwrt-port/nss/files/etc/uci-defaults/97-suncomm-tailscale (no secrets): interface tailscale0, firewall zone tailscale (in/out/forward accept, masq), forwardings LAN <-> tailscale, /etc/tailscale/ kept on sysupgrade. tailscale 1.106.4 + kmod-tun already in the image (kernel tun, not userspace).
- Only one firmware runs at a time, so stock and OpenWrt sharing the identity do not clash. To verify in check (b): node online with 100.x address, route 192.168.100.0/24, SSH/LuCI via Tailscale.
- Final candidate with Tailscale built 2026-12-08 12:59: checks test-files 0, turbo 0, default Automatic, ACL fix, page, switch, load-test flags 0, tailscale-id 7178aaee (= router), ts-setup 1, ts-enabled 1. Copy: recon/openwrt_build_main/final_candidate_20261208_ts/ (contains the Tailscale key - private).

## Check (b) started 2026-12-08 13:09 (owner: "ok, u can start flash") — remote over Tailscale, round checkb1
- Final image with Tailscale (final_candidate_20261208_ts, factory md5 80bca7a3…) into the spare slot (guarded ubiformat rc=0, kernel read-back = build, env_install_v2 7fdf7589). Router still installs nothing else; Suncomm untouched in the active slot.
- **Tailscale on OpenWrt PROVEN-LIVE:** answered as OpenWrt over Tailscale 13:13 (~2 min after reboot), same node suncomm-o2, prefs AdvertiseRoutes 192.168.100.0/24, tailscale0 up.
- 13:17 (5 min): boot confirmed (LAN, Wi-Fi AP, 5G up) fb_count 1 -> 0; self-test 21 PASS / 3 WARN (lan1+lan2 no cable = expected, root password still temporary) / 0 FAIL. Both APs up (5 GHz ch 128 160 MHz, 2.4 GHz ch 1), 70 °C, ~220 MB RAM used of ~415, CPU Automatic. Evidence recon/checkb1/.
- Next: owner uses it 1-2 h, then 2-3 cold power cycles; then `suncomm-switch stock` + black box copy + zeros env (guarded).
- 13:3x remote speed check (recon/checkb1/speedcheck_1.txt, router-side, 8 streams): router-local downloads 211 Mbit/s with cpu0/cpu1 96/97 % (local https/uclient-fetch = host CPU, NSS cannot help); pretend LAN device via veth 73 Mbit/s (veth is not an NSS port -> host CPU path, cpu1 98 %). Temps 69-70 idle, max 75 °C under full load; CPU 1296 MHz (Automatic). 5G RSRP -104 dBm (quality 8 %). These router-side numbers are NOT comparable with real clients (NSS path: 440-500 Mbit/s on the owner's phone, cores <= 57 %); a real-device Speedtest is needed for check (b).
- 13:30 **feature check (recon/checkb1/featurecheck_1.txt + v6detail_1.txt): 45 PASS / 1 WARN / 1 FAIL -> all features OK.**
  - **IPv6 now works end to end (it did not on the earlier images / on stock):** router global v6 + default route + ping6; LAN gets the operator /64 (ip6assign 64), odhcpd running; a pretend home device gets a PUBLIC 2402:… SLAAC address (plus the ULA fd05:…), uses the 2402 address as source, IPv6 ping + ipv6.google.com load; no NAT66 needed.
  - IPv4 + DNS + generate_204, client DHCP (192.168.100.34), TTL rule (4 nft rules), 5G-only lock, ASUS reservation .73, both APs, signal lights, watchcat (restart_iface), SQM cake, nlbwmon, driver feed, http->https, modem status page, Speed tuning applied, NSS drv + ECM loaded, flow offloading 0, packet steering 0, Tailscale running + 192.168.100.0/24 + kept on upgrade, black box, boot confirmed, no test flags, no kernel errors.
  - FAIL "web page answers" = test artefact: /cgi-bin/luci/ answers 403 (login form) without a session, uclient-fetch treats that as an error; ports 80/443 listen, static files load over https, login proven in check (a). WARN ASUS no reply: nothing at home connected (0 Wi-Fi clients, owner away).
- Live watch (recon/checkb1/watch.sh -> watch.txt): one line per minute over Tailscale (Mbit/s, cores, MHz, temp, Wi-Fi clients, 5G data, black-box event); ends after 8 h or when stock answers.
- 14:5x owner: Bandwidth Monitor (nlbwmon) page empty. Confirmed: nlbwmon runs, config OK (local_network incl. lan, db /etc/nlbwmon), conntrack acct + events on, nf_conntrack_netlink loaded, 52 conntrack entries - but `nlbw -c show` stays empty even after a pretend LAN device downloaded 10 MB + a web page (recon/checkb1/nlbw_test.txt). Suspect: nlbwmon started at boot with the build date (Dec 3, no RTC) and the NTP jump to Dec 8 broke its period/timer. Test = restart nlbwmon (runtime): BLOCKED by the permission system for Claude -> asked the owner (she can restart it in LuCI System -> Startup, or approve). Fix idea for the image: restart nlbwmon once after the first NTP sync (/etc/hotplug.d/ntp, ACTION=stratum). NSS/ECM-offloaded flows may also bypass conntrack counters - check after the restart with a real client.
- LuCI pages: all 58 menu pages that open a view have their view file (recon/checkb1/luci_pages2.txt).
- Interfaces page colours = firewall zones (lan green, wwan red = wan zone, tailscale, port_wan grey = no zone by design: headerless CPU port, the WAN socket's traffic arrives on eth0 in br-lan). WAN socket: link 2500 Mb/s, the ASUS is plugged in there and uses the router (DNS conntrack from .73); ASUS ignores ping (normal for its WAN side). LAN1/LAN2 no cable.
- 15:0x **every LuCI page checked through its back-end calls** (recon/checkb1/luci_backend_1.txt + luci_recheck.txt): Status (overview, routing, logs, processes, realtime graphs, connections, channel analysis, firewall), System (time, LEDs, SSH, Software/apk, Startup, cron, mounts, backup list, Firmware switch, reboot), Network (interfaces, wireless, DHCP/DNS v4+v6, hostnames, diagnostics ping/nslookup/traceroute, firewall fw4 check, ports, Cellular/ModemManager, SQM, Speed tuning), Services (HTTPS DNS proxy running with force-DNS, Statistics/collectd with data, Watchcat, Tailscale). 5 first-run FAILs were test mistakes (log read streams, timezone key, fw4 has no daemon, "Modem" case, realtime needs warm-up) -> all OK on recheck.
- **Real problems: 2.** (1) Bandwidth Monitor records nothing. (2) **Adblock enabled but 0 blocked domains**: it ran at boot (build date, before 5G was up) and got no lists. Common cause: boot before internet/real time. Fix for the next image: notes/openwrt-port/nss/files/etc/hotplug.d/ntp/90-suncomm-after-timesync (after the first NTP sync: restart nlbwmon, reload adblock). Live test of the fix = restart/reload now: blocked for Claude by the permission system -> owner. If nlbwmon still shows nothing after a restart, NSS/ECM offload bypassing conntrack counters is the next suspect.
- 15:1x owner restarted nlbwmon + adblock in LuCI. **Adblock FIXED** by the restart: 331 198 blocked domains, doubleclick.net -> NXDOMAIN (recon/checkb1/nlbw_test3.txt) -> the ntp hotplug fix is right for adblock.
- **Bandwidth Monitor still empty after the restart -> not the date. Cause = NSS:** the whole conntrack table counted only 11 849 bytes while MBs were downloaded (ECM had 2 TCP flows accelerated), i.e. offloaded traffic never updates the conntrack byte counters nlbwmon reads; nlbwmon's table stays [] even for small non-offloaded flows (ECM also hooks conntrack events: ecm_conntrack_notifier; possible clash with ctnetlink events - not proven). nlbwmon cannot work as is on the NSS image. Options: (a) remove the page from the image; (b) per-device usage from NSS/ECM statistics (custom work, research); (c) keep nlbwmon only for the non-NSS fallback. Owner to choose.

## Image b (2026-12-08 17:14) and build c
- Build b OK (ALL_KMODS fix: 1067 kmods selected, 0 failed); kernel fingerprint now c782ae40… (kernel config changed by ALL_KMODS -> needs a short re-check on the router). Tailscale page in, version label "Suncomm O2 NSS 2026-12-08", Automatic default, Tailscale id 7178aaee, no test files. Driver store export: recon/openwrt_build_main/driver_store_nss/feed (1164 kmod-*.apk, 45 MB) - still to publish (strip base packages, re-sign index, add folder c782ae40… to the driver-store branch; owner pushes).
- A formatting bug in my build-script edit (newline inside `tr`) stopped the script after "BUILD OK", before copying the images; images + store copied out by hand from bin/; script fixed (tr -s '[:space:]'). The first "verified" copy was the previous image -> deleted, re-made from the real build b.
- Build c started 17:2x: + ntp hotplug fix (adblock reload / nlbwmon restart after first time sync) + Bandwidth Monitor removed. Copy -> final_candidate_20261208c.

## Image c on the router (2026-12-08 19:23, remote over Tailscale) — round checkc1
- Check (b) on image ts ended 19:17 after ~6 h without a problem (recon/checkb1/watch.txt, black box recon/checkb1/rootfs_data.ubifs.gz): suncomm-switch stock, black box copied, zeros env (guarded, fcd6bcb5), then image c (final_candidate_20261208c, factory md5 1ae0663a…) installed: ubiformat rc=0, kernel read-back = build, env_install_v2.
- OpenWrt on Tailscale ~75 s after the reboot. Label "OpenWrt SNAPSHOT r0-413c855 · Suncomm O2 NSS 2026-12-08" on Status; boot confirmed; **Adblock fix works by itself** (first time sync 19:26 -> reload -> 331 148 domains); Bandwidth Monitor gone; Tailscale page present; driver feed points to c782ae40….
- Feature + page checks (recon/checkc1/): same results as image ts apart from: **Tailscale AdvertiseRoutes was null** - tailscaled 1.106 rewrote the copied state on first start (md5 7178aaee -> 313ca94b) and dropped the route. Restored at runtime (`tailscale set --advertise-routes=192.168.100.0/24`); permanent fix for the next build: /etc/init.d/suncomm-tailscale-prefs (re-applies routes + accept-routes=false at every boot). RAM: ~95 MB available (Adblock list in dnsmasq ~27 MB) - self-test WARN threshold, fine.
- Self-test: skips the data-usage check when nlbwmon is not installed (private + final-image copy).
- Driver store: the build's own export step died silently after "BUILD OK" (feed folder empty) -> exported by hand; signed index made with the NSS tree key (apk mkndx --sign-key, 1164 kmods; router trusts the key, md5 31af3f3a… in /etc/apk/keys). Added as folder c782ae40… to the local driver-store branch (commit 104a6f5); owner pushes.
- 22:1x **owner phone Speedtest on image c (Automatic CPU): 490, 487, 469 Mbit/s** (stock 425; image ts B/schedutil 436-470, fixed 1296 468-500). Router: peak wwan0 610 Mbit/s in the last 13 min (black-box samples), 65 °C, 2 Wi-Fi clients on 5 GHz, RESULT DATA OK.
- 22:15 owner power restart (boot 2): DATA OK at 57 s, boot confirmed, Adblock reloaded by itself (331 433 domains), Speed tuning applied, NSS ECM 137 flows, 5G RSRP -100. **Owner Speedtest only ~44 Mbit/s: the phone joined 2.4 GHz** (one client on phy0-ap0 since +135 s, link 69/49 Mbit/s HE-MCS 4-5, -72 dBm); 5 GHz DFS CAC finished +90 s. Same SSID on both bands -> phone choice. Fix options: A band steering (usteer, 802.11k/v) - recommended; B separate SSIDs. **Tailscale AdvertiseRoutes null again after the reboot** (runtime `tailscale set` did not survive) -> re-applied by hand; the boot-time re-apply (suncomm-tailscale-prefs) is required in the next build.

### 2.4 GHz slow report (owner, 2026-12-08 ~22:40, image c)
- Owner: 2.4 GHz gives ~44 Mbit/s close to the router, <20 far away; "can't connect to ASUS Wi-Fi".
- Settings OK: ch1, HE20, 27 dBm, country MY; caldata loads (no ath11k errors). Evidence recon/checkc1/wifi24_asus.txt, wifi24_survey.txt, wifi24_scan.txt.
- Channel 1 busy 45% (640 of 1412 s), own tx+rx only ~78 s -> ~40% of airtime taken by neighbours. Scan: ch1 = 10 networks (strongest -69), ch6 = 3 (strongest -79), ch11 = 4 incl. one at -24 dBm (almost certainly the ASUS next to the router).
- Phone at the time was on 5 GHz at -86 dBm (very weak, VHT-MCS 4-5 80 MHz).
- ASUS on the WAN socket: lease .73, REACHABLE, 73 connections -> the ASUS itself has internet through our router; the "can't connect" is on the ASUS Wi-Fi side (needs owner detail).
- Proposed: 2.4 GHz -> channel 6 (least crowded); next build default ch6 (or auto with ACS).
- 22:5x owner said yes -> `uci set wireless.radio0.channel=6; uci commit wireless; wifi up radio0` (--allow-write): 2.4 GHz now ch6 20 MHz 27 dBm; 5 GHz unchanged (ch128). TODO next build: default 2.4 GHz channel 6.
- ASUS: phone could see the ASUS Wi-Fi but not join; a little later it joined by itself and gave 368 / 280 / 320 Mbit/s (ASUS -> our router -> 5G). Likely the ASUS was still starting up after the router restart (its WAN gets an address only once our router is up). No fix needed.

### Software page empty (owner, 2026-12-09, image c)
- `apk update` failed with code 2 because of two HTTP 404 feeds: (1) distfeeds `.../aarch64_cortex-a53/nss/packages.adb` (the fork's own feed, not on downloads.openwrt.org); (2) the driver store on raw.githubusercontent.com: the GitHub repo is PRIVATE (even main/README.md and the repo page give 404 without login), so the router cannot download it. The driver-store branch itself is pushed (104a6f5, packages.adb present).
- Next build: etc/uci-defaults/96-suncomm-feeds removes the nss line. Driver store needs a public place (owner decision: make the repo public, or a separate public repo for the driver store only).
- Phone 585 Mbit/s on our 5 GHz (best so far, 2026-12-09 ~05:50; chip 65 °C, 1296 MHz, up 7 h 39 min).
- 2026-12-09 public-repo check (scan of all 102 commits, 4245 files, both branches; values never printed; script in session scratchpad):
  - NOT found anywhere: Wi-Fi password, IMEI, ICCID, IMSI, phone number, Tailscale/ZeroTier keys, private keys.
  - Only in OLD history (not in today's files): Tailscale IP (9 files), owner first name (65 files), 5 device MAC addresses.
  - In today's files: the temporary router password 'admin' is documented (firstboot H9) -> must be changed before going public.
  - Every commit carries the owner's organisation email as author (z***@ domain) -> public history would show it.
  - Upstream patch headers contain an upstream developer's public gmail (normal for Linux patches).
  - Recommendation: do not flip the private repo; publish a fresh copy (1 commit, GitHub noreply author) of main + driver-store.
- 2026-12-10 owner "yes, remove broken link": router feeds fixed at runtime (backups /tmp/*.list.bak): nss line deleted, driver-store line commented "(off until the public driver store exists)"; `apk update` OK, 9986 packages, rc 0.
- 2026-12-10 public project prepared (owner "yes"): README.md = new hand-written user guide (works/doesn't table, safety, install, first-start checklist, technical details, methods, disclaimer); STATUS.md = generated dashboard (make_readme.py now writes STATUS.md); docs/GITHUB_SETUP.md = rename private repo to -dev, new public repo with the original name, settings list. Fresh copy F:\p-suncomm-public: 2 commits (main 9e46eea, driver-store b6c010c), author/committer = GitHub noreply; scan clean (no name/email/PC user/Tailscale IP/MACs/IMEI/ICCID/Wi-Fi key; only the documented temporary 'admin' + upstream patch author emails). PC user folder replaced by %USERPROFILE% in docs. Not pushed (owner pushes).
- 2.4 GHz radio facts: 2x2 (antennas 0x3), HE40 supported, now HE20 ch6, channel busy ~14% after the move. 44 Mbit/s close is below what a 2x2 HE20 link should give (~100-150 real) -> next test: HE40 on 2.4 GHz with the phone close by (owner yes needed).
- 2026-12-10 public project ONLINE: github.com/alwaris86/suncomm-o2-pro-m01m43-openwrt (public, GPL-2.0, description set; topics still empty, wiki still on). Driver store raw URL answers 200. Owner wants a clearer non-coder guide + pros/cons -> docs/STEP_BY_STEP.md (Parts 1-7, tools, expected output, problems table, words) + README pros (13) / cons (13). Public copy commit 5149b4b (owner to push). Old ZeroTier default IP in suncomm_config.py blanked (it was in the first public commit; private-range address of a removed network, harmless).
- 2026-12-10 owner yes: driver feed re-enabled on the router with the public URL (suncomm-o2-pro-m01m43-openwrt): apk update OK, 11052 packages, kmods found. Guide: model check via hostname M01M43 (stock uci hostname, not on the label), Suncomm-update section. Public copy commit waits for owner push.

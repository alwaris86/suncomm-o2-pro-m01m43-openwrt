# 01 · Processor (SoC) — Qualcomm IPQ5018

**What it is:** the main chip: 2 × ARM Cortex-A53 cores, plus clocks, a crypto engine, a random number generator and
one-time fuses (QFPROM). Runs Linux 6.18 in 64-bit mode (stock: Linux 4.4 in 32-bit mode).

| Setting | Value | Notes |
|---|---|---|
| CPU speed (stock) | 1008 MHz fixed | |
| CPU speed (OpenWrt default) | **Automatic** 1008–1296 MHz (`schedutil`) | Speed tuning page; 1296 MHz proven stable (≤ 77 °C) |
| Highest safe speed | **1296 MHz** | 1392 MHz froze the chip 3 of 3 times (test oc1, 2026-12-07) |
| Core balancing | on: modem receive work on core 1 | `suncomm-tune`, RPS mask |
| GRO on the modem link | off | with NSS, bundled packets would bypass the accelerator |
| Secure boot fuse | **not blown** | this is why unsigned OpenWrt can start |
| Temperature limit | 100 °C (thermal zone) | seen 65–77 °C under full load |

**Files**
- `dts/soc-clocks-crypto.dtsi`: sleep clock 32 kHz, XO divider, crypto/BAM/PRNG/QFPROM enabled.
- `dts/overclock-test.append.dtsi`: 1392/1488 MHz steps, **test builds only** (`OCTEST=1`).
- `files/nss/…suncomm-tune…`: the *Network → Speed tuning* page, its settings file (`/etc/config/suncomm-tune`) and the script that applies them at boot and when the modem link comes up.

**Change it:** default CPU mode = `option cpu` in `files/nss/etc/config/suncomm-tune` (`schedutil`, `performance`, `stock`).
Never add speed steps above 1296 MHz to a normal image.

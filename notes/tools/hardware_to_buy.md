# What to buy for the Suncomm O2 Pro (M01M43) (checked 2026-11-29)

## 1. USB-serial (UART) adapter — needed (checklist B1)
- **Buy one that can do BOTH 1.8 V and 3.3 V logic.**
  - Examples: an FT232RL or CH343 board with a VCCIO / 1.8–3.3–5 V jumper.
  - Or a 3.3 V adapter plus a small bidirectional 1.8 V ↔ 3.3 V level-shifter board.
- **Why:** the IPQ5018 has 1.8 V I/O banks. The NOR flash on our board is a 1.8 V part (see §2), so the UART pins (J45) might also be 1.8 V. No public document says which for this board.
- **On the day, measure first** (`openwrt-port/final-image/uart_j45.md`):
  - Find GND by continuity to the metal shield (power off).
  - With power on, measure TX against GND while the router boots. It idles **≈ 3.3 V → use 3.3 V mode**, or **≈ 1.8 V → use 1.8 V mode**.
  - **Never 5 V. Never connect VCC.**
- Also: 3 female–female jumper wires, maybe a 3-pin 2.54 mm header (J45 has through-holes), and a cheap multimeter.

## 1b. USB-Ethernet adapter — needed for any TFTP/cable work
- Needed for P7, the UART-day RAM boot and RESTORE Level 1/2. **This laptop has no Ethernet port** (found 2026-11-30).
- Any USB 3.0 gigabit adapter (RTL8153 / AX88179) works on Windows without drivers.

## 2. SPI flash programmer — optional insurance (checklist A8)
- The boot flash is a **GigaDevice GD25LQ32** (stock kernel: `m25p80 spi32766.0: found gd25lq32 … (4096 Kbytes)`).
- **It is a 1.8 V chip** (GD25LQ32C/D/E: 1.65–2.0 V supply, "1.8V Uniform Sector … Serial Flash").
- **A plain CH341A programmer drives 3.3 V and can damage it.** If you buy a programmer, get:
  - CH341A **plus a 1.8 V adapter board** (sold together as "CH341A + 1.8V adapter + SOIC8 clip"), or
  - a programmer with native 1.8 V support (e.g. CH347-based with 1.8 V mode).
  - Plus a **SOIC-8 test clip**.
- Only needed if the NOR boot chain is ever damaged, which our plan never writes. We already have the full NOR image (`recon/flash_images/nor_full_4MB.bin`) to write back in that case.

## Not needed
- A NAND programmer (the NAND is restored via U-Boot/OpenWrt + UART, Level 2).
- Anything for the modem (its settings stay inside the modem).

## 3. Powerful options (one board can cover UART + SPI)
- **CH347 module (USB-HS → UART + SPI + I2C + JTAG), version with a 1.8 V / 3.3 V switch.** Cheap, and supported by `flashrom` (programmer `ch347_spi`). It covers both the console (B1) and the 1.8 V boot-chip programmer (A8) with one board. Check that the listing shows the 1.8 V option.
- **Tigard (FT2232H, adjustable 1.8–5 V target voltage).** Higher-quality "pro" choice: UART + SPI (flashrom `ft2232_spi`) + JTAG (OpenOCD).
- **8-channel 24 MHz logic analyzer + PulseView (sigrok).** Clip it on J45 and power on: it shows which pin carries boot text (TX) and decodes 115200 baud automatically, so there is no guessing of TX/RX. (Inputs are fine for 3.3 V. At 1.8 V most clones still read logic high; check the listing's threshold.)

## 4. Software (free; ready or noted)
- `notes/tools/uart_assistant.py` (ours): auto-finds the COM port, logs everything to `recon/uart/`, catches the 1-second autoboot pause, and runs only read-only U-Boot commands (built-in blocklist). Self-test: `python notes/tools/uart_assistant.py --selftest --port fake`.
- PuTTY or Tera Term: manual terminal with logging.
- `notes/tools/tftp_ro_server.py` (ours): TFTP that works behind Docker Desktop (tested).
- flashrom: SPI read/backup with CH341A + 1.8 V adapter, CH347, or FT2232H.
- Depthcharge (NCC Group, Python): automates U-Boot console reads (memory/flash). Optional, for reading the unbacked NOR tail (H7) read-only.

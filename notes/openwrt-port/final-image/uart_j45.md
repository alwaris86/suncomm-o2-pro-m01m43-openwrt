# J45 = serial console? Safe check with a multimeter (TO VERIFY)

Status 2026-11-29: **J45 is very likely the UART console, but its pin order is NOT known yet.** No public pinout exists for the Suncomm O2 Pro / board "M01M43 V1.2". Everything below says how to find the order safely, before the USB-serial adapter touches the board.

## What we know
| Fact | Source |
|---|---|
| J45 = 3-pin through-hole header at the left edge next to the IPQ5018; the **square pad = pin 1** | PCB photos `photos/20261129_173806/173812/173819.jpg` (findings "PCB photos") |
| Console = SoC UART `blsp0_uart0` on GPIO 20/21, Linux `ttyMSM0`, **115200 8N1**; logic level NOT documented (sibling M01K43: 3.3 V; IPQ5018 has 1.8 V banks) → measure | stock DT + stock bootargs; DTS `serial_0_pins` |
| The closest relative, **AlwayLink M01K43** (same ODM: same `ledeinfo` partition, LAN IP 192.168.100.1, recovery TFTP server 192.168.2.88 like our U-Boot's `bootrecovery`, same WPS/Reset/RFKill buttons): "3.3 V TTL header on PCB, 115200 8N1, no flow control; attach 3.3 V USB-UART (TX, RX, GND)". No pin order given | OpenWrt commit db7d264e47 (`recon/agent_20261129/alwaylink_m01k43_commit.txt`), PR openwrt/openwrt#22818 |
| Other IPQ5018 boards use different orders: Linksys MX2000 "GND, -, RX, TX, -"; Linksys FGW5500 4-pin J9. **There is no fixed IPQ5018 rule**, so measure | OpenWrt forum threads (Linksys MX2000/MX5500, FGW5500) |
| A 3-pin header usually has **no VCC** pin (GND, TX, RX). Do not assume it: the measurement below also catches a VCC pin | general practice |

"TX" and "RX" below are seen **from the router**: router TX = the pin where the router *talks*.

## You need
- A digital multimeter (any cheap one), set to **DC volts, 20 V range** and **continuity/beep**.
- The switchable USB-serial adapter (1.8 V / 3.3 V), set to the level measured in Step 2 (some have a jumper). **Never 5 V.**
- 3 female-female jumper wires ("Dupont"). If J45 has only holes and no pins, a 3-pin 2.54 mm header pushed in at a slight angle can hold for a test. Soldering a header is better; ask someone who can solder if unsure.

## Step 1 — power OFF: find GND (no risk)
1. Unplug the 12 V power. Wait 10 seconds.
2. Multimeter on **continuity (beep)**. Put one probe on a big metal part that is ground: a metal shield can over the chips, a screw hole ring, or the metal shell of a LAN socket.
3. Touch each J45 pin with the other probe. **The pin that beeps (about 0 Ω) = GND.** Write it down (pin 1 = square pad, then 2, 3).
4. The other two pins must **not** beep to ground. If two or three pins beep, stop and send a photo: it may not be a UART.

## Step 2 — power ON: find TX
Careful here: the board is live. Hold the probes steadily and do not let a probe tip touch two pins at once.
1. Multimeter on **DC volts (20 V)**. Black probe on the GND pin from step 1 (or the shield).
2. Red probe on one of the two other pins. Plug in the 12 V power **while watching the display** for 15 seconds:
   - **TX:** the reading **jumps and wobbles** (for example 2.8–3.3 V) during the first seconds of boot, because the boot text goes out there. Then it stays at ~3.3 V when quiet (or ~1.8 V if the board uses 1.8 V logic).
   - **RX:** steady (often ~3.3 V, or ~1.8 V on a 1.8 V board, from a pull-up, sometimes ~0 V or a low floating value). It does not wobble at boot.
   - **VCC (should not exist here):** a rock-steady 3.3 V (or 5 V / 1.8 V) from the first moment. If a pin shows a steady **5 V**, stop. If TX idles at **~1.8 V**, the board uses 1.8 V logic: switch the adapter to 1.8 V (hardware_to_buy.md §1).
3. Unplug power, move the red probe to the other pin, and repeat. You need **both** results to decide.
4. Expected result: one pin GND, one pin wobbling (TX), one steady (RX). Take a photo of the multimeter with the J45 pin numbers written on paper next to it, and send it.

## Step 3 — wiring (power OFF)
| Adapter pin | goes to J45 pin | note |
|---|---|---|
| GND | GND (from step 1) | connect first |
| RX  | router **TX** (wobbling pin) | crossed over |
| TX  | router **RX** (steady pin) | crossed over |
| VCC / 3V3 / 5V | **nothing** | the router powers itself |

Then: PC → PuTTY → Serial, COMx, **115200**, 8N1, flow control **None**, logging on (see `notes/tools/uart_day.md` §1). Power on the router. You should see the boot text within 1–2 s.

## If it does not work
| Symptom | Likely cause | Fix |
|---|---|---|
| Nothing on screen | RX/TX swapped, wrong COM port | power off, swap the two signal wires (this is safe at the measured logic level) |
| Garbage characters | wrong speed | check 115200; check GND is connected |
| Text appears but typing does nothing | adapter TX not reaching the router RX, or RX path not fitted on the board (seen on the Lite-On WPX8324 IPQ5018) | check the wire; look for an empty resistor spot near J45 (photo) |
| Boot stops / router acts odd with the adapter plugged in | adapter powering the board through TX | power the router first, plug the adapter USB in second; never connect VCC |

## Safety summary
- The switchable adapter, set to the level measured in Step 2; never 5 V, never connect VCC, GND first.
- Measure with power **off** (beep) before measuring with power **on** (volts).
- Do not type anything into U-Boot except the read-only commands in `uart_day.md` (and never `bootrecovery`, `saveenv`, `erase`, `write`).
- Nothing in this procedure writes to the router.

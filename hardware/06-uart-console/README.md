# 06 · Serial console (UART)

**What it is:** a text console on pads J45 on the board, for engineers. **Not needed to install or use OpenWrt.**

| Setting | Value |
|---|---|
| Port | `ttyMSM0` (U-Boot: serial@78AF000) |
| Speed | 115200 baud, 8N1 |
| Pins | RX GPIO 20, TX GPIO 21 |
| Adapter | **1.8 V / 3.3 V** USB-TTL only (never 5 V); measure the TX idle voltage first |

**Files:** `dts/uart-console.dtsi`, `uart_j45.md` (pad notes).

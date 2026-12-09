# Status pictures — how they work

The main README shows two status pictures, both made from one data file, `notes/status_matrix.json`:

1. **Treemap** (`docs/status/treemap.svg`, at the top, in the style of the AnyPS5 project) with a badge row above it.
2. **Status matrix** (`docs/status/hardware_matrix.svg`, lower down): every part as a small labelled box inside its block.

## The treemap (top of the README)

- The dark panel is split into **3 tiers** (see below). Each tier holds its **blocks** (for example "Boot chain"),
  and each block holds its **parts** as rectangles (tiles).
- **Tile size = weight** (how big or important the part is). A big tile matters more than a small one.
- **Green fill rises from the bottom = progress.** Fully green = done, half green = half done, grey = not started.
- **Red outline = blocked** (needs something we do not have, or it was tried on the router and failed).
- Headers show `% (done weight / total weight)`, for example `Critical for install: 78.03% (71.4/91.5)`.
  Block strips show the block's weighted %.
- Hovering over a tile (when the SVG is opened on its own) shows the note, evidence class and evidence file.

### Tiers

| Tier | Blocks | Why |
|---|---|---|
| **Critical for install** | Boot chain, NAND flash, Tests & safety, NOR flash | Everything that must work before OpenWrt may be written into a flash slot: U-Boot hand-over, the NAND install path, the backups and the way back to stock. |
| **Core hardware** | Ethernet, 5G modem, Wi-Fi, SoC & RAM | What makes the router useful once OpenWrt runs. Not needed for a safe install, but needed before it can replace stock. |
| **Software & extras** | OpenWrt software, LEDs & buttons | Image build, settings and comfort features (LuCI, Tailscale, signal LEDs, buttons). |

Tiers are listed in `"tiers"` at the top of the JSON. A block not listed in any tier is still drawn, in an extra "Other" tier.

### Weights (`"weight"`, optional, default 1)

A relative number per part. Guide used so far:

| Weight | Used for |
|---|---|
| 5–6 | Gatekeepers: OpenWrt boots on the router, NAND install path, Ethernet DSA ports |
| 3–4 | Big features or safety nets: switch driver, LAN/WAN ports, MBIM data, both radios, way back to stock, full backup, N4-auto / N5 |
| 2 | Important single items: CPU/RAM, ART/ledeinfo/U-Boot partitions, device tree, image build, caldata, BDF |
| 1 | Ordinary items: one LED, one button, one setting |
| 0.5 | Small checks: each plain NOR partition backup |

### Progress (`"progress"`, optional, 0.0–1.0)

If a part has no `progress`, its status decides: **solved = 1.0, partial = 0.5, open = 0.0, blocked = 0.0**.
Set `progress` only when the default would be wrong, for example a blocked part where some work is already done
(`NAND install path`: blocked, progress 0.3 — flash drivers and the partition map work, the ECC layout does not).

**Weighted % = Σ(weight × progress) ÷ Σ weight** — for a block, a tier or the whole project.

### Badges (above the treemap)

| Badge | Meaning |
|---|---|
| `port progress` | Weighted % of all parts (same as the treemap title) |
| `OpenWrt boots on router` | `yes` when the part `owrtboot` (Boot chain) is `solved` |
| `blocked` | Number of parts with status `blocked` |
| `last live test` | `"last_live_test"` date in the JSON |
| one per tier | Weighted % of that tier |

The older badges (pre-flash checklist, RAM test, kernel patches, flashed, matrix block average) are kept next to the matrix.

## The status matrix (lower down)

Each **big box** is one block; each **small box** is one part.

| Colour | Status in the data file | Meaning |
|---|---|---|
| Green (filled) | `solved` | Solved and proven. **Hardware parts:** only with PROVEN-LIVE evidence (seen on the real router). **Software-only parts** (build, scripts, settings): PROVEN-OFFLINE is enough |
| Yellow (filled) | `partial` | Partly done: proven on the PC only, inferred from code/sister boards, or done on stock but not yet on OpenWrt |
| Grey (dashed outline) | `open` | Not done or not tested yet |
| Red (filled) | `blocked` | Blocked (needs something we do not have) or tried and failed |

Filled versus outlined also tells the colours apart for colour-blind readers.

- Box % = average progress of its parts (unweighted; uses `progress` when set, otherwise the status default).
- Overall % (matrix) = average of the 10 box percentages, so the matrix % differs from the weighted treemap %.
  The treemap % is the headline number.
- The box % number is green from 80 %, yellow from 40 %, neutral white below (red is kept for blocked parts).

## How the blocks were chosen

They follow the physical router plus the two software sides of the project:
SoC & RAM, NOR flash (one small box per partition mtd0–14 + the unread tail), NAND flash (TRAINING, both
firmware slots, the stock UBI volumes, OpenWrt access), Boot chain (U-Boot facts and the one-shot method),
Ethernet, 5G modem, Wi-Fi, LEDs & buttons, OpenWrt software, and Tests & safety.
Statuses come only from the evidence in [AUDIT.md](AUDIT.md), [ROUTER_STATE.md](ROUTER_STATE.md),
`notes/PREFLASH_CHECKLIST.md`, `notes/software_ramboot_plan.md` and live results such as
`recon/ramtest2/run3/nor_summary.txt` (strict rule: "not seen on the hardware" is never green for a hardware part).
For the flash boxes, green means "backed up, understood and equal to the backup".

## How to update

1. Edit `notes/status_matrix.json`: change a part's `status` (`solved` / `partial` / `open` / `blocked`), its
   `evidence` class (`PROVEN-LIVE`, `PROVEN-OFFLINE`, `INFERRED`, `ASSUMED`, `OPEN`), the one-line `note` and the
   evidence `path`. Optionally set `weight` and `progress`. Update `updated` (and `last_live_test` after a router test)
   at the top. Add or remove parts or whole blocks freely; both layouts arrange themselves. A new block must be added
   to one of the `tiers` (otherwise it lands in "Other").
2. Run from the project root: `python notes/tools/make_readme.py`. It writes:
   - `STATUS.md`, `docs/status/progress.svg` and the checklist badges,
   - `docs/status/hardware_matrix.svg` + `badge-matrix.svg`,
   - `docs/status/treemap.svg` + `badge-progress.svg`, `badge-boot.svg`, `badge-blocked.svg`, `badge-lasttest.svg`,
     `badge-tier-<id>.svg`.
3. A wrong status word, a `progress` outside 0.0–1.0, a `weight` ≤ 0 or a tier naming an unknown block stops the script
   with a clear message.
4. No secrets in the data file (no passwords, keys, IMEI/ICCID, full MAC addresses) — it is in git.

## Optional parts (weight 0) — added 2026-12-01
A part with `"weight": 0` is an **optional extra**: it stays listed in the hardware matrix (label ends with "(optional)")
but is left out of the treemap and the weighted progress, because the install no longer depends on it. Used for the
UART adapter, TFTP recovery, PC Ethernet, U-Boot key stop and the SPI programmer after the cable-free method (spare-slot
test runs, install rehearsals v1+v2, env fallback) proved every step they were meant for. Unweighted block averages
still count them as open.


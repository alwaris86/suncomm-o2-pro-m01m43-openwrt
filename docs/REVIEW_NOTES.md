# Review notes — cross-check before commit (2026-11-30, evening)

Reviewer: Agent D (review / cross-check). No router commands, no Docker, no `git add`/`commit`.
Edits were made **only in `docs/*.md`**. Everything outside `docs/` is listed below for the coordinator.
No secret value is printed in this file; hits are given as file:line only.

Sources used: `notes/software_ramboot_plan.md`, `notes/software_checks.md`, `notes/findings.md`,
`notes/PREFLASH_CHECKLIST.md`, the local evidence log `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md`,
`git log`, `git diff --ignore-cr-at-eol`, and `recon/openwrt_build_main/*/SHA256SUMS`.

---

## 1. Summary for the owner (plain English)

- The new documents agree with the working notes on all the important facts: the router runs the normal
  Suncomm software from the active half, the test copy of OpenWrt sits in the spare half, and the U-Boot
  settings area is back to empty (all zeros, same as the backup).
- **No passwords, Wi-Fi keys or SIM/modem numbers leaked** into any document that goes to GitHub.
- A few older notes still name your GitHub account and an e-mail-style address. They were already in the
  private repository before today. We suggest replacing them with neutral words (list in §5).
- One time in the notes is wrong: the step that put the test copy into the spare half (N3) happened at
  about **14:56–14:58**, not 15:01–15:07. The proof is the router's own uptime counter and the time the
  result was saved to git. Nothing about the router's safety changes.
- The raw router outputs of today are now saved on your PC, and the documents point to them.

---

## 2. What was checked and the result

| # | Check | Result |
|---|---|---|
| 1 | Contradictions docs ↔ docs ↔ sources (state, step names, hashes) | Mostly consistent. 9 issues found; 7 fixed in `docs/`, the rest listed in §5 |
| 2 | Evidence class on every status/claim (OVERVIEW, AUDIT, METHODS, SAFETY) | Gaps fixed (see §3). Class disagreements between OVERVIEW and AUDIT/METHODS fixed toward the stricter class |
| 3 | Secrets leak scan (all `docs/*.md` + all changed/untracked files) | **0 hits** for: the RAM-test Wi-Fi key, the stock Wi-Fi keys, ZeroTier secrets, private keys, `tskey-`, Tailscale node keys, 15-digit IMEI, 19–20-digit ICCID. **Account names/e-mail: 3 pre-existing hits in `notes/`** (§5 C1) |
| 4 | Relative Markdown links in `docs/*.md`, `README.md`, `notes/**/*.md` | **0 broken** (Python check; no link points into git-ignored `recon/` or `photos/`) |
| 5 | Readability of the plain-English tops | OVERVIEW, SAFETY, TIMELINE, METHODS tops are plain. AUDIT §1 still uses jargon (§5 D1). 3 glossary terms added |
| 6 | git hygiene | Untracked = only `docs/*.md`. `recon/`, `photos/`, `suncomm_settings.json` are ignored (`git check-ignore`). No `.bin/.ubi/.itb` tracked. `notes/findings.md`: **0 NUL bytes** (fixed), git treats it as text (`eol=lf`; the 1155 CR are normalised on add) |

### Hash and number cross-check (all consistent)
`fcd6bcb5` (zeros), `9379211b` (marker), `bad22a38` (RAM-boot, P6), `ea955da1` (superseded), `3f01667f` (N2 one-shot),
`52228b01` (N4 block), `a653a36d`/`a6b9c670` (ramtest.ubi md5/sha256), `769b2f25` (RAM-test .itb = N3 volume = J2),
`5bdbfae2`/`066d4716`/`c1694743` (build 5), `a489e2fc` (1G fallback), `f6490584` (NOR image), `1485820d` (Tailscale init):
docs = notes = `ROUTER_OUTPUT_LOG.md` = SHA256SUMS. Sizes 29,398,704 B (.itb) and 30,670,848 B (.ubi) match the log.
`images_final_test/SHA256SUMS` **now exists** (written 15:49, `sha256sum -c` OK): itb `dabab2b6…`, factory `7e7506b5…`, sysupgrade `196e460b…`.

### Current router state — docs vs sources
| Item | Docs say | Source | OK? |
|---|---|---|---|
| Running | stock 3.4.2, mtd17, primaryboot 1 | log "Spare-slot facts" | yes |
| Spare mtd16 | RAM-test UBI, volume "kernel" 232 LEBs | log N3 | yes |
| APPSBLENV | zeros `fcd6bcb5…` | log N2 restore + 16× SAME | yes |
| Tailscale | 1.104.7 autostart | findings, log "Tailscale RAM fix" | yes in docs; **CLAUDE.md l.20 still says "gone after a router reboot"** (§5 A1) |
| memwatch | was "INFERRED, may need restart" | log N2 note: not restarted | **fixed** → "not running since N2 reboot" (OVERVIEW, METHODS, AUDIT TS-7, TIMELINE) |
| Step names | N1b = PC rehearsal 6/6 | plan l.117 | yes (METHODS/TIMELINE/OVERVIEW now say "N1b") |

---

## 3. What I fixed (docs only)

| File | Fix |
|---|---|
| `OVERVIEW.md` | Cited `R/router_writes_20261130/ROUTER_OUTPUT_LOG.md` in 16 places (§2.3 P5/P6/N2 rows; §2.5 S0, S7, P5, P6, NOR, J2, N2, N3; §2.6 running/spare/APPSBLENV/mtd0–15/memwatch). memwatch row → "not running since the N2 reboot" (INFERRED). Classes made consistent with AUDIT/METHODS: NOR 1.8 V → INFERRED; switch 0x6642 → INFERRED (strong); WAN port 7/SerDes 1 → INFERRED; buttons 29/38 → INFERRED; no slot fallback → INFERRED. Added class line for §2.4 build table (PROVEN-OFFLINE). Final-test image row now has its sha256 prefixes. "NOR 16/16" clarified as 15 NOR + NAND TRAINING. Part 1: "Almost everything about the hardware is known"; the owner's backup copies "not yet checked with a fingerprint (A3)"; router "as before" → "with the few settings changes you approved". Renamed "One-shot rehearsal" → "N1b one-shot rehearsal". |
| `AUDIT.md` | Added an "Update after review" block at the top. Rows S0, S7, P1, P5, P6, P8, NOR-16, J2, N-reh, N2, N3, BLD-FT, TS-7 and §5 rows now cite the log / new SHA256SUMS; summary bullet l.11, count table and risk 6 marked as closed/updated. |
| `METHODS.md` | PROVEN-LIVE definition points to the log for 2026-11-30; §2.17 and §2.18 evidence lists cite the log; "Rehearsal" → "N1b rehearsal (PC)"; memwatch status added (not running since N2); "16 boot areas" → "the whole boot chip plus one NAND area". |
| `SAFETY.md` | Rule 5 copy updated with the APPSBLENV exception (as in CLAUDE.md now). mtd17 row: only `rootfs_data`/overlay changed by approved config changes (was "never written" — wrong, the Tailscale autostart lives there). Part 1: "never touched" → "program files never rewritten; a few approved settings changed". Approvals P5/P6/N2/N3 cite the log. Class line added for §2.4 and §2.5. |
| `TIMELINE.md` | N2 → 14:49–~14:56, N3 → ~14:56–14:58 with an explanation note (INFERRED); P6 reboot 14:06:45; "N1b"; memwatch-not-restarted; log citations. |
| `GLOSSARY.md` | Switch MDIO address 29 marked "from sister boards (to confirm on N4)"; "NOR 16/16" clarified; new entries: P/N/S-steps, Overlay / rootfs_data, CGNAT. |
| `README.md` (docs) | Removed the stale note about the 2026-11-29 README text (README was regenerated); added REVIEW_NOTES and the evidence log to the maps. |

---

## 4. Findings that remain (for the record)

1. **N3 time is wrong in the notes** (INFERRED, strong). The log's N3 dmesg lines are at uptime 386–391 s after the N2
   boot (`14:55:24 up 4 min` → boot ≤ 14:51:24) → ~14:57:50 on the router clock; commit `f122499` (14:58:07) already
   contains the N3 result. Correct window: N2 14:49–~14:56, N3 ~14:56–14:58.
2. **P6 reboot time**: plan says 14:06:47, log says 14:06:45. Cosmetic.
3. **"NOR 16/16"** = mtd0–15 = 15 NOR parts + NAND mtd15 TRAINING. Commit message `f122499` and some notes say "NOR 16/16". Docs now say it precisely.
4. **The full mtd0–15 md5 list is still not saved** — the log has only "all 16 SAME" plus 3 prefixes (after P6) and a SAME list (after N2). Next read-only chance: save `md5sum /dev/mtd{0..15}ro` to `recon/`.
5. **memwatch is not running** (RAM-only, lost at the N2 reboot). Restart = RAM only, still needs the owner's yes.
6. Class disagreements that I left as they are (both defensible): `bootrecovery` console-only (METHODS/OVERVIEW: PROVEN-OFFLINE disassembly; AUDIT: INFERRED); UART GPIO 20/21 (OVERVIEW PROVEN-OFFLINE from U-Boot DT; AUDIT INFERRED for "J45 = console").
7. Low-risk identifiers in git-tracked files (not secrets under CLAUDE.md rule 6, listed for awareness): the Windows user folder name in rescue-kit paths (`docs/AUDIT.md`, `docs/GLOSSARY.md`, `docs/README.md`, `docs/SAFETY.md`, several notes); the router's Tailscale address (`docs/GLOSSARY.md`, `CLAUDE.md`); carrier IPv6 /64 prefixes (`notes/enhancements.md:10`, `notes/findings.md` ~727, ~1053–1056).

---

## 5. Changes the coordinator must make (outside `docs/`)

### A. Contradictions
- **A1** `CLAUDE.md` (20)
  old: `the router runs Tailscale **in RAM** as \`suncomm-o2\` = **<tailscale-ip>** (v1.104.7, userspace, advertises 192.168.100.0/24; gone after a router reboot — restart steps in notes/findings.md "Tailscale tunnel").`
  new: `the router runs Tailscale as \`suncomm-o2\` = **<tailscale-ip>** (v1.104.7, userspace, advertises 192.168.100.0/24). It **autostarts at every boot** (\`/etc/init.d/tailscale\` + \`/overlay/tailscaled.state\`; binary downloaded to RAM and sha256-checked) — notes/findings.md "Tailscale 1.104.7 autostart".`
- **A2** `notes/software_ramboot_plan.md` (129)
  old: `- **N2 ✅ (14:49–15:00)**` → new: `- **N2 ✅ (14:49–~14:56)**`
- **A3** `notes/software_ramboot_plan.md` (130)
  old: `- **N3 ✅ (15:01–15:07)**` → new: `- **N3 ✅ (~14:56–14:58; corrected from dmesg uptime 386–391 s after the 14:51 boot and commit f122499 14:58)**`
- **A4** `notes/software_ramboot_plan.md` (104)
  old fragment: `**[State change 2026-11-30 15:07:` → new fragment: `**[State change 2026-11-30 ~14:58:`
- **A5** `notes/findings.md` (1213)
  old fragment: `N3 ✅ live (15:01–15:07, the owner:` → new fragment: `N3 ✅ live (~14:56–14:58, the owner:`
- **A6** `notes/PREFLASH_CHECKLIST.md` (50) D4
  old fragment: `+ final-test (images_final_test/, no SHA256SUMS yet) | \`recon/openwrt_build_main/images/\` + SHA256SUMS (itb 24.2 MB, sha 22978a54…); contents verified:`
  new fragment: `+ final-test (images_final_test/, SHA256SUMS 2026-11-30 15:49: itb dabab2b6…) | \`recon/openwrt_build_main/images/\` + SHA256SUMS (build 5 itb 27.6 MB, sha 5bdbfae2…); contents verified on build 2 (itb 24.2 MB, sha 22978a54…):`
  Then re-run `python notes/tools/make_readme.py` (README must not be edited by hand).
- **A7** `notes/tools/uart_day.md` (59)
  old fragment: `**2.5G PHY at mdio1 address 6 (read-only, needs mdio-tools in build 4):**`
  new fragment: `**2.5G PHY on mdio1, address 0 or 6 (read-only; mdio-tools is in build 4/5 and the RAM-test image):**`
- **A8** (local, not in git) `recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md` headings
  `## N2 — … 14:49–15:00` → `14:49–~14:56`; `## N3 — … 15:01–15:07` → `~14:56–14:58 (corrected, see docs/TIMELINE.md)`.

### B. Evidence citations in notes (optional but recommended)
- **B1** `notes/software_ramboot_plan.md` — add one line under "Results on the router": `Raw router output (verbatim): recon/router_writes_20261130/ROUTER_OUTPUT_LOG.md (local only).`
- **B2** `notes/findings.md` 2026-11-30 section — same line, and: `memwatch not restarted after the N2 reboot (14:51) → not running.`

### C. Personal identifiers (pre-existing, already committed; private repo)
- **C1** `notes/AUTOPILOT.md` (94, 95) and `notes/unfinished_jobs.md` (95) contain a GitHub login name in a repo URL,
  a second cached account name, and an e-mail-style remote URL. Replace with neutral text, e.g.
  `the owner created a PRIVATE GitHub repo (name in her account)`, `the cached (wrong) GitHub account`,
  `remote URL with the owner's username`. Note: earlier commits (and the earlier account identifier on
  `notes/findings.md` l.1177, now replaced) remain in git history; that is acceptable only while the repo stays private.

### D. Readability
- **D1** `docs/AUDIT.md` §1 (Summary for the owner) uses technical words ("mtd16, physical 0x80000", "mtd10 0:APPSBLENV",
  "NOR exception"). Suggest one plain sentence per bullet, e.g. "the spare half of the memory now holds the test copy, not the old 2023 Suncomm version". (Left unchanged: it is the auditor's signed text.)

### E. Outside the repo (auto-memory)
- **E1** Memory note "Tailscale plan" says Tailscale was removed from stock; it was re-added on 2026-11-30 with autostart.
- **E2** Memory note "REMIND: adapter + reset test": the reset-button TFTP test was DROPPED (AUDIT §4 G); keep only the adapter part, and add "USB-Ethernet adapter" (PC has no Ethernet port).

# GitHub setup — public project (owner steps, website, about 20 minutes)

Written 2026-12-09. The working project stays **private** (full history). The public project is a **fresh copy**:
one commit, no history, author = GitHub's anonymous noreply address. It is made by Claude in `F:\p-suncomm-public`
and checked for private data before you push it.

## 0. Your account (once)
- github.com → your picture → **Settings → Emails**: ✅ *Keep my email addresses private*, ✅ *Block command line pushes that expose my email*.
- **Settings → Password and authentication**: ✅ two-factor authentication.

## 1. Private project
No change: `alwaris86/suncomm-o2-pro-openwrt` stays **Private** (full history, working project).

## 2. Create the public project
github.com → **+ → New repository**
| Field | Value |
|---|---|
| Owner / name | `alwaris86` / `suncomm-o2-pro-m01m43-openwrt` |
| Description | `OpenWrt for the Suncomm O2 Pro (M01M43) 5G router - IPQ5018, NSS offload, Quectel RM520N-GL. Keeps the stock firmware as a safety net.` |
| Visibility | **Public** |
| Object format (hash algorithm) | **SHA-1** (the prepared copy uses SHA-1; a SHA-256 project cannot receive it, and many tools do not support SHA-256 yet) |
| Add README / .gitignore / licence | **all OFF** (the copy already has README, .gitignore and the GPL-2.0 LICENSE) |

Then in `F:\p-suncomm-public`: `git push -u origin main` and `git push origin driver-store`.

## 3. "About" box (gear icon next to About)
- Website: `https://github.com/alwaris86/suncomm-o2-pro-m01m43-openwrt#readme`
- Topics: `openwrt` `ipq5018` `qualcommax` `ipq50xx` `nss` `5g-router` `cpe` `quectel` `rm520n-gl` `rtl8367s` `rtl8221b` `ath11k` `firmware` `embedded-linux`
- ✅ Releases, ❌ Packages, ❌ Deployments.

## 4. Settings → General → Features
✅ Issues (forms come from `.github/ISSUE_TEMPLATE/`) · ❌ Wikis · ❌ Discussions (optional later) · ❌ Projects · ❌ Sponsorships

## 5. Settings → Rules → Rulesets → New branch ruleset
Name `protect`, Enforcement **Active**, targets `main` and `driver-store`: ✅ *Restrict deletions*, ✅ *Block force pushes*.

## 6. Settings → Code security
✅ Private vulnerability reporting · ✅ Secret scanning · ✅ Push protection · ✅ Dependabot alerts

## 7. Settings → Actions → General
*Disable actions* (the project uses none).

## 8. Collaborators
Nobody. Only you can change the project.

## Never upload
Flash backups, `*.bin` / `*.itb` / `*.ubi` images, photos of the router label, `suncomm_settings.json`,
`CLAUDE.local.md`, anything from `recon/` (images there contain the Wi-Fi password and the Tailscale key).

---

## Older notes (private project, 2026-11-29)

These settings live on github.com, not in the files. Everything else (README, license, templates) arrives with a
normal `git push`.

## 1. Push the files first
`git push` as usual. The repository then has: LICENSE (GPL-2.0), README with badges, CHANGELOG, CONTRIBUTING,
SECURITY, CODE_OF_CONDUCT, issue forms and a pull-request template (`.github/`).

## 2. "About" box (repository main page → gear icon next to "About")
- **Description:**
  `OpenWrt port for the Suncomm O2 Pro 5G CPE (Qualcomm IPQ5018, RTL8367S, RTL8221B, Quectel RM520N-GL, QCN6122) — research, tools and docs`
- **Website:** `https://github.com/alwaris86/suncomm-o2-pro-openwrt#readme`
- **Topics** (type each, press Enter):
  `openwrt` `ipq5018` `qualcommax` `ipq50xx` `5g-router` `cpe` `rm520n-gl` `quectel` `rtl8367s` `rtl8221b`
  `ath11k` `device-tree` `firmware` `embedded-linux` `u-boot`
- Tick **Releases** and untick **Packages** and **Deployments** (cleaner sidebar).

## 3. Settings → General → Features
- ✅ **Issues** (the forms in `.github/ISSUE_TEMPLATE/` appear automatically)
- ✅ **Discussions** (optional: questions and test reports in a forum style)
- ❌ Wikis, ❌ Projects (not needed; the docs are in `docs/`)

## 4. Settings → Code security
- ✅ **Private vulnerability reporting** (used by `SECURITY.md`)
- ✅ **Secret scanning** and **Push protection** (blocks a push that contains a password or key)

## 5. Create the release v0.1.0 (Releases → "Draft a new release")
1. **Choose a tag:** type `v0.1.0` → "Create new tag on publish". Target: `main`.
2. **Title:** `v0.1.0 — Research snapshot: OpenWrt runs on the Suncomm O2 Pro (from RAM)`
3. **Description:** copy the text of `docs/releases/v0.1.0.md`.
4. **Attach files:** drag in `F:\p-suncomm\dist\suncomm-o2-openwrt-port-v0.1.0.zip` and `F:\p-suncomm\dist\SHA256SUMS`.
5. Tick **"Set as a pre-release"** (it is experimental).
6. **Publish release.**

## 6. Optional: social preview image
Settings → General → Social preview → upload a 1280×640 picture (e.g. a photo of the router with the project name).
It is shown when the link is shared.

## Never upload
Flash backups, `*.bin` / `*.itb` / `*.ubi` images, photos with serial/IMEI labels, `suncomm_settings.json`,
`CLAUDE.local.md`, anything from `recon/` — the `.gitignore` whitelist already keeps them out of git.

## Token for Claude (optional — lets Claude fill "About", topics, settings and the release itself)
1. github.com → your picture → **Settings** → **Developer settings** → **Personal access tokens** → **Fine-grained tokens** → **Generate new token**.
2. Name `suncomm-o2 helper`, **Expiration 30 days**.
3. **Repository access:** *Only select repositories* → `suncomm-o2-pro-openwrt`.
4. **Permissions → Repository:** *Administration* = **Read and write** (About, topics, features), *Contents* = **Read and write** (releases).
   Leave everything else at *No access*.
5. **Generate token**, copy it, then double-click `set_github_token.bat` in `F:\p-suncomm` and paste it (hidden).
6. The token stays in `F:\p-suncomm\github_token.txt` (never in git). Delete it on GitHub when it is no longer needed.


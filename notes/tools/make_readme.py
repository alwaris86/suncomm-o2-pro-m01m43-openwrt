#!/usr/bin/env python3
"""Generate STATUS.md (status dashboard + GitHub task-list view; README.md is the hand-written guide) from notes/PREFLASH_CHECKLIST.md.

A checklist row counts as done ([x]) only when its status cell has a ✅ and no ❌/⏳/🔧/👤.
Run from the project root: python notes/tools/make_readme.py
"""
import re, datetime

rows, sec_titles, cur = {}, {}, None
for line in open('notes/PREFLASH_CHECKLIST.md', encoding='utf-8'):
    m = re.match(r'## ([A-M])\. (.*)', line)
    if m:
        cur = m.group(1); sec_titles[cur] = m.group(2).strip(); rows[cur] = []; continue
    if cur and re.match(r'\| [A-M]\d+[a-c]? \|', line):
        c = [x.strip() for x in line.strip().strip('|').split('|')]
        item, text = c[0], c[1]
        status = c[2] if len(c) > 2 else ''
        done = '✅' in status and not re.search('❌|⏳|🔧|👤', status)
        partial = ('✅' in status or '⏳' in status) and not done
        text = re.sub(r'\s+', ' ', text)
        # never publish a real MAC address (keep the first 2 octets; the well-known fake 00:11:22:33:44:55 stays)
        text = re.sub(r'\b(?!00:11:22:33:44:55)([0-9a-fA-F]{2}:[0-9a-fA-F]{2})(?::[0-9a-fA-F]{2}){4}\b', r'\1:xx:xx:xx:xx', text)
        if len(text) > 170:
            text = text[:167].rsplit(' ', 1)[0] + '…'
        rows[cur].append((item, text, done, partial))

total = sum(len(v) for k, v in rows.items() if k in 'ABCDEFHIJK')
done = sum(r[2] for k, v in rows.items() if k in 'ABCDEFHIJK' for r in v)

# ---- status badges + progress map (self-made SVG, like AnyPS5; work in a private repo) ----
import glob, os
os.makedirs('docs/status', exist_ok=True)


def badge(path, label, value, color):
    from xml.sax.saxutils import escape as _e
    lw, vw = 7 * len(label) + 12, 7 * len(value) + 12
    label, value = _e(label), _e(value)
    w = lw + vw
    svg = (f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="20" role="img" aria-label="{label}: {value}">'
           f'<rect width="{w}" height="20" rx="3" fill="#555"/><rect x="{lw}" width="{vw}" height="20" rx="3" fill="{color}"/>'
           f'<rect x="{lw}" width="4" height="20" fill="{color}"/>'
           f'<g fill="#fff" font-family="Verdana,DejaVu Sans,sans-serif" font-size="11">'
           f'<text x="6" y="14">{label}</text><text x="{lw + 6}" y="14">{value}</text></g></svg>')
    open(path, 'w', encoding='utf-8').write(svg)


def pct_color(p):
    return '#2ea44f' if p >= 0.8 else '#dbab09' if p >= 0.4 else '#d73a49'


e_rows = rows.get('E', [])
e_done = sum(r[2] for r in e_rows)
patches = len([p for p in glob.glob('hardware/*/patches/**/*.patch', recursive=True) if '-TEST' not in p and 'planb' not in p and 'plan-b' not in p])
badge('docs/status/badge-checklist.svg', 'pre-flash checklist', f'{done}/{total}', pct_color(done / total if total else 0))
badge('docs/status/badge-ramtest.svg', 'RAM test (UART)', f'{e_done}/{len(e_rows)}', pct_color(e_done / len(e_rows) if e_rows else 0))
badge('docs/status/badge-patches.svg', 'kernel patches', f'{patches} written', '#0366d6')
badge('docs/status/badge-flashed.svg', 'flashed', 'no (stock intact)', '#6f42c1')

secs = [k for k in 'ABCDEFHIJK' if rows.get(k)]
W, rowh, lab = 640, 26, 190
H = 30 + rowh * len(secs)
parts = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" font-family="Verdana,DejaVu Sans,sans-serif" font-size="12">',
         f'<rect width="{W}" height="{H}" fill="#ffffff"/>',
         f'<text x="10" y="18" font-size="13" font-weight="bold" fill="#24292f">Pre-flash checklist by section (green = done, yellow = partly, grey = open)</text>']
for i, k in enumerate(secs):
    v = rows[k]; n = len(v); d = sum(r[2] for r in v); pa = sum(r[3] for r in v)
    y = 30 + i * rowh; bw = W - lab - 70
    parts.append(f'<text x="10" y="{y + 15}" fill="#24292f">{k}. {sec_titles[k][:24]}</text>')
    parts.append(f'<rect x="{lab}" y="{y + 3}" width="{bw}" height="16" rx="3" fill="#e1e4e8"/>')
    x = lab
    for cnt, col in ((d, '#2ea44f'), (pa, '#dbab09')):
        if cnt:
            ww = bw * cnt / n
            parts.append(f'<rect x="{x:.1f}" y="{y + 3}" width="{ww:.1f}" height="16" fill="{col}"/>')
            x += ww
    parts.append(f'<text x="{lab + bw + 8}" y="{y + 15}" fill="#24292f">{d}/{n}</text>')
parts.append('</svg>')
open('docs/status/progress.svg', 'w', encoding='utf-8').write('\n'.join(parts))

# ---- hardware/software status matrix (big boxes = blocks, small boxes = parts) ----
# Data: notes/status_matrix.json (edit statuses there). Rules: docs/STATUS_MATRIX.md.
import json
from xml.sax.saxutils import escape as _esc

MX = json.load(open('notes/status_matrix.json', encoding='utf-8'))
ST_SCORE = {'solved': 1.0, 'partial': 0.5, 'open': 0.0, 'blocked': 0.0}
ST_TEXT = {'solved': 'solved / proven', 'partial': 'partly done', 'open': 'open', 'blocked': 'blocked / failed'}
# dark card with its own background -> same look on GitHub light and dark themes
C = {'bg': '#0d1117', 'box': '#161b22', 'edge': '#30363d', 'title': '#e6edf3', 'sub': '#8b949e', 'track': '#21262d',
     'solved': ('#238636', '#2ea043', '#ffffff'), 'partial': ('#bb8009', '#d29922', '#0d1117'),
     'open': ('#161b22', '#6e7681', '#c9d1d9'), 'blocked': ('#b62324', '#f85149', '#ffffff')}
for b in MX['boxes']:
    for p in b['parts']:
        if p['status'] not in ST_SCORE:
            raise SystemExit(f"status_matrix.json: bad status {p['status']!r} in {b['id']}/{p['id']}")
        if not 0.0 <= float(p.get('progress', 0)) <= 1.0:
            raise SystemExit(f"status_matrix.json: progress must be 0.0-1.0 in {b['id']}/{p['id']}")
        if float(p.get('weight', 1)) < 0:   # weight 0 = optional extra: listed in the matrix, not in the treemap/progress
            raise SystemExit(f"status_matrix.json: weight must be >= 0 in {b['id']}/{p['id']}")


def part_progress(p):
    """Optional 'progress' (0.0-1.0) overrides the status default (solved 1, partial 0.5, open/blocked 0)."""
    return float(p['progress']) if 'progress' in p else ST_SCORE[p['status']]


def part_weight(p):
    """Optional 'weight' = relative size/importance of the part (default 1)."""
    return float(p.get('weight', 1))

# Verdana-like advance widths (1/1000 em) so labels fit even with the widest common fallback font
_NARROW = set("iljI.,:;'|!") ; _MID = set(" ft r-/()[]1")
def text_w(s, size):
    w = 0
    for ch in s:
        if ch in _NARROW: w += 300
        elif ch in _MID: w += 440
        elif ch in 'mwMW@%': w += 930
        elif ch.isupper(): w += 720
        elif ch.isdigit(): w += 640
        else: w += 620
    return w * size / 1000


def mx_color(p):
    # like pct_color, but low % is neutral (red is reserved for blocked/failed parts)
    return '#3fb950' if p >= 0.8 else '#d29922' if p >= 0.4 else '#c9d1d9'


def box_pct(parts):
    return sum(part_progress(p) for p in parts) / len(parts) if parts else 0.0


def count(parts, st):
    return sum(p['status'] == st for p in parts)


MW, PAD, GAP, COLS = 900, 16, 14, 2
COLW = (MW - 2 * PAD - GAP * (COLS - 1)) / COLS
BP, CH, CG, FS = 12, 22, 6, 11        # box padding, chip height, chip gap, chip font size
HEAD_H = 104


def layout_box(b):
    """Chip positions relative to the box origin; returns (chips, height)."""
    inner = COLW - 2 * BP
    x, y, chips = 0.0, 62.0, []
    for p in b['parts']:
        w = text_w(p['label'], FS) + 16
        if x > 0 and x + w > inner:
            x, y = 0.0, y + CH + CG
        chips.append((BP + x, y, w, p))
        x += w + CG
    return chips, y + CH + BP


boxes = []
for b in MX['boxes']:
    chips, h = layout_box(b)
    boxes.append({'b': b, 'chips': chips, 'h': h, 'pct': box_pct(b['parts'])})

# masonry: each box goes to the currently shorter column; columns are evened out at the end
col_y = [HEAD_H + 8.0] * COLS
for bx in boxes:
    c = min(range(COLS), key=lambda i: col_y[i])
    bx['x'], bx['y'], bx['col'] = PAD + c * (COLW + GAP), col_y[c], c
    col_y[c] += bx['h'] + GAP
bottom = max(col_y)
for c in range(COLS):
    last = [bx for bx in boxes if bx['col'] == c]
    if last:
        last[-1]['h'] += bottom - col_y[c]
LEG_Y = bottom + 4
MH = int(LEG_Y + 58)

all_parts = [p for b in MX['boxes'] for p in b['parts']]
overall = sum(bx['pct'] for bx in boxes) / len(boxes)
cnt = {s: count(all_parts, s) for s in ST_SCORE}


def chip(x, y, w, label, st, tip=None):
    fill, stroke, tc = C[st]
    dash = ' stroke-dasharray="3 2"' if st == 'open' else ''
    t = f'<title>{_esc(tip)}</title>' if tip else ''
    return (f'<g>{t}<rect x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{CH}" rx="5" fill="{fill}" stroke="{stroke}"{dash}/>'
            f'<text x="{x + w / 2:.1f}" y="{y + 15:.1f}" text-anchor="middle" fill="{tc}" font-size="{FS}">{_esc(label)}</text></g>')


_clip_n = [0]


def stack_bar(x, y, w, h, parts):
    """Rounded bar: green (solved), amber (partly), red (blocked), grey track = open."""
    n = len(parts) or 1
    _clip_n[0] += 1
    cid = f'bar{_clip_n[0]}'
    out = [f'<clipPath id="{cid}"><rect x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{h}" rx="{h / 2}"/></clipPath>',
           f'<rect x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{h}" rx="{h / 2}" fill="{C["track"]}"/>',
           f'<g clip-path="url(#{cid})">']
    xx = x
    for st in ('solved', 'partial', 'blocked'):
        k = count(parts, st)
        if k:
            ww = w * k / n
            out.append(f'<rect x="{xx:.1f}" y="{y:.1f}" width="{ww:.1f}" height="{h}" fill="{C[st][1]}"/>')
            xx += ww
    out.append('</g>')
    return out


g = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{MW}" height="{MH}" viewBox="0 0 {MW} {MH}" '
     f'font-family="Verdana,DejaVu Sans,Segoe UI,Helvetica,Arial,sans-serif" role="img" '
     f'aria-label="Suncomm O2 Pro OpenWrt port status matrix: {overall * 100:.0f}% overall">',
     f'<title>Suncomm O2 Pro to OpenWrt: status matrix ({overall * 100:.0f}% overall)</title>',
     f'<rect width="{MW}" height="{MH}" rx="12" fill="{C["bg"]}"/>',
     f'<text x="{PAD}" y="34" font-size="20" font-weight="bold" fill="{C["title"]}">Suncomm O2 Pro → OpenWrt</text>',
     f'<text x="{PAD}" y="54" font-size="12" fill="{C["sub"]}">Hardware &amp; software status matrix · '
     f'{len(all_parts)} parts in {len(boxes)} blocks · {_esc(MX.get("updated", ""))}</text>',
     f'<text x="{MW - PAD}" y="44" text-anchor="end" font-size="34" font-weight="bold" fill="{mx_color(overall)}">{overall * 100:.0f}%</text>',
     f'<text x="{MW - PAD}" y="60" text-anchor="end" font-size="11" fill="{C["sub"]}">overall</text>']
g += stack_bar(PAD, 70, MW - 2 * PAD, 10, all_parts)
lx = PAD
for st in ('solved', 'partial', 'open', 'blocked'):
    s = f'{cnt[st]} {ST_TEXT[st]}'
    g.append(f'<circle cx="{lx + 5}" cy="95" r="5" fill="{C[st][1] if st != "open" else C["track"]}" stroke="{C[st][1]}"/>')
    g.append(f'<text x="{lx + 15}" y="99" font-size="11" fill="{C["title"]}">{s}</text>')
    lx += 15 + text_w(s, 11) + 22

for bx in boxes:
    b, x, y, h = bx['b'], bx['x'], bx['y'], bx['h']
    pc = bx['pct']
    g.append(f'<rect x="{x:.1f}" y="{y:.1f}" width="{COLW:.1f}" height="{h:.1f}" rx="10" fill="{C["box"]}" stroke="{C["edge"]}"/>')
    g.append(f'<text x="{x + BP:.1f}" y="{y + 24:.1f}" font-size="15" font-weight="bold" fill="{C["title"]}">{_esc(b["title"])}</text>')
    g.append(f'<text x="{x + COLW - BP:.1f}" y="{y + 25:.1f}" text-anchor="end" font-size="16" font-weight="bold" '
             f'fill="{mx_color(pc)}">{pc * 100:.0f}%</text>')
    sub = b.get('subtitle', '')
    nd = count(b['parts'], 'solved')
    g.append(f'<text x="{x + BP:.1f}" y="{y + 41:.1f}" font-size="11" fill="{C["sub"]}">{_esc(sub)}</text>')
    g.append(f'<text x="{x + COLW - BP:.1f}" y="{y + 41:.1f}" text-anchor="end" font-size="11" fill="{C["sub"]}">'
             f'{nd}/{len(b["parts"])} solved</text>')
    g += stack_bar(x + BP, y + 48, COLW - 2 * BP, 6, b['parts'])
    for cx, cy, w, p in bx['chips']:
        tip = f"{p['label']}: {ST_TEXT[p['status']]} ({p.get('evidence', '')}). {p.get('note', '')} [{p.get('path', '')}]"
        g.append(chip(x + cx, y + cy, w, p['label'], p['status'], tip))

# legend
ly = LEG_Y + 8
lx = PAD
for st in ('solved', 'partial', 'open', 'blocked'):
    w = text_w(ST_TEXT[st], FS) + 16
    g.append(chip(lx, ly, w, ST_TEXT[st], st))
    lx += w + 8
g.append(f'<text x="{MW - PAD}" y="{ly + 15}" text-anchor="end" font-size="10" fill="{C["sub"]}">'
         f'box % = mean part progress · overall = mean of boxes</text>')
g.append(f'<text x="{PAD}" y="{ly + 42}" font-size="10" fill="{C["sub"]}">Green on hardware parts needs PROVEN-LIVE evidence; '
         f'software-only parts may be green with PROVEN-OFFLINE. Data: notes/status_matrix.json · generated {datetime.date.today()}</text>')
g.append('</svg>')
open('docs/status/hardware_matrix.svg', 'w', encoding='utf-8').write('\n'.join(g) + '\n')
badge('docs/status/badge-matrix.svg', 'matrix (block average)', f'{overall * 100:.0f}%', pct_color(overall))

# ---- AnyPS5-style treemap (tiers -> blocks -> parts; tile area = weight, green fill = progress) ----
# Data: notes/status_matrix.json ("tiers", per-part "weight"/"progress"). Rules: docs/STATUS_MATRIX.md.


def _worst(row, side):
    s = sum(row)
    return max(max(side * side * r / (s * s), (s * s) / (side * side * r)) for r in row)


def squarify(vals, x, y, w, h):
    """Squarified treemap (Bruls, Huizing, van Wijk 2000). vals sorted large -> small; returns one (x, y, w, h) per value."""
    total = sum(vals)
    if total <= 0 or w <= 0 or h <= 0:
        return [(x, y, 0.0, 0.0) for _ in vals]
    areas = [v * w * h / total for v in vals]
    rects, i = [], 0
    while i < len(areas):
        short = min(w, h)
        row, j = [areas[i]], i + 1
        while j < len(areas) and _worst(row + [areas[j]], short) <= _worst(row, short):
            row.append(areas[j]); j += 1
        s = sum(row)
        if j >= len(areas):                    # last row takes exactly what is left (no float drift)
            row = [a * (w * h) / s for a in row]
            s = w * h
        if w >= h:                             # column on the left, items stacked top -> bottom
            cw = s / h; yy = y
            for a in row:
                rects.append((x, yy, cw, a / cw)); yy += a / cw
            x += cw; w -= cw
        else:                                  # row on top, items left -> right
            rh = s / w; xx = x
            for a in row:
                rects.append((xx, y, a / rh, rh)); xx += a / rh
            y += rh; h -= rh
        i = j
    return rects


def wrap_label(label, maxw, size, maxlines):
    """Greedy word wrap; a word or last line that is too long is cut with an ellipsis."""
    if maxlines < 1 or maxw < size:
        return []
    lines, cur = [], ''
    for word in label.split(' '):
        t = (cur + ' ' + word).strip()
        if text_w(t, size) <= maxw or not cur:
            cur = t
        else:
            lines.append(cur); cur = word
    lines.append(cur)
    if len(lines) > maxlines:
        lines = lines[:maxlines - 1] + [' '.join(lines[maxlines - 1:])]
    out = []
    for ln in lines:
        cut = False
        while text_w(ln + ('…' if cut else ''), size) > maxw and len(ln) > 1:
            ln, cut = ln[:-1].rstrip(), True
        ln = ln + ('…' if cut else '')
        if text_w(ln, size) <= maxw:
            out.append(ln)
    return out


T = {'bg': '#111111', 'panel': '#1b1b1b', 'strip': '#2a2d31', 'tile': '#5a5f66', 'done': '#2ea043',
     'edge': '#111111', 'blocked': '#f85149', 'text': '#ffffff', 'sub': '#9da5ae'}
TW, TP = 960, 14                    # width, outer padding
TILES_H = 860                       # total height shared by all tier tile areas (area ~ weight)
TIER_HEAD, TIER_GAP, BLOCK_STRIP, TFS = 28, 12, 18, 10

box_by_id = {b['id']: b for b in MX['boxes']}
tiers = MX.get('tiers') or [{'id': 'all', 'title': 'All blocks', 'boxes': [b['id'] for b in MX['boxes']]}]
seen = [bid for t in tiers for bid in t['boxes']]
for bid in seen:
    if bid not in box_by_id:
        raise SystemExit(f'status_matrix.json: tier lists unknown box {bid!r}')
left = [b['id'] for b in MX['boxes'] if b['id'] not in seen]
if left:                             # boxes not in any tier still get drawn
    tiers = tiers + [{'id': 'other', 'title': 'Other', 'boxes': left}]


def wsum(parts):
    return sum(part_weight(p) for p in parts)


def wdone(parts):
    return sum(part_weight(p) * part_progress(p) for p in parts)


def fmt_w(v):
    return f'{v:.1f}'.rstrip('0').rstrip('.')


tm_total, tm_done = wsum(all_parts), wdone(all_parts)
tm_pct = tm_done / tm_total if tm_total else 0.0
tier_info = []
for t in tiers:
    ps = [p for bid in t['boxes'] for p in box_by_id[bid]['parts']]
    tier_info.append({'t': t, 'parts': ps, 'w': wsum(ps), 'd': wdone(ps)})

y = 70.0
for ti in tier_info:
    ti['y'] = y
    ti['h'] = TIER_HEAD + max(120.0, TILES_H * ti['w'] / tm_total) + 8
    y += ti['h'] + TIER_GAP
LEG = y + 2
TH = int(LEG + 30)

s = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{TW}" height="{TH}" viewBox="0 0 {TW} {TH}" '
     f'font-family="Verdana,DejaVu Sans,Segoe UI,Helvetica,Arial,sans-serif" role="img" '
     f'aria-label="Suncomm O2 Pro OpenWrt port: {tm_pct * 100:.2f}% weighted progress">',
     f'<title>Suncomm O2 Pro → OpenWrt: {tm_pct * 100:.2f}% ({fmt_w(tm_done)}/{fmt_w(tm_total)} weight)</title>',
     f'<rect width="{TW}" height="{TH}" rx="8" fill="{T["bg"]}"/>',
     f'<text x="{TP}" y="32" font-size="18" font-weight="bold" fill="{T["text"]}">Suncomm O2 Pro → OpenWrt: '
     f'{tm_pct * 100:.2f}% ({fmt_w(tm_done)}/{fmt_w(tm_total)})</text>',
     f'<text x="{TP}" y="52" font-size="11" fill="{T["sub"]}">{len(all_parts)} parts · tile size = weight · '
     f'green rises with progress · red outline = blocked · {_esc(MX.get("updated", ""))}</text>']

for ti in tier_info:
    t, ty, th = ti['t'], ti['y'], ti['h']
    pct = ti['d'] / ti['w'] if ti['w'] else 0.0
    s.append(f'<rect x="{TP}" y="{ty:.1f}" width="{TW - 2 * TP}" height="{th:.1f}" rx="6" fill="{T["panel"]}"/>')
    head = f'{t["title"]}: {pct * 100:.2f}% ({fmt_w(ti["d"])}/{fmt_w(ti["w"])})'
    s.append(f'<text x="{TP + 10}" y="{ty + 19:.1f}" font-size="13" font-weight="bold" fill="{T["text"]}">{_esc(head)}</text>')
    about = t.get('about', '')
    # bold text is ~15% wider than text_w's estimate; the grey tier note is right-aligned and only drawn if it fits
    if about and TP + 10 + 1.15 * text_w(head, 13) + 24 + text_w(about, 10) < TW - TP - 10:
        s.append(f'<text x="{TW - TP - 10}" y="{ty + 19:.1f}" text-anchor="end" font-size="10" fill="{T["sub"]}">{_esc(about)}</text>')
    bx0, by0 = TP + 6, ty + TIER_HEAD
    bw0, bh0 = TW - 2 * TP - 12, th - TIER_HEAD - 6
    blocks = sorted((box_by_id[bid] for bid in t['boxes'] if wsum(box_by_id[bid]['parts']) > 0), key=lambda b: -wsum(b['parts']))
    for b, (x, yb, w, h) in zip(blocks, squarify([wsum(b['parts']) for b in blocks], bx0, by0, bw0, bh0)):
        bp = wdone(b['parts']) / wsum(b['parts']) if b['parts'] else 0.0
        s.append(f'<rect x="{x:.1f}" y="{yb:.1f}" width="{w:.1f}" height="{h:.1f}" fill="{T["strip"]}" '
                 f'stroke="{T["panel"]}" stroke-width="2"/>')
        lab = wrap_label(f'{b["title"]} {bp * 100:.0f}%', w - 10, 11, 1)
        if lab:
            s.append(f'<text x="{x + 5:.1f}" y="{yb + 13:.1f}" font-size="11" font-weight="bold" fill="{T["text"]}">{_esc(lab[0])}</text>')
        parts = sorted((p for p in b['parts'] if part_weight(p) > 0), key=lambda p: -part_weight(p))
        for p, (px, py, pw, ph) in zip(parts, squarify([part_weight(p) for p in parts],
                                                        x + 1, yb + BLOCK_STRIP, w - 2, h - BLOCK_STRIP - 1)):
            pr = part_progress(p)
            tip = (f"{p['label']}: {ST_TEXT[p['status']]}, progress {pr * 100:.0f}%, weight {fmt_w(part_weight(p))} "
                   f"({p.get('evidence', '')}). {p.get('note', '')} [{p.get('path', '')}]")
            s.append(f'<g><title>{_esc(tip)}</title>')
            s.append(f'<rect x="{px:.1f}" y="{py:.1f}" width="{pw:.1f}" height="{ph:.1f}" fill="{T["tile"]}"/>')
            if pr > 0:
                s.append(f'<rect x="{px:.1f}" y="{py + ph * (1 - pr):.1f}" width="{pw:.1f}" height="{ph * pr:.1f}" fill="{T["done"]}"/>')
            s.append(f'<rect x="{px:.1f}" y="{py:.1f}" width="{pw:.1f}" height="{ph:.1f}" fill="none" stroke="{T["edge"]}" stroke-width="1"/>')
            if p['status'] == 'blocked':
                s.append(f'<rect x="{px + 2:.1f}" y="{py + 2:.1f}" width="{max(pw - 4, 0):.1f}" height="{max(ph - 4, 0):.1f}" '
                         f'fill="none" stroke="{T["blocked"]}" stroke-width="2.5"/>')
            lines = wrap_label(p['label'], pw - 9, TFS, int((ph - 4) // (TFS + 2)))
            for k, ln in enumerate(lines):
                s.append(f'<text x="{px + 5:.1f}" y="{py + 13 + k * (TFS + 2):.1f}" font-size="{TFS}" fill="{T["text"]}">{_esc(ln)}</text>')
            s.append('</g>')

lx, ly = TP, LEG
for fill, stroke, txt in ((T['done'], T['edge'], 'done (fill height = progress)'), (T['tile'], T['edge'], 'not done yet'),
                          (T['tile'], T['blocked'], 'blocked / failed')):
    s.append(f'<rect x="{lx}" y="{ly + 2:.1f}" width="14" height="14" fill="{fill}" stroke="{stroke}" '
             f'stroke-width="{2 if stroke == T["blocked"] else 1}"/>')
    s.append(f'<text x="{lx + 20}" y="{ly + 13:.1f}" font-size="11" fill="{T["text"]}">{txt}</text>')
    lx += 20 + text_w(txt, 11) + 22
s.append(f'<text x="{TW - TP}" y="{ly + 13:.1f}" text-anchor="end" font-size="10" fill="{T["sub"]}">'
         f'% = Σ(weight × progress) / Σ weight · data: notes/status_matrix.json · {datetime.date.today()}</text>')
s.append('</svg>')
open('docs/status/treemap.svg', 'w', encoding='utf-8').write('\n'.join(s) + '\n')

n_blocked = cnt['blocked']
booted = any(p['id'] == 'owrtboot' and p['status'] == 'solved' for p in all_parts)
badge('docs/status/badge-progress.svg', 'port progress', f'{tm_pct * 100:.2f}%', pct_color(tm_pct))
badge('docs/status/badge-boot.svg', 'OpenWrt boots on router', 'yes' if booted else 'not yet', '#2ea44f' if booted else '#6e7681')
badge('docs/status/badge-blocked.svg', 'blocked', str(n_blocked), '#d73a49' if n_blocked else '#2ea44f')
badge('docs/status/badge-lasttest.svg', 'last live test', MX.get('last_live_test', 'n/a'), '#0366d6')
for ti in tier_info:
    pc = ti['d'] / ti['w'] if ti['w'] else 0.0
    badge(f"docs/status/badge-tier-{ti['t']['id']}.svg", ti['t']['title'], f'{pc * 100:.0f}%', pct_color(pc))

out = [
    '# Project status dashboard — Suncomm O2 Pro → OpenWrt',
    '',
    '> Generated by `notes/tools/make_readme.py` from `notes/PREFLASH_CHECKLIST.md` and `notes/status_matrix.json`. '
    'Do not edit by hand. The user guide is [README.md](README.md).',
    '',
    '## Hardware at a glance',
    '',
    '| Part | Chip | OpenWrt status |',
    '|---|---|---|',
    '| SoC | Qualcomm IPQ5018, 2× Cortex-A53 1.0 GHz, 512 MB RAM | ✅ boots (aarch64, Linux 6.18); 1296 MHz proven, 1392 MHz froze (limit) |',
    '| Flash | 4 MB SPI NOR (boot chain) + 128 MB SPI NAND (two firmware slots) | ✅ NAND ECC 8, slot switch rehearsed |',
    '| LAN switch | Realtek RTL8367S-VB (family D), 2.5G link to the SoC | ✅ DSA + patches, data path proven |',
    '| WAN | Realtek RTL8221B-VB-CG 2.5G PHY | ✅ data path proven; cable test pending |',
    '| 5G modem | Quectel RM520N-GL (PCIe / MHI) | ✅ 5G data, IPv4 + IPv6 (public /64 for home devices); 440–500 Mbit/s on a phone with NSS (stock 425); MHI freeze fixed (patch 962) |',
    '| Wi-Fi | IPQ5018 2.4 GHz + QCN6122 5 GHz (ath11k) | ✅ both radios, DFS ch 128 |',
    '| Hardware offload | Qualcomm NSS | ✅ working (community NSS fork, kernel 6.18): CPU ≤ 57 % at ~500 Mbit/s — [Plan C](notes/openwrt-port/PLANC_NSS.md); not in official OpenWrt |',
    '',
    'Status',
    '------',
    '![port progress](docs/status/badge-progress.svg) ![OpenWrt boots on router](docs/status/badge-boot.svg) '
    '![blocked](docs/status/badge-blocked.svg) ![last live test](docs/status/badge-lasttest.svg)',
    ' '.join(f"![{ti['t']['title']}](docs/status/badge-tier-{ti['t']['id']}.svg)" for ti in tier_info),
    '',
    '![status treemap](docs/status/treemap.svg)',
    '',
    f'**Weighted progress — {tm_pct * 100:.2f}%** ({fmt_w(tm_done)} of {fmt_w(tm_total)} weight). Each tile is one part; '
    'its size is its weight (how big/important it is), the green fill rises from the bottom with its progress, '
    'a red outline means blocked or failed. Tiers: ' +
    ' · '.join(f"{ti['t']['title']} {ti['d'] / ti['w'] * 100:.0f}%" for ti in tier_info) + '. '
    'Rules: [docs/STATUS_MATRIX.md](docs/STATUS_MATRIX.md).',
    '',
    '### Status matrix (all parts by block)',
    '',
    '![pre-flash checklist](docs/status/badge-checklist.svg) ![RAM test](docs/status/badge-ramtest.svg) '
    '![kernel patches](docs/status/badge-patches.svg) ![flashed](docs/status/badge-flashed.svg) '
    '![matrix block average](docs/status/badge-matrix.svg)',
    '',
    '![hardware and software status matrix](docs/status/hardware_matrix.svg)',
    '',
    f'**Status matrix — {overall * 100:.0f}% (unweighted block average).** Each big box is one block of the router; each small box is one part. '
    'Green = solved/proven (hardware parts only with live proof on the router), yellow = partly done, '
    'grey outline = open, red = blocked or failed. Data: [`notes/status_matrix.json`](notes/status_matrix.json) · '
    'how to update: [docs/STATUS_MATRIX.md](docs/STATUS_MATRIX.md).',
    '',
    '<details><summary>Matrix as a table (per block)</summary>',
    '',
    '| Block | % | Solved | Partly | Open | Blocked |',
    '|---|---|---|---|---|---|',
    *[f"| {bx['b']['title']} | {bx['pct'] * 100:.0f}% | {count(bx['b']['parts'], 'solved')} | "
      f"{count(bx['b']['parts'], 'partial')} | {count(bx['b']['parts'], 'open')} | {count(bx['b']['parts'], 'blocked')} |"
      for bx in boxes],
    f"| **All** | **{overall * 100:.0f}%** | {cnt['solved']} | {cnt['partial']} | {cnt['open']} | {cnt['blocked']} |",
    '',
    '</details>',
    '',
    '![progress map](docs/status/progress.svg)',
    '',
    '**Engineering status:** see [docs/OVERVIEW.md](docs/OVERVIEW.md) and the research log [notes/findings.md](notes/findings.md). Full documentation: [docs/README.md](docs/README.md).',
    f'**Pre-flash checklist:** {done} of {total} items done (sections A–K). Generated {datetime.date.today()} from',
    '`notes/PREFLASH_CHECKLIST.md` (✅ = ticked; ⏳/🔧/👤/❌ = open).',
    '',
    '## Contents',
    '- `hardware/` — everything per hardware part: device-tree pieces, kernel patches, router files, package lists (see hardware/README.md)',
    '- `notes/openwrt-port/` — board files, patches (family-D switch 946/947→950/951, modem 952, WAN SerDes-1 953/954), final-image config',
    '- `notes/tools/` — build scripts (Docker), read-only router tools, disassembly helpers, UART-day guide',
    '- `notes/findings.md` — full research log; `notes/REPORT.md` — plain-English report',
    '',
    '> Safety: flash backups, firmware images, recon dumps, photos and any secrets are **excluded** (`.gitignore` is a whitelist).',
    '',
    '## License and credits',
    '',
    '- Code, device tree, patches and documentation: [GPL-2.0](LICENSE), like OpenWrt and the Linux kernel.',
    '- Switch family-D support builds on the work of the OpenWrt community IPQ5018 ports (kuncy7/openwrt-nss-edma, gusfm, '
    'Julius Bairaktaris) and the GL.iNet GL-B3000, TP-Link EX511 v2 / Archer AX55 and Xunison D50 ports.',
    '- Suncomm, Qualcomm, Realtek and Quectel names are trademarks of their owners; this project is not affiliated with them.',
    '',
]
for k in 'ABCDEFHIJKLM':
    if k not in rows or not rows[k]:
        continue
    v = rows[k]
    d = sum(r[2] for r in v)
    out.append(f'## {k}. {sec_titles[k]} — {d}/{len(v)}')
    for item, text, dn, partial in v:
        mark = 'x' if dn else ' '
        note = ' *(partly done)*' if partial else ''
        out.append(f'- [{mark}] **{item}** {text}{note}')
    out.append('')
open('STATUS.md', 'w', encoding='utf-8').write('\n'.join(out) + '\n')
print(f'STATUS.md written: {done}/{total} done')

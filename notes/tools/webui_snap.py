#!/usr/bin/env python3
"""Screenshot every page of the stock Suncomm web UI (read-only: navigation clicks only).

Usage: python notes/tools/webui_snap.py [--probe]
Output: recon/webui_stock_<date>/ (PRIVATE: pages show Wi-Fi keys, IMEI, MACs; recon/ is never in git).
Safety: never clicks buttons; only menu entries (ant-menu items) and tab headers; refuses any menu entry or URL whose
text/route looks like an action (reboot, reset, restore, upgrade, flash, factory, logout, delete, remove, update, apply).
The login password comes from suncomm_settings.json (never printed).
"""
import json, os, re, sys, time, datetime
from playwright.sync_api import sync_playwright

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, ROOT)
import suncomm_config  # noqa: E402

BAD = re.compile(r'reboot|restart|reset|restore|upgrade|update|flash|factory|logout|log out|sign out|delete|remove|apply|format|erase|unlock|imei', re.I)
URL = 'http://192.168.100.1/'
OUT = os.path.join(ROOT, 'recon', 'webui_stock_' + datetime.date.today().isoformat())


def safe_name(s):
    return re.sub(r'[^A-Za-z0-9._-]+', '_', s).strip('_')[:60] or 'page'


def main():
    probe = '--probe' in sys.argv
    cfg = suncomm_config.get()
    os.makedirs(OUT, exist_ok=True)
    log = open(os.path.join(OUT, 'index.txt'), 'a', encoding='utf-8')
    with sync_playwright() as p:
        b = p.chromium.launch()
        pg = b.new_page(viewport={'width': 1400, 'height': 900})
        pg.goto(URL, wait_until='domcontentloaded')
        time.sleep(2)
        pg.screenshot(path=os.path.join(OUT, '00_login.png'), full_page=True)
        inputs = pg.locator('input')
        print('login inputs:', inputs.count(), [inputs.nth(i).get_attribute('type') for i in range(inputs.count())])
        if probe:
            b.close(); return
        pw = pg.locator('input[type=password]').first
        texts = [inputs.nth(i) for i in range(inputs.count()) if inputs.nth(i).get_attribute('type') in ('text', None)]
        if texts:
            texts[0].fill(os.environ.get('SUNCOMM_WEBUSER', 'admin'))
        pw.fill(cfg['PASS'])
        pw.press('Enter')
        time.sleep(5)
        pg.screenshot(path=os.path.join(OUT, '01_after_login.png'), full_page=True)
        if pg.locator('input[type=password]').count() and not pg.locator('.ant-menu').count():
            print('LOGIN FAILED - stopping (no retry)'); b.close(); return
        n = 2
        cnt = [2]
        def lw(msg):
            log.write(msg + '\n'); log.flush()
        def snap(label):
            fn = f'{cnt[0]:02d}_{safe_name(label)}.png'
            pg.screenshot(path=os.path.join(OUT, fn), full_page=True)
            lw(f'{fn} | {label} | {pg.url}'); print('shot', fn, flush=True)
            cnt[0] += 1
        titles = [t.strip() for t in pg.locator('.ant-menu-submenu-title').all_inner_texts()]
        print('sections:', titles, flush=True)
        for t in titles:
            if not t or BAD.search(t):
                continue
            sec = pg.locator('li.ant-menu-submenu', has=pg.locator('.ant-menu-submenu-title', has_text=t)).first
            if 'ant-menu-submenu-open' not in (sec.get_attribute('class') or ''):
                try:
                    sec.locator('.ant-menu-submenu-title').first.click(timeout=3000); time.sleep(1)
                except Exception as e:
                    lw(f'ERROR open {t}: {e}'); continue
            items = sec.locator('li.ant-menu-item')
            labs = [x.strip() for x in items.all_inner_texts()]
            for k, lab in enumerate(labs):
                if BAD.search(lab):
                    lw(f'SKIPPED (action-like): {t} / {lab}'); print('skip', lab, flush=True); continue
                try:
                    sec = pg.locator('li.ant-menu-submenu', has=pg.locator('.ant-menu-submenu-title', has_text=t)).first
                    if 'ant-menu-submenu-open' not in (sec.get_attribute('class') or ''):
                        sec.locator('.ant-menu-submenu-title').first.click(timeout=3000); time.sleep(1)
                    sec.locator('li.ant-menu-item').nth(k).click(timeout=5000); time.sleep(3)
                except Exception as e:
                    lw(f'ERROR {t}/{lab}: {e}'); print('error', lab, flush=True); continue
                if BAD.search(pg.url):
                    lw(f'SKIPPED url {pg.url}'); continue
                snap(f'{t}_{lab}')
                tabs = pg.locator('.ant-tabs-tab')
                for m in range(1, tabs.count()):
                    tl = tabs.nth(m).inner_text().strip()
                    if BAD.search(tl):
                        lw(f'SKIPPED tab: {tl}'); continue
                    try:
                        tabs.nth(m).click(timeout=3000); time.sleep(2)
                    except Exception:
                        continue
                    snap(f'{t}_{lab}__{tl}')
        b.close()
    log.close()
    print('done:', OUT)


if __name__ == '__main__':
    main()

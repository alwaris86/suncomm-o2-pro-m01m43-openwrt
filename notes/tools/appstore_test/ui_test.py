import subprocess, sys
from playwright.sync_api import sync_playwright
OUT='build/appstore_test/'; U='http://127.0.0.1:18080/cgi-bin/luci/'; fails=0
def ck(n, ok, d=''):
    global fails; fails += not ok; print('PASS' if ok else 'FAIL', n, d)
def sh(c): return subprocess.run(['docker','exec','appstore-web','sh','-c',c],capture_output=True,text=True).stdout
with sync_playwright() as p:
    b=p.chromium.launch(channel='msedge'); pg=b.new_page(viewport={'width':1200,'height':800}); pg.set_default_timeout(60000)
    errs=[]; pg.on('pageerror', lambda e: errs.append(str(e)))
    pg.goto(U); pg.fill('input[name=luci_username]','root'); pg.fill('input[name=luci_password]',''); pg.keyboard.press('Enter'); pg.wait_for_timeout(8000)
    ck('menu entry', pg.locator('a[href$="admin/system/suncomm_appstore"]').count()>0)
    pg.goto(U+'admin/system/suncomm_appstore'); on=pg.get_by_role('button',name='Turn on the daily store…'); on.wait_for()
    t=pg.inner_text('#view'); ck('status off + lock', 'Off (recommended)' in t and '333 of 333' in t); pg.screenshot(path=OUT+'1_off.png')
    on.click(); pg.get_by_role('button',name='Cancel').wait_for(); pg.screenshot(path=OUT+'2_confirm.png')
    pg.get_by_role('button',name='Cancel').click(); pg.wait_for_timeout(1500); ck('cancel changes nothing', 'daily store: off' in sh('suncomm-appstore status')); ck('button usable after cancel', on.is_enabled())
    on.click(); pg.get_by_role('button',name='Turn on',exact=True).click(); off=pg.get_by_role('button',name='Turn off the daily store'); off.wait_for()
    ck('daily on in the router', 'daily store: on' in sh('suncomm-appstore status')); pg.wait_for_timeout(800); pg.screenshot(path=OUT+'3_on.png')
    pg.reload(); off.wait_for(); ck('still on after reload', True)
    off.click(); on.wait_for(); ck('daily off in the router', 'daily store: off' in sh('suncomm-appstore status'))
    sh('mv /usr/sbin/suncomm-appstore /tmp/x'); pg.reload(); pg.get_by_text('Could not be read').wait_for(); ck('tool missing: button disabled', pg.locator('#view button.important').is_disabled()); sh('mv /tmp/x /usr/sbin/suncomm-appstore')
    pg.reload(); on.wait_for(); pg.get_by_text('Open the Software page').click(); pg.wait_for_url('**/package-manager'); ck('software link', True)
    ck('no page errors', not errs, str(errs)[:300]); b.close()
print('RESULT fails=%d'%fails); sys.exit(fails)

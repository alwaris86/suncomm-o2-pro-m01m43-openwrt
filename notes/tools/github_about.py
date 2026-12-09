#!/usr/bin/env python3
"""Fill the GitHub "About" box (description, website, topics) and turn on Issues via the REST API.
Needs github_token.txt (created by set_github_token.bat; fine-grained token, Administration: read and write).
  python notes/tools/github_about.py          -> shows what would change (no write)
  python notes/tools/github_about.py --apply  -> writes it, then reads it back
The token is never printed."""
import json, os, sys, urllib.request

OWNER, REPO = 'alwaris86', 'suncomm-o2-pro-m01m43-openwrt'
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
WANT = {
    'description': 'OpenWrt port for the Suncomm O2 Pro 5G CPE (Qualcomm IPQ5018, RTL8367S, RTL8221B, Quectel RM520N-GL, '
                   'QCN6122) — research, tools and docs',
    'homepage': f'https://github.com/{OWNER}/{REPO}#readme',
    'has_issues': True, 'has_wiki': False, 'has_projects': False,
}
TOPICS = ['openwrt', 'ipq5018', 'qualcommax', 'ipq50xx', '5g-router', 'cpe', 'rm520n-gl', 'quectel', 'rtl8367s',
          'rtl8221b', 'ath11k', 'device-tree', 'firmware', 'embedded-linux', 'u-boot']

def api(method, path, body=None):
    tok = open(os.path.join(ROOT, 'github_token.txt'), encoding='utf-8').read().strip()
    req = urllib.request.Request(f'https://api.github.com{path}', method=method,
                                 data=None if body is None else json.dumps(body).encode(),
                                 headers={'Authorization': f'Bearer {tok}', 'Accept': 'application/vnd.github+json',
                                          'X-GitHub-Api-Version': '2022-11-28', 'User-Agent': 'suncomm-o2-port-tool'})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return r.status, json.loads(r.read() or b'{}')
    except urllib.error.HTTPError as e:
        return e.code, json.loads(e.read() or b'{}')

if not os.path.exists(os.path.join(ROOT, 'github_token.txt')):
    sys.exit('github_token.txt missing - run set_github_token.bat first')
st, cur = api('GET', f'/repos/{OWNER}/{REPO}')
if st != 200: sys.exit(f'cannot read the repository (HTTP {st}): {cur.get("message")}')
st2, t = api('GET', f'/repos/{OWNER}/{REPO}/topics')
print('now  :', {k: cur.get(k) for k in WANT}, '| topics', t.get('names'))
print('want :', WANT, '| topics', TOPICS)
if '--apply' not in sys.argv:
    print('(no change made; add --apply to write)'); sys.exit(0)
s1, r1 = api('PATCH', f'/repos/{OWNER}/{REPO}', WANT)
s2, r2 = api('PUT', f'/repos/{OWNER}/{REPO}/topics', {'names': TOPICS})
print(f'PATCH repo: HTTP {s1} {r1.get("message", "")} | PUT topics: HTTP {s2} {r2.get("message", "")}')
st, cur = api('GET', f'/repos/{OWNER}/{REPO}'); st2, t = api('GET', f'/repos/{OWNER}/{REPO}/topics')
ok = all(cur.get(k) == v for k, v in WANT.items()) and sorted(t.get('names', [])) == sorted(TOPICS)
print('read back:', 'OK - About box filled' if ok else 'DIFFERENT', '|', cur.get('description'))

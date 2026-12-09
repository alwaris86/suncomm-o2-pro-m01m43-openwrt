#!/usr/bin/env python3
"""Build the PRIVATE first-boot files for the final OpenWrt image.

Copies notes/openwrt-port/final-image/files/ to recon/firstboot/files/ (recon/ is never in git)
and fills __SSID24__/__SSID5__/__WIFIKEY__ from the stock wireless backup
(recon/suncomm_recon_20261128_221106/live_config/wireless). Never prints the key.
Also places signal-leds.sh as /usr/sbin/signal-leds.sh. Usage: python notes/tools/make_firstboot.py
"""
import os, re, shutil

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, 'notes', 'openwrt-port', 'final-image', 'files')
DST = os.path.join(ROOT, 'recon', 'firstboot', 'files')
WL = os.path.join(ROOT, 'recon', 'suncomm_recon_20261128_221106', 'live_config', 'wireless')

text = open(WL, encoding='utf-8', errors='replace').read()
sections = re.split(r'\nconfig ', '\n' + text)
iface = {}
for sec in sections:
    m = re.match(r"wifi-iface '([^']+)'", sec)
    if not m:
        continue
    opts = dict(re.findall(r"option (\w+) '([^']*)'", sec))
    iface[m.group(1)] = opts
w24, w5 = iface.get('wlan0', {}), iface.get('wlan1', {})
ssid24, ssid5, key = w24.get('ssid'), w5.get('ssid'), w24.get('key') or w5.get('key')
assert ssid24 and ssid5 and key, 'could not read SSIDs/key from the stock wireless backup'

if os.path.exists(DST):
    shutil.rmtree(DST)
shutil.copytree(SRC, DST)
os.makedirs(os.path.join(DST, 'usr', 'sbin'), exist_ok=True)
shutil.copy(os.path.join(ROOT, 'notes', 'openwrt-port', 'final-image', 'signal-leds.sh'),
            os.path.join(DST, 'usr', 'sbin', 'signal-leds.sh'))
fb = os.path.join(DST, 'etc', 'uci-defaults', '99-suncomm-firstboot')
s = open(fb, encoding='utf-8').read()
q = lambda v: v.replace("'", "'\\''")          # safe inside single quotes
priv = dict(l.strip().split('=', 1) for l in open(os.path.join(ROOT, 'recon', 'firstboot', 'private_settings.txt'), encoding='utf-8') if '=' in l)
s = s.replace('__ASUSMAC__', priv['ASUS_MAC'])
s = s.replace('__SSID24__', q(ssid24)).replace('__SSID5__', q(ssid5)).replace('__WIFIKEY__', q(key))
assert '__' not in re.sub(r'__[a-z]', '', s.replace('default_', '')), 'placeholder left'
open(fb, 'w', encoding='utf-8', newline='\n').write(s)
print(f'private first-boot files written to {DST}')
print(f'  2.4 GHz SSID: {len(ssid24)} chars, 5 GHz SSID: {len(ssid5)} chars, WiFi key: {len(key)} chars (not shown)')
print('  same key on both bands' if w24.get('key') == w5.get('key') else '  NOTE: stock bands use different keys; 2.4 GHz key used for both')

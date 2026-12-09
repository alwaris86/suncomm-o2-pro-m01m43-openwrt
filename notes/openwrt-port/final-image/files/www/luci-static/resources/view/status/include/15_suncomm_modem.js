'use strict';
'require baseclass';
'require fs';

// Suncomm O2 Pro: "5G modem" box on the main Status page (READ-ONLY, the owner 2026-12-05).
// Shows IMEI (hidden until "Show" is clicked, so it does not end up in shared screenshots), signal and network.
// Reads only, through ModemManager; the ACL (usr/share/rpcd/acl.d/luci-suncomm-modem.json) allows exactly
// "mmcli -m any -J" and "mmcli -m any --signal-get -J" - nothing that can change the modem.
// The IMEI is display-only in this image.

function num(v) {
	if (v == null || v === '--' || v === '') return null;
	var n = parseFloat(v);
	return (isNaN(n) || n < -200) ? null : n;
}

function txt(v) {
	return (v == null || v === '--' || v === '') ? '—' : String(v);
}

function rsrpWord(r) {
	if (r == null) return '';
	// same line as the front 5G light (signal-leds.sh RSRP_GOOD=-105: blue at -105 or better)
	if (r >= -90) return _('excellent');
	if (r >= -105) return _('good');
	if (r >= -115) return _('fair');
	return _('weak');
}

function parse(res) {
	try { return JSON.parse(res); } catch (e) { return null; }
}

return baseclass.extend({
	title: _('5G modem'),

	load: function() {
		return Promise.all([
			L.resolveDefault(fs.exec_direct('/usr/bin/mmcli', [ '-m', 'any', '-J' ]), null),
			L.resolveDefault(fs.exec_direct('/usr/bin/mmcli', [ '-m', 'any', '--signal-get', '-J' ]), null)
		]);
	},

	render: function(data) {
		var m = parse(data[0]), s = parse(data[1]);

		if (!m || !m.modem)
			return E('p', {}, _('Modem not found (ModemManager is still starting, or the modem is off).'));

		var g = m.modem.generic || {}, p = m.modem['3gpp'] || {};
		var sig = (s && s.modem && s.modem.signal) || {};
		var nr = sig['5g'] || {}, lte = sig.lte || {};

		var imei = p.imei || '';
		var hidden = imei ? '•'.repeat(Math.max(imei.length - 4, 0)) + imei.slice(-4) : '—';
		var imeiText = E('span', { 'style': 'font-family:monospace' }, hidden);
		var imeiBtn = imei ? E('button', {
			'class': 'btn cbi-button',
			'style': 'margin-left:1em',
			'click': function(ev) {
				var show = imeiText.textContent === hidden;
				imeiText.textContent = show ? imei : hidden;
				ev.target.textContent = show ? _('Hide') : _('Show');
			}
		}, _('Show')) : '';

		var rsrp = num(nr.rsrp), sinr = num(nr.snr), rsrq = num(nr.rsrq), lrsrp = num(lte.rsrp);
		var tech = (g['access-technologies'] || []).join(', ');
		// 5G bands only: the modem also lists dozens of 3G/4G bands (DR10), which made the line unreadable
		var bands = (g['current-bands'] || []).filter(function(b) { return /^ngran-/.test(b); })
			.map(function(b) { return b.replace('ngran-', 'n'); }).join(', ');

		var fields = [
			_('IMEI (read-only)'), E('span', {}, [ imeiText, imeiBtn ]),
			_('State'),            txt(g.state) + (g['state-failed-reason'] && g['state-failed-reason'] !== '--' ? ' (' + g['state-failed-reason'] + ')' : ''),
			_('Network'),          txt(p['operator-name']) + (tech ? ' — ' + tech : ''),
			_('5G signal (RSRP)'), rsrp != null ? '%d dBm (%s)'.format(rsrp, rsrpWord(rsrp)) : '—',
			_('5G quality (SINR)'), sinr != null ? '%.1f dB'.format(sinr) : '—',
			_('5G RSRQ'),          rsrq != null ? '%.1f dB'.format(rsrq) : '—',
			_('4G signal (RSRP)'), lrsrp != null ? '%d dBm'.format(lrsrp) : '—',
			_('5G bands allowed'), bands || '—',
			_('Modem'),            txt(g.model) + (g.revision ? ' (' + g.revision + ')' : '')
		];

		var table = E('table', { 'class': 'table' });
		for (var i = 0; i < fields.length; i += 2)
			table.appendChild(E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td left', 'width': '33%' }, [ fields[i] ]),
				E('td', { 'class': 'td left' }, [ fields[i + 1] ])
			]));
		return table;
	}
});

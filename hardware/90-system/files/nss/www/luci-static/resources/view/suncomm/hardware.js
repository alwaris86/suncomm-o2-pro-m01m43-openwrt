'use strict';
'require view';
'require form';
'require fs';
'require poll';

// Suncomm O2 Pro: System -> Hardware. One card per hardware part with live status (from /usr/sbin/suncomm-hw,
// read-only) and the safe switches below (saved in /etc/config/suncomm-hw, applied by /etc/init.d/suncomm-hw).

var CSS = '.shw-grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(260px,1fr));gap:12px;margin:8px 0 18px}' +
	'.shw-card{border:1px solid rgba(128,128,128,.35);border-radius:10px;padding:12px 14px;background:rgba(128,128,128,.06)}' +
	'.shw-card h4{margin:0 0 2px;font-size:1.05em}.shw-chip{font-size:.8em;opacity:.7;margin-bottom:8px}' +
	'.shw-row{display:flex;justify-content:space-between;gap:8px;padding:2px 0;border-bottom:1px dotted rgba(128,128,128,.25)}' +
	'.shw-row:last-child{border-bottom:0}.shw-v{font-weight:600;text-align:right}' +
	'.shw-ok{color:#2e9e44}.shw-warn{color:#c98a00}.shw-bad{color:#c0392b}.shw-dot{display:inline-block;width:9px;height:9px;border-radius:50%;margin-right:4px;vertical-align:middle}';

function row(label, value, cls) {
	return E('div', { 'class': 'shw-row' }, [ E('span', {}, label), E('span', { 'class': 'shw-v ' + (cls || '') }, value) ]);
}

function card(title, chip, rows) {
	return E('div', { 'class': 'shw-card' }, [ E('h4', {}, title), E('div', { 'class': 'shw-chip' }, chip) ].concat(rows));
}

function fmtUptime(s) {
	var d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60);
	return (d ? d + ' d ' : '') + h + ' h ' + m + ' min';
}

function renderCards(st) {
	var c = st.cpu || {}, m = st.memory || {}, mo = st.modem || {}, n = st.nss || {};
	var wifi = (st.wifi || []).map(function(w, i) {
		var name = i ? _('Wi-Fi 5 GHz') : _('Wi-Fi 2.4 GHz'), chip = i ? 'Qualcomm QCN6122' : 'Qualcomm IPQ5018 (internal, 2×2)';
		if (!w.up) return card(name, chip, [ row(_('State'), _('off / starting'), 'shw-warn') ]);
		return card(name, chip, [
			row(_('State'), _('on'), 'shw-ok'),
			row(_('Channel'), String(w.channel)),
			row(_('Width'), w.width + ' MHz'),
			row(_('Power'), w.txpower + ' dBm'),
			row(_('Devices connected'), String(w.clients))
		]);
	});
	var eth = (st.ethernet || []).map(function(p) {
		var label = { lan1: 'LAN1', lan2: 'LAN2', wan: 'WAN (2.5G)' }[p.name] || p.name;
		return row(label, !p.present ? _('not found') : p.link ? p.speed + ' Mbit/s' : _('no cable'), p.link ? 'shw-ok' : '');
	});
	var t = c.temp, tcls = t >= 85 ? 'shw-bad' : t >= 75 ? 'shw-warn' : 'shw-ok';
	var rsrp = parseFloat(mo.rsrp), scls = isNaN(rsrp) ? '' : rsrp >= -95 ? 'shw-ok' : rsrp >= -110 ? 'shw-warn' : 'shw-bad';
	var leds = (st.leds || []).map(function(l) {
		return E('span', { 'style': 'margin-right:10px;white-space:nowrap' }, [
			E('span', { 'class': 'shw-dot', 'style': 'background:' + (l.on ? '#3b82f6' : 'rgba(128,128,128,.4)') }), l.name.replace(/^[a-z]+:/, '') ]);
	});
	return E('div', { 'class': 'shw-grid' }, [
		card(_('Processor'), 'Qualcomm IPQ5018 · ' + c.cores + ' × Cortex-A53', [
			row(_('Speed now'), c.mhz + ' MHz'), row(_('Mode'), c.governor === 'performance' ? _('Fixed 1296 MHz') : _('Automatic')),
			row(_('Temperature'), t + ' °C', tcls), row(_('Running for'), fmtUptime(st.uptime || 0)),
			E('div', { 'style': 'margin-top:6px;font-size:.85em' }, E('a', { 'href': L.url('admin/network/suncomm-tune') }, _('Change in Speed tuning →')))
		]),
		card(_('Memory'), '512 MB RAM', [ row(_('Total for Linux'), m.total_mb + ' MB'), row(_('Available'), m.available_mb + ' MB', m.available_mb < 60 ? 'shw-warn' : 'shw-ok') ]),
		card(_('5G modem'), 'Quectel RM520N-GL', [
			row(_('State'), mo.state || '-', mo.state === 'connected' ? 'shw-ok' : 'shw-warn'),
			row(_('Network'), (mo.tech || '-').toUpperCase()), row(_('Operator'), mo.operator || '-'),
			row(_('Signal (RSRP)'), mo.rsrp ? mo.rsrp + ' dBm' : '-', scls), row(_('Signal quality (SNR)'), mo.snr ? mo.snr + ' dB' : '-'),
			row(_('Internet'), mo.data ? _('connected') : _('not connected'), mo.data ? 'shw-ok' : 'shw-bad')
		]),
		wifi[0], wifi[1],
		card(_('Ethernet'), 'Realtek RTL8367S-VB switch + RTL8221B 2.5G', eth),
		card(_('Network accelerator'), 'Qualcomm NSS', [ row(_('State'), n.loaded ? _('running') : _('not loaded'), n.loaded ? 'shw-ok' : 'shw-warn'),
			row(_('Accelerated connections'), (n.ecm_connections || '-').toString()) ]),
		card(_('Lights'), _('front panel + logo'), [ E('div', { 'style': 'line-height:1.9' }, leds) ])
	]);
}

function loadStatus() {
	return fs.exec_direct('/usr/sbin/suncomm-hw', [ 'status' ], 'json').catch(function() { return null; });
}

return view.extend({
	load: function() { return loadStatus(); },

	render: function(st) {
		var box = E('div', { 'id': 'shw-cards' }, st ? renderCards(st) : E('em', {}, _('Reading the hardware…')));
		var m, s, o;

		m = new form.Map('suncomm-hw', _('Hardware'),
			_('Live status of every part of the Suncomm O2 Pro, and the switches that are safe to change while the router runs. ' +
			  'Changes apply when you press Save & Apply and stay after a restart.'));

		s = m.section(form.NamedSection, 'main', 'hw', _('Lights and buttons'));
		o = s.option(form.ListValue, 'leds', _('Front lights'));
		o.value('signal', _('Normal (signal lights on)'));
		o.value('off', _('All off (night mode)'));
		o.default = 'signal';
		o = s.option(form.ListValue, 'rsrp_good', _('5G light is blue from'),
			_('Signal strength (RSRP) at which the 5G light turns blue instead of yellow. Closer to 0 = stricter.'));
		o.value('-89', _('-89 dBm (Suncomm original, strict)'));
		o.value('-100', _('-100 dBm'));
		o.value('-105', _('-105 dBm (default)'));
		o.value('-110', _('-110 dBm (relaxed)'));
		o.default = '-105';
		o = s.option(form.ListValue, 'light_button', _('LIGHT button'));
		o.value('logo', _('Turns the 5G logo light on/off'));
		o.value('none', _('Does nothing'));
		o.default = 'logo';

		s = m.section(form.NamedSection, 'main', 'hw', _('Wi-Fi radios'),
			_('Wider = faster close to the router, but shorter range and more interference. Wi-Fi on that band restarts for about 10 seconds.'));
		o = s.option(form.ListValue, 'wifi24_width', _('2.4 GHz width'));
		o.value('HE20', _('20 MHz (best range, fewer conflicts with neighbours)'));
		o.value('HE40', _('40 MHz (up to twice as fast close by)'));
		o.default = 'HE20';
		o = s.option(form.ListValue, 'wifi5_width', _('5 GHz width'));
		o.value('HE160', _('160 MHz (fastest close by)'));
		o.value('HE80', _('80 MHz (better range through walls)'));
		o.default = 'HE160';

		poll.add(function() {
			return loadStatus().then(function(st) {
				var b = document.getElementById('shw-cards');
				if (b && st) b.replaceChildren(renderCards(st));
			});
		}, 5);

		return m.render().then(function(formEl) {
			// live cards between the page description and the switches
			var first = formEl.querySelector('.cbi-section');
			if (first) first.parentNode.insertBefore(box, first); else formEl.appendChild(box);
			return E([], [ E('style', {}, CSS), formEl ]);
		});
	}
});

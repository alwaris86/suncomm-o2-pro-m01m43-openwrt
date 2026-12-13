'use strict';
'require view';
'require rpc';
'require ui';
'require poll';

// Modem -> Monitor (POWERUSER_PLAN §4, phase 2, 2026-12-12): values and 24 h history from suncomm-modemmon,
// carrier-aggregation log, watchdog events, and the settings (watchdog step 2, SMS forwarding).

var callGet = rpc.declare({ object: 'modem-diag', method: 'monitor_get', expect: { '': {} } });
var callSet = rpc.declare({ object: 'modem-diag', method: 'monitor_set',
	params: [ 'watchdog', 'cfun_after', 'method', 'tg_token', 'tg_chat', 'ntfy_url', 'ntfy_topic', 'tg_commands' ], expect: { '': {} } });
var callTest = rpc.declare({ object: 'modem-diag', method: 'monitor_test', expect: { '': {} } });
var callSpeedStart = rpc.declare({ object: 'modem-diag', method: 'speedtest_start', expect: { '': {} } });
var callSpeedGet = rpc.declare({ object: 'modem-diag', method: 'speedtest_get', expect: { '': {} } });

function kv(text) {
	var o = {};
	(text || '').split('\n').forEach(function(l) { var i = l.indexOf('='); if (i > 0) o[l.substr(0, i)] = l.substr(i + 1); });
	return o;
}

// one small line chart: rows = [[epoch, value], ...]
function chart(title, unit, rows, color) {
	var W = 600, H = 120, P = 30;
	var pts = rows.filter(function(r) { return !isNaN(r[1]); });
	if (pts.length < 2)
		return E('div', { 'class': 'cbi-value-description' }, [ title + ': ' + _('not enough data yet (one value per minute)') ]);
	var t0 = pts[0][0], t1 = pts[pts.length - 1][0];
	var vmin = Math.min.apply(null, pts.map(function(p) { return p[1]; }));
	var vmax = Math.max.apply(null, pts.map(function(p) { return p[1]; }));
	if (vmax === vmin) { vmax += 1; vmin -= 1; }
	var x = function(t) { return P + (W - P - 5) * (t - t0) / Math.max(1, t1 - t0); };
	var y = function(v) { return 5 + (H - 20) * (vmax - v) / (vmax - vmin); };
	var d = pts.map(function(p, i) { return (i ? 'L' : 'M') + x(p[0]).toFixed(1) + ' ' + y(p[1]).toFixed(1); }).join(' ');
	var last = pts[pts.length - 1][1];
	var svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ' + W + ' ' + H + '" style="width:100%;max-width:' + W + 'px;height:auto">' +
		'<text x="0" y="12" font-size="10" fill="currentColor">' + vmax + '</text>' +
		'<text x="0" y="' + (H - 15) + '" font-size="10" fill="currentColor">' + vmin + '</text>' +
		'<path d="' + d + '" fill="none" stroke="' + color + '" stroke-width="1.5"/>' +
		'<text x="' + P + '" y="' + (H - 2) + '" font-size="10" fill="currentColor">' + new Date(t0 * 1000).toLocaleTimeString() + '</text>' +
		'<text x="' + (W - 5) + '" y="' + (H - 2) + '" font-size="10" text-anchor="end" fill="currentColor">' + new Date(t1 * 1000).toLocaleTimeString() + '</text>' +
		'</svg>';
	var box = E('div', {});
	box.innerHTML = svg;
	return E('div', { 'style': 'margin-bottom:1em' }, [ E('strong', {}, [ title + ' (' + _('now') + ' ' + last + ' ' + unit + ')' ]), box ]);
}

return view.extend({
	load: function() {
		return callGet().catch(function(err) { return { error: err.message || String(err) }; });
	},

	renderLive: function(m) {
		var now = kv(m.now);
		var rows = (m.history || '').split('\n').filter(function(l) { return l; }).map(function(l) { return l.split(','); });
		var col = function(i) { return rows.map(function(r) { return [ +r[0], parseFloat(r[i]) ]; }); };
		var age = now.time ? Math.round(Date.now() / 1000 - now.time) : null;
		return E('div', {}, [
			E('table', { 'class': 'table' }, [
				E('tr', { 'class': 'tr' }, [ E('td', { 'class': 'td left', 'width': '33%' }, [ _('Service') ]),
					E('td', { 'class': 'td left' }, [ m.running ? _('running') : _('stopped') ]) ]),
				E('tr', { 'class': 'tr' }, [ E('td', { 'class': 'td left' }, [ _('Last reading') ]),
					E('td', { 'class': 'td left' }, [ now.busy ? _('AT port busy, next try in a minute') : (age != null ? age + ' s ' + _('ago') : '-') ]) ]),
				E('tr', { 'class': 'tr' }, [ E('td', { 'class': 'td left' }, [ _('Modem temperature') ]), E('td', { 'class': 'td left' }, [ now.temp ? now.temp + ' °C' : '-' ]) ]),
				E('tr', { 'class': 'tr' }, [ E('td', { 'class': 'td left' }, [ _('Network / band / cell') ]),
					E('td', { 'class': 'td left' }, [ [ now.rat, now.band, now.pci ? 'PCI ' + now.pci : '' ].filter(function(v) { return v; }).join(' / ') || '-' ]) ]),
				E('tr', { 'class': 'tr' }, [ E('td', { 'class': 'td left' }, [ 'RSRP / SINR' ]),
					E('td', { 'class': 'td left' }, [ (now.rsrp || '-') + ' dBm / ' + (now.sinr || '-') + ' dB' ]) ]),
				E('tr', { 'class': 'tr' }, [ E('td', { 'class': 'td left' }, [ _('Carrier aggregation') ]), E('td', { 'class': 'td left' }, [ now.ca || '-' ]) ])
			]),
			E('h3', {}, [ _('Last 24 hours') ]),
			chart(_('Signal strength RSRP'), 'dBm', col(2), '#1f77b4'),
			chart(_('Signal quality SINR'), 'dB', col(3), '#2ca02c'),
			chart(_('Modem temperature'), '°C', col(1), '#d62728'),
			E('h3', {}, [ _('Carrier aggregation changes') ]),
			E('pre', { 'style': 'max-height:15em;overflow:auto' }, [ m.calog || _('no change recorded yet') ]),
			E('h3', {}, [ _('Watchdog and forwarding events') ]),
			E('pre', { 'style': 'max-height:15em;overflow:auto' }, [ m.events || _('nothing yet') ])
		]);
	},

	render: function(m) {
		if (m.error)
			return E('div', { 'class': 'alert-message warning' }, [ _('Error') + ': ' + m.error ]);

		var live = E('div', {}, [ this.renderLive(m) ]);
		var self = this;
		poll.add(function() {
			return callGet().then(function(n) { if (!n.error) live.replaceChildren(self.renderLive(n)); });
		}, 60);

		function row(label, el, note) {
			return E('div', { 'class': 'cbi-value' }, [
				E('label', { 'class': 'cbi-value-title' }, [ label ]),
				E('div', { 'class': 'cbi-value-field' }, [ el, note ? E('div', { 'class': 'cbi-value-description' }, [ note ]) : '' ])
			]);
		}

		var wd = E('input', { 'type': 'checkbox' }); wd.checked = m.watchdog !== '0';
		var after = E('input', { 'class': 'cbi-input-text', 'type': 'number', 'min': 5, 'max': 360, 'value': m.cfun_after || 15 });
		var method = E('select', { 'class': 'cbi-input-select' }, [
			E('option', { 'value': 'off' }, [ _('Off') ]),
			E('option', { 'value': 'telegram' }, [ 'Telegram' ]),
			E('option', { 'value': 'ntfy' }, [ 'ntfy' ])
		]);
		method.value = m.method || 'off';
		var token = E('input', { 'class': 'cbi-input-text', 'type': 'password', 'autocomplete': 'off',
			'placeholder': m.tg_token_set ? _('saved (leave empty to keep it)') : '123456:ABC...' });
		var chat = E('input', { 'class': 'cbi-input-text', 'value': m.tg_chat || '', 'placeholder': '123456789' });
		var tgc = E('input', { 'type': 'checkbox' }); tgc.checked = m.tg_commands === '1';
		var nurl = E('input', { 'class': 'cbi-input-text', 'value': m.ntfy_url || 'https://ntfy.sh' });
		var ntopic = E('input', { 'class': 'cbi-input-text', 'value': m.ntfy_topic || '', 'placeholder': _('a long secret name') });

		var save = E('button', { 'class': 'cbi-button cbi-button-apply', 'click': ui.createHandlerFn(this, function() {
			return callSet(wd.checked, parseInt(after.value, 10), method.value, token.value, chat.value.trim(), nurl.value.trim(), ntopic.value.trim(), tgc.checked).then(function(r) {
				if (r.error) ui.addNotification(null, E('p', {}, [ _('Error') + ': ' + r.error ]), 'danger');
				else { token.value = ''; ui.addNotification(null, E('p', {}, [ _('Settings saved, monitor restarted.') ]), 'info'); }
			});
		}) }, [ _('Save') ]);
		var test = E('button', { 'class': 'cbi-button', 'click': ui.createHandlerFn(this, function() {
			return callTest().then(function(r) {
				if (r.error) ui.addNotification(null, E('p', {}, [ _('Test message') + ': ' + r.error ]), 'warning');
				else ui.addNotification(null, E('p', {}, [ _('Test message sent. Check your phone.') ]), 'info');
			});
		}) }, [ _('Send test message') ]);

		var speedOut = E('div', {}, [ _('No test run yet.') ]);
		var showSpeed = function(txt) {
			var r = kv(txt);
			if (r.state === 'running') speedOut.textContent = _('Testing... (about 25 seconds)');
			else if (r.state === 'done') speedOut.textContent = _('Download') + ' ' + r.down_mbit + ' Mbit/s, ' + _('upload') + ' ' + r.up_mbit + ' Mbit/s, ' +
				_('ping') + ' ' + r.ping_ms + ' ms (' + new Date(r.time * 1000).toLocaleString() + ')';
			return r.state;
		};
		callSpeedGet().then(function(r) { if (r.result) showSpeed(r.result); });
		var speedBtn = E('button', { 'class': 'cbi-button', 'click': ui.createHandlerFn(this, function() {
			if (!confirm(_('A speed test uses up to about 125 MB of mobile data. Start it?')))
				return;
			return callSpeedStart().then(function(r) {
				if (r.error) return ui.addNotification(null, E('p', {}, [ _('Error') + ': ' + r.error ]), 'warning');
				speedOut.textContent = _('Testing... (about 25 seconds)');
				var tries = 0;
				var check = function() {
					return callSpeedGet().then(function(g) {
						if (showSpeed(g.result) !== 'done' && ++tries < 20) window.setTimeout(check, 3000);
					});
				};
				window.setTimeout(check, 5000);
			});
		}) }, [ _('Run speed test') ]);

		return E('div', {}, [
			E('h2', {}, [ _('Modem monitor') ]),
			E('p', { 'class': 'cbi-section-descr' }, [
				_('Reads the modem once a minute: temperature, signal, cell and carrier aggregation. The history is kept in memory for 24 hours (it starts again after a restart).')
			]),
			E('div', { 'class': 'cbi-section' }, [ live ]),
			E('h3', {}, [ _('Speed test') ]),
			E('p', { 'class': 'cbi-section-descr' }, [ _('Measures the 5G link from the router itself (Cloudflare speed server), without Wi-Fi in between.') ]),
			E('div', { 'class': 'cbi-section' }, [ speedOut, E('div', { 'class': 'cbi-page-actions' }, [ speedBtn ]) ]),
			E('h3', {}, [ _('Watchdog') ]),
			E('p', { 'class': 'cbi-section-descr' }, [
				_('Without internet the router first reconnects the 5G link (after 10 minutes), then restarts the modem (time below, at most once per 30 minutes), and as a last step restarts itself after 6 hours. A cell lock, network-mode or APN test is never interrupted.')
			]),
			E('div', { 'class': 'cbi-section' }, [
				row(_('Restart the modem when offline'), wd),
				row(_('Minutes without internet'), after, _('Default 15'))
			]),
			E('h3', {}, [ _('SMS forwarding') ]),
			E('p', { 'class': 'cbi-section-descr' }, [
				_('Sends every new SMS (for example bank codes) to your own Telegram chat or ntfy topic. The SMS also stays on the router. Use only a destination that belongs to you: the text leaves the router. Old messages are not sent when you switch this on.')
			]),
			E('div', { 'class': 'cbi-section' }, [
				row(_('Forward to'), method),
				row(_('Telegram bot token'), token, _('From @BotFather. Kept on the router only; it is never shown again.')),
				row(_('Telegram chat id'), chat, _('Your own chat id (send /start to your bot, then ask @userinfobot).')),
				row(_('Telegram commands'), tgc, _('Answer /status, /ip, /signal and /speedtest from your own chat id only (read-only; checked once a minute). Messages from other chats are ignored.')),
				row(_('ntfy server'), nurl),
				row(_('ntfy topic'), ntopic, _('Anyone who knows the topic name can read it: use a long random name.')),
				E('div', { 'class': 'cbi-page-actions' }, [ test, ' ', save ])
			])
		]);
	},

	handleSave: null,
	handleSaveApply: null,
	handleReset: null
});

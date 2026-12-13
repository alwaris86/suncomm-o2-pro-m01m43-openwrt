'use strict';
'require view';
'require rpc';
'require ui';

/* Modem > Bands & mode: network mode (plan A3), APN profile (plan A2) and band lock on one page.
 * Mode and APN changes reconnect the 5G link; if there is no internet 3 minutes later, the router puts the
 * previous setting back by itself (modem-diag guard). "Restore original" goes back to the setting from before
 * the first change made on this page. */

var callGet = rpc.declare({ object: 'modem-diag', method: 'bands_get', expect: { '': {} } });
var callSet = rpc.declare({ object: 'modem-diag', method: 'bands_set', params: [ 'lte', 'nsa', 'nr' ], expect: { '': {} } });
var callRestore = rpc.declare({ object: 'modem-diag', method: 'bands_restore', expect: { '': {} } });

var callModeGet = rpc.declare({ object: 'modem-diag', method: 'mode_get', expect: { '': {} } });
var callModeSet = rpc.declare({ object: 'modem-diag', method: 'mode_set', params: [ 'mode', 'lte', 'sa', 'nsa' ], expect: { '': {} } });
var callModeRestore = rpc.declare({ object: 'modem-diag', method: 'mode_restore', expect: { '': {} } });

var callApnGet = rpc.declare({ object: 'modem-diag', method: 'apn_get', expect: { '': {} } });
var callApnSet = rpc.declare({ object: 'modem-diag', method: 'apn_set', params: [ 'apn', 'iptype', 'auth', 'username', 'password' ], expect: { '': {} } });
var callApnRestore = rpc.declare({ object: 'modem-diag', method: 'apn_restore', expect: { '': {} } });

/* bands in use now, from the modem monitor (no AT command): "ca=PCC n78 627360 | SCC n28 152670", else "band=n78" */
var callMon = rpc.declare({ object: 'modem-diag', method: 'monitor_get', expect: { '': {} } });

function usedBands(mon) {
	var out = {}, now = (mon && mon.now) || '';
	var ca = (now.match(/^ca=(.*)$/m) || [])[1] || '';
	ca.split('|').forEach(function(p) {
		var m = p.trim().match(/^(PCC|SCC)\s+(n\d+|B\d+)/);
		if (m && !out[m[2]]) out[m[2]] = m[1] === 'PCC' ? 'main' : 'extra';
	});
	var b = (now.match(/^band=(\S+)$/m) || [])[1];
	if (b && !Object.keys(out).length) out[b] = 'main';
	return out;
}

var MODES = [
	[ 'auto',   _('Automatic'),   _('The modem chooses 5G or 4G by itself. Most reliable, but it removes the 5G-only lock.') ],
	[ 'sa',     _('5G SA only'),  _('Standalone 5G only, no 4G fallback (how this router is set up). No internet where 5G SA is missing.') ],
	[ 'nsa',    _('5G NSA only'), _('5G together with a 4G anchor; standalone 5G switched off. 4G stays allowed because NSA needs it.') ],
	[ 'lte',    _('4G LTE only'), _('No 5G at all. Useful where 5G is weak or keeps dropping.') ],
	[ 'manual', _('Manual'),      _('Tick the network types the modem may use.') ]
];

/* Malaysian carriers: commonly published APNs. If one does not connect, check with the carrier and use Custom. */
var APNS = [
	[ 'auto',    _('Automatic (network default, empty APN)'), '' ],
	[ 'celcom',  'CelcomDigi (Celcom SIM)', 'celcom3g' ],
	[ 'digi',    'CelcomDigi (Digi SIM)',   'diginet' ],
	[ 'maxis',   'Maxis',                   'unet' ],
	[ 'umobile', 'U Mobile',                'my3g' ],
	[ 'unifi',   'Unifi Mobile',            'unifi' ],
	[ 'yes',     'Yes',                     'yes' ],
	[ 'custom',  _('Custom'),               null ]
];

/* "0" means the modem reports no bands for that group (seen for NSA on this modem). */
function split(s) { return (s || '').split(':').filter(function(x) { return x !== '' && x !== '0'; }); }

/* preset that matches the modem's stored mode */
function modeOf(m) {
	var mp = (m.mode_pref || '').toUpperCase(), d = String(m.disable || '0');
	if (mp == 'AUTO' && d == '0') return 'auto';
	if (mp == 'NR5G') return 'sa';
	if (mp == 'LTE:NR5G' && d == '1') return 'nsa';
	if (mp == 'LTE') return 'lte';
	return 'manual';
}

/* network types allowed by the stored mode (for the Manual tick boxes) */
function flagsOf(m) {
	var mp = (m.mode_pref || '').toUpperCase(), d = String(m.disable || '0');
	var l = (mp == 'AUTO' || mp.indexOf('LTE') >= 0), n = (mp == 'AUTO' || mp.indexOf('NR5G') >= 0);
	return { lte: l, sa: n && d != '1', nsa: n && l && d != '2' };
}

/* what the modem uses right now, from AT+QENG="servingcell" */
function ratNow(sc) {
	sc = sc || '';
	if (/NR5G-SA/.test(sc)) return _('5G SA (standalone)');
	if (/NR5G-NSA/.test(sc)) return _('5G NSA (with 4G)');
	if (/"LTE"/.test(sc)) return _('4G LTE');
	if (/SEARCH|LIMSRV/.test(sc)) return _('searching / limited service');
	return '—';
}

function authOf(a) {
	a = (a || '').trim();
	if (a == '') return 'auto';
	if (/pap/.test(a) && /chap/.test(a)) return 'both';
	return a;
}

function settle(p) { return p.catch(function(err) { return { error: err.message || String(err) }; }); }

function notify(msg, type) { ui.addNotification(null, E('p', {}, [ msg ]), type || 'info'); }

function select(opts, value) {
	return E('select', { 'class': 'cbi-input-select' }, opts.map(function(o) {
		return E('option', { 'value': o[0], 'selected': o[0] == value ? '' : null }, [ o[1] ]);
	}));
}

function row(label, field, help) {
	return E('div', { 'class': 'cbi-value' }, [
		E('label', { 'class': 'cbi-value-title' }, [ label ]),
		E('div', { 'class': 'cbi-value-field' }, [ field ].concat(help ? [ E('div', { 'class': 'cbi-value-description' }, [ help ]) ] : []))
	]);
}

var GUARD_NOTE = _('If there is no internet 3 minutes after the change, the router puts the previous setting back by itself.');

return view.extend({
	load: function() {
		return Promise.all([ settle(callGet()), settle(callModeGet()), settle(callApnGet()), settle(callMon()) ]);
	},

	run: function(p, msg) {
		return p.then(function(r) {
			if (r.error) notify(_('Error') + ': ' + r.error, 'danger');
			else { notify(msg); window.setTimeout(function() { location.reload(); }, 1500); }
		}).catch(function(err) { notify(_('Error') + ': ' + (err.message || err), 'danger'); });
	},

	/* ---- network mode ---------------------------------------------------- */
	renderMode: function(m) {
		if (m.error)
			return E('div', { 'class': 'cbi-section' }, [ E('h3', {}, [ _('Network mode') ]),
				E('div', { 'class': 'alert-message warning' }, [ _('Error') + ': ' + m.error ]) ]);

		var cur = modeOf(m), f = flagsOf(m), self = this;
		var sel = select(MODES, cur);
		var help = E('div', { 'class': 'cbi-value-description' });
		var cb = {};
		[ 'lte', 'sa', 'nsa' ].forEach(function(k) { cb[k] = E('input', { 'type': 'checkbox' }); cb[k].checked = f[k]; });
		var manual = E('div', { 'style': 'margin-top:6px' }, [
			E('label', { 'style': 'margin-right:14px' }, [ cb.lte, ' ' + _('4G LTE') ]),
			E('label', { 'style': 'margin-right:14px' }, [ cb.sa, ' ' + _('5G SA') ]),
			E('label', {}, [ cb.nsa, ' ' + _('5G NSA (keeps 4G as anchor)') ])
		]);

		function update() {
			var md = MODES.filter(function(x) { return x[0] == sel.value; })[0];
			help.textContent = md ? md[2] : '';
			manual.style.display = sel.value == 'manual' ? '' : 'none';
			/* NSA cannot work without 4G, so ticking NSA also ticks (and fixes) 4G */
			if (cb.nsa.checked) cb.lte.checked = true;
			cb.lte.disabled = cb.nsa.checked;
		}
		sel.addEventListener('change', update);
		cb.nsa.addEventListener('change', update);
		update();

		var apply = E('button', { 'class': 'cbi-button cbi-button-apply', 'click': ui.createHandlerFn(this, function() {
			var v = sel.value;
			var lte = cb.lte.checked, sa = cb.sa.checked, nsa = cb.nsa.checked;
			if (v == 'manual' && !lte && !sa && !nsa)
				return notify(_('Tick at least one network type.'), 'warning');
			var name = MODES.filter(function(x) { return x[0] == v; })[0][1];
			var msg = _('Change the network mode to "%s"? The 5G link drops for about a minute while the modem re-registers.').format(name);
			if (cur == 'sa' && v != 'sa')
				msg += '\n\n' + _('This removes the 5G-only lock: the modem may also use 4G from now on.');
			if (!confirm(msg + '\n\n' + GUARD_NOTE))
				return;
			return self.run(callModeSet(v, lte, sa, nsa), _('Network mode changed. The 5G link reconnects now.'));
		}) }, [ _('Apply mode') ]);

		var restore = E('button', { 'class': 'cbi-button cbi-button-reset', 'disabled': m.saved ? null : '', 'click': ui.createHandlerFn(this, function() {
			if (!confirm(_('Put back the network mode from before the first change on this page? The 5G link drops for about a minute.')))
				return;
			return self.run(callModeRestore(), _('Original network mode restored.'));
		}) }, [ _('Restore original') ]);

		return E('div', { 'class': 'cbi-section' }, [
			E('h3', {}, [ _('Network mode') ]),
			m.guard ? E('div', { 'class': 'alert-message notice' }, [ _('A recent change is being checked. ') + GUARD_NOTE ]) : '',
			row(_('Using now'), E('strong', {}, [ ratNow(m.servingcell) ])),
			row(_('Stored in modem'), E('code', {}, [ 'mode_pref ' + (m.mode_pref || '?') + ', nr5g_disable_mode ' + (m.disable || '?') +
				' · ModemManager ' + (m.allowedmode || 'any') + (m.preferredmode ? ' (prefer ' + m.preferredmode + ')' : '') ])),
			row(_('Mode'), E('div', {}, [ sel, manual, help ])),
			E('div', { 'class': 'cbi-page-actions' }, [ restore, ' ', apply ])
		]);
	},

	/* ---- APN profile ----------------------------------------------------- */
	renderApn: function(a) {
		if (a.error)
			return E('div', { 'class': 'cbi-section' }, [ E('h3', {}, [ _('APN profile') ]),
				E('div', { 'class': 'alert-message warning' }, [ _('Error') + ': ' + a.error ]) ]);

		var self = this;
		var match = APNS.filter(function(p) { return p[2] !== null && p[2] == (a.apn || ''); })[0];
		var preset = select(APNS.map(function(p) { return [ p[0], p[1] + (p[2] ? ' — ' + p[2] : '') ]; }), match ? match[0] : 'custom');
		var apn = E('input', { 'type': 'text', 'class': 'cbi-input-text', 'maxlength': '62', 'value': a.apn || '', 'placeholder': _('empty = network default') });
		var iptype = select([ [ 'ipv4v6', _('IPv4 + IPv6') ], [ 'ipv4', _('IPv4 only') ], [ 'ipv6', _('IPv6 only') ] ], a.iptype || 'ipv4v6');
		var auth = select([ [ 'auto', _('Automatic') ], [ 'none', _('None') ], [ 'pap', 'PAP' ], [ 'chap', 'CHAP' ], [ 'both', 'PAP + CHAP' ] ], authOf(a.auth));
		var user = E('input', { 'type': 'text', 'class': 'cbi-input-text', 'maxlength': '64', 'value': a.username || '', 'placeholder': _('usually empty') });
		var pass = E('input', { 'type': 'password', 'class': 'cbi-input-password', 'maxlength': '64', 'value': a.password || '', 'placeholder': _('usually empty') });

		preset.addEventListener('change', function() {
			var p = APNS.filter(function(x) { return x[0] == preset.value; })[0];
			if (p && p[2] !== null) apn.value = p[2];
			if (preset.value == 'custom') apn.focus();
		});
		apn.addEventListener('input', function() {
			var p = APNS.filter(function(x) { return x[2] !== null && x[2] == apn.value.trim(); })[0];
			preset.value = p ? p[0] : 'custom';
		});

		var apply = E('button', { 'class': 'cbi-button cbi-button-apply', 'click': ui.createHandlerFn(this, function() {
			var v = apn.value.trim();
			if (!/^[A-Za-z0-9._-]{0,62}$/.test(v))
				return notify(_('APN may only contain letters, digits, dot, dash and underscore.'), 'warning');
			var bad = /[^\x20-\x7e]|['"\\`$]/;
			if (bad.test(user.value) || bad.test(pass.value))
				return notify(_('User name and password: no quotes, \\, ` or $.'), 'warning');
			if (!confirm(_('Use APN "%s" (%s)? The 5G link reconnects (about 30 seconds).').format(v || _('network default'), iptype.value) + '\n\n' + GUARD_NOTE))
				return;
			return self.run(callApnSet(v, iptype.value, auth.value, user.value, pass.value), _('APN saved. The 5G link reconnects now.'));
		}) }, [ _('Apply APN') ]);

		var restore = E('button', { 'class': 'cbi-button cbi-button-reset', 'disabled': a.saved ? null : '', 'click': ui.createHandlerFn(this, function() {
			if (!confirm(_('Put back the APN setting from before the first change on this page?')))
				return;
			return self.run(callApnRestore(), _('Original APN setting restored.'));
		}) }, [ _('Restore original') ]);

		return E('div', { 'class': 'cbi-section' }, [
			E('h3', {}, [ _('APN profile') ]),
			E('p', { 'class': 'cbi-section-descr' }, [
				_('The APN is the carrier\'s internet gateway name. It is stored in the router settings; ModemManager gives it to the modem at every connect. Presets are commonly published values; if one does not work, ask the carrier and use Custom.')
			]),
			a.guard ? E('div', { 'class': 'alert-message notice' }, [ _('A recent change is being checked. ') + GUARD_NOTE ]) : '',
			row(_('Carrier preset'), preset),
			row(_('APN'), apn),
			row(_('IP type'), iptype),
			row(_('Authentication'), auth),
			row(_('User name'), user),
			row(_('Password'), pass),
			row(_('Modem PDP list'), E('pre', { 'style': 'margin:0;white-space:pre-wrap;font-size:0.85em' }, [ a.pdp || '—' ]),
				_('Read-only: the APNs the modem holds now (AT+CGDCONT?).')),
			E('div', { 'class': 'cbi-page-actions' }, [ restore, ' ', apply ])
		]);
	},

	/* ---- band lock --------------------------------------------------------
	 * 2026-12-13 (owner): compact like before, grouped 5G / 4G, ONE tick box per band.
	 * The modem keeps two 5G lists (SA and NSA). The 5G tick boxes set the SA list; the NSA list follows the same
	 * ticks (only bands NSA supports) when NSA bands are set now, and is left alone while NSA is off ("0").
	 * Bands in use now are shown in green with "main" / "extra". */
	renderBands: function(b, mon) {
		if (b.error)
			return E('div', { 'class': 'cbi-section' }, [ E('h3', {}, [ _('Band lock') ]),
				E('div', { 'class': 'alert-message warning' }, [ _('Error') + ': ' + b.error ]) ]);

		var self = this, boxes = { nr: [], lte: [] };
		var cur = { lte: split(b.lte), nsa: split(b.nsa), nr: split(b.nr) };
		var cap = { lte: split(b.cap_lte), nsa: split(b.cap_nsa), nr: split(b.cap_nr) };
		var used = usedBands(mon);   /* { 'n78': 'main', 'n28': 'extra' } */
		var nsaOn = cur.nsa.length > 0;
		function numSort(a, b) { return a - b; }

		function chip(key, prefix, n) {
			var name = prefix + n, u = used[name];
			var cb = E('input', { 'type': 'checkbox', 'value': n });
			cb.checked = cur[key].indexOf(n) >= 0;
			cb.band = n;
			boxes[key].push(cb);
			return E('label', { 'style': 'display:inline-block;min-width:74px;margin:3px 4px;padding:3px 6px;border-radius:6px;white-space:nowrap;' +
				(u ? 'border:2px solid #27ae60;background:rgba(39,174,96,0.12);font-weight:bold' : 'border:1px solid transparent') },
				[ cb, ' ' + name, u ? E('small', { 'style': 'color:#27ae60' }, [ ' ' + (u === 'main' ? _('main') : _('extra')) ]) : '' ]);
		}

		var nrList = cap.nr.slice().sort(numSort), lteList = cap.lte.slice().sort(numSort);
		var group = function(title, note, chips) {
			return E('div', { 'style': 'margin:0.8em 0' }, [ E('h4', { 'style': 'margin-bottom:0.2em' }, [ title ]),
				note ? E('div', { 'class': 'cbi-value-description' }, [ note ]) : '', E('div', {}, chips) ]);
		};

		function selected(key) {
			return boxes[key].filter(function(cb) { return cb.checked; }).map(function(cb) { return cb.band; }).join(':');
		}

		var apply = E('button', { 'class': 'cbi-button cbi-button-apply', 'click': ui.createHandlerFn(this, function() {
			var nr = selected('nr'), lte = selected('lte'), nsa = '';
			if (!lte || (!nr && boxes.nr.length))
				return notify(_('Keep at least one 5G band and one 4G band ticked.'), 'warning');
			if (nsaOn) {
				nsa = nr.split(':').filter(function(n) { return cap.nsa.indexOf(n) >= 0; }).join(':');
				if (!nsa) return notify(_('None of the ticked 5G bands works in NSA mode; tick at least one more.'), 'warning');
			}
			var lost = Object.keys(used).filter(function(u) {
				return (u.charAt(0) === 'n' ? nr : lte).split(':').indexOf(u.substr(1)) < 0;
			});
			var msg = _('Apply this band setting? The 5G link may drop for a moment while the modem re-registers.');
			if (lost.length) msg += '\n\n' + _('Warning: %s is in use now and would no longer be allowed.').format(lost.join(', '));
			if (!confirm(msg))
				return;
			return self.run(callSet(lte, nsa, nr), _('Band setting applied.'));
		}) }, [ _('Apply bands') ]);

		var all = E('button', { 'class': 'cbi-button cbi-button-neutral', 'click': function() {
			Object.keys(boxes).forEach(function(k) { boxes[k].forEach(function(cb) { cb.checked = true; }); });
		} }, [ _('Tick all bands') ]);

		var restore = E('button', { 'class': 'cbi-button cbi-button-reset', 'disabled': b.saved ? null : '', 'click': ui.createHandlerFn(this, function() {
			if (!confirm(_('Put back the band setting from before the first change on this page?')))
				return;
			return self.run(callRestore(), _('Original band setting restored.'));
		}) }, [ _('Restore original') ]);

		return E('div', { 'class': 'cbi-section' }, [
			E('h3', {}, [ _('Band lock') ]),
			E('p', { 'class': 'cbi-section-descr' }, [
				_('Tick the bands the modem may use. Green = in use right now (main band, and the extra band added on top). '),
				_('The setting is stored in the modem itself; "Restore original" puts back the setting from before the first change.')
			]),
			group(_('5G bands'), nsaOn ? _('Used for 5G SA and 5G NSA.') : _('Used for 5G SA (NSA is switched off in Network mode).'),
				nrList.map(function(n) { return chip('nr', 'n', n); })),
			group(_('4G bands'), '', lteList.map(function(n) { return chip('lte', 'B', n); })),
			E('div', { 'class': 'cbi-page-actions' }, [ all, ' ', restore, ' ', apply ])
		]);
	},

	render: function(d) {
		return E('div', {}, [
			E('h2', {}, [ _('Bands & mode') ]),
			this.renderMode(d[1]),
			this.renderApn(d[2]),
			this.renderBands(d[0], d[3])
		]);
	},

	handleSave: null,
	handleSaveApply: null,
	handleReset: null
});

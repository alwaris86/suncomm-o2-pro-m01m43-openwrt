'use strict';
'require view';
'require rpc';
'require ui';

var callGet = rpc.declare({ object: 'modem-diag', method: 'cell_get', expect: { '': {} } });
var callSet = rpc.declare({ object: 'modem-diag', method: 'cell_set', params: [ 'rat', 'arfcn', 'pci', 'scs', 'band' ], expect: { '': {} } });
var callClear = rpc.declare({ object: 'modem-diag', method: 'cell_clear', params: [ 'rat' ], expect: { '': {} } });
var callMon = rpc.declare({ object: 'modem-diag', method: 'monitor_get', expect: { '': {} } });
var callFreqGet = rpc.declare({ object: 'modem-diag', method: 'freq_get', expect: { '': {} } });
var callFreqSet = rpc.declare({ object: 'modem-diag', method: 'freq_set', params: [ 'kind', 'list' ], expect: { '': {} } });
var callFreqClear = rpc.declare({ object: 'modem-diag', method: 'freq_clear', params: [ 'kind' ], expect: { '': {} } });
var callFinderGet = rpc.declare({ object: 'modem-diag', method: 'finder_get', expect: { '': {} } });
var callFinderSet = rpc.declare({ object: 'modem-diag', method: 'finder_set', params: [ 'mode', 'hour', 'every', 'result' ], expect: { '': {} } });
var callFinderRun = rpc.declare({ object: 'modem-diag', method: 'finder_run', expect: { '': {} } });
var callFinderStop = rpc.declare({ object: 'modem-diag', method: 'finder_stop', expect: { '': {} } });

/* finder status file "key=value" lines -> table rows */
function finderTable(txt) {
	var kv = {}, rows = [];
	String(txt || '').split('\n').forEach(function(l) {
		var i = l.indexOf('='); if (i < 0) return;
		var k = l.substr(0, i), v = l.substr(i + 1); kv[k] = v;
		if (/^try\d+$/.test(k)) kv.lasttry = v;
		if (/^res\d+$/.test(k)) {
			var p = v.split('|');
			rows.push(E('tr', { 'class': 'tr' }, [ E('td', { 'class': 'td' }, [ E('strong', {}, [ p[0] ]) ]),
				E('td', { 'class': 'td' }, [ p[1] === 'ok' ? p[2] : E('em', {}, [ p[1] + (p[2] ? ': ' + p[2] : '') ]) ]),
				E('td', { 'class': 'td' }, [ p[3] != null ? p[3] : '' ]) ]));
		}
	});
	var when = kv.time || kv.started;
	return E('div', {}, [
		E('p', {}, [ E('strong', {}, [ kv.state === 'running' ? _('Running… now testing ') + (kv.lasttry || '') : (kv.result || _('Not run yet.')) ]),
			when ? ' (' + new Date(when * 1000).toLocaleString() + ')' : '' ]),
		kv.known ? E('p', { 'class': 'cbi-section-descr' }, [ _('Frequencies known here: ') + kv.known ]) : '',
		rows.length ? E('table', { 'class': 'table' }, [ E('tr', { 'class': 'tr table-titles' }, [
			E('th', { 'class': 'th' }, [ _('Main frequency') ]), E('th', { 'class': 'th' }, [ _('Result') ]), E('th', { 'class': 'th' }, [ _('Score (Mbit/s down+up)') ]) ]) ].concat(rows)) : ''
	]);
}

/* ---- 5G frequency lists (owner 2026-12-13) ----
 * NR-ARFCN -> MHz (3GPP 38.104): below 600000: 0.005 MHz steps; 600000-2016666: 3000 MHz + 0.015 MHz steps */
function nrMHz(a) { a = +a; return a < 600000 ? a * 0.005 : 3000 + (a - 600000) * 0.015; }
function nrBand(a) {
	var f = nrMHz(a);
	if (f >= 758 && f <= 803) return 'n28';
	if (f >= 3300 && f <= 3800) return 'n78';
	if (f > 3800 && f <= 4200) return 'n77';
	if (f >= 4400 && f <= 5000) return 'n79';
	if (f >= 2496 && f <= 2690) return 'n41';
	if (f >= 2110 && f <= 2170) return 'n1';
	if (f >= 1805 && f <= 1880) return 'n3';
	if (f >= 925 && f <= 960) return 'n8';
	return '?';
}
function defaultScs(a) { return nrMHz(a) >= 2496 ? '30' : '15'; }   /* TDD mid-band 30 kHz, FDD low bands 15 kHz */
/* "2,627360:30:152670:15" -> [ { arfcn, scs } ] ; "0" -> [] */
function parseFreqList(v) {
	var parts = String(v || '0').split(','), out = [];
	if (+parts[0] > 0 && parts[1]) {
		var x = parts[1].split(':');
		for (var i = 0; i + 1 < x.length; i += 2) out.push({ arfcn: x[i], scs: x[i + 1] });
	}
	return out;
}

var SCS = [ '15', '30', '60', '120', '240' ];

function fields(line) {
	return line.replace(/^\+[A-Z]+:\s*/, '').split(',').map(function(s) { return s.trim().replace(/^"|"$/g, ''); });
}

/* "+QNWLOCK: "common/4g",0" = not locked; more fields = locked to them */
function lockText(text) {
	var l = (text || '').split('\n').filter(function(x) { return x.indexOf('+QNWLOCK:') === 0; })[0];
	if (!l) return _('unknown');
	var f = fields(l).slice(1);
	return (f.length <= 1 && f[0] === '0') ? _('not locked') : _('locked') + ': ' + f.join(', ');
}

/* Current cell from AT+QENG="servingcell", to fill the form. */
function currentCell(text) {
	var c = null;
	(text || '').split('\n').forEach(function(l) {
		if (l.indexOf('+QENG:') !== 0) return;
		var f = fields(l);
		if (f[0] === 'servingcell' && f[2] === 'NR5G-SA')
			c = { rat: '5g', pci: f[7], arfcn: f[9], band: f[10], scs: SCS[+f[15]] || '' };
		else if (f[0] === 'servingcell' && f[2] === 'LTE')
			c = { rat: '4g', pci: f[7], arfcn: f[8], band: f[9], scs: '' };
		else if (f[0] === 'LTE' && !c)
			c = { rat: '4g', pci: f[5], arfcn: f[6], band: f[7], scs: '' };
	});
	return c;
}

return view.extend({
	load: function() {
		return Promise.all([ callGet().catch(function(err) { return { error: err.message || String(err) }; }),
			callMon().catch(function() { return {}; }),
			callFreqGet().catch(function(err) { return { error: err.message || String(err) }; }),
			callFinderGet().catch(function(err) { return { error: err.message || String(err) }; }) ]);
	},

	renderFinder: function(f) {
		if (!f || f.error) return '';
		var sel = function(cur, opts) {
			return E('select', { 'class': 'cbi-input-select' }, opts.map(function(o) {
				return E('option', { 'value': o[0], 'selected': String(o[0]) === String(cur) ? '' : null }, [ o[1] ]); }));
		};
		var mode = sel(f.mode, [ [ 'normal', _('Normal: no automatic changes') ], [ 'auto', _('Auto: find the fastest frequency and keep it') ] ]);
		var hours = []; for (var h = 0; h < 24; h++) hours.push([ h, (h < 10 ? '0' : '') + h + ':00' ]);
		var hour = sel(f.hour, hours);
		var every = sel(f.every, [ [ 'daily', _('every day') ], [ 'weekly', _('every Sunday') ] ]);
		var result = sel(f.result, [ [ 'prefer', _('Prefer (soft: others still allowed)') ], [ 'lock', _('Lock (only that main frequency)') ] ]);
		var row = function(t, w) { return E('div', { 'class': 'cbi-value' }, [ E('label', { 'class': 'cbi-value-title' }, [ t ]), E('div', { 'class': 'cbi-value-field' }, [ w ]) ]); };
		var box = E('div', {}, [ finderTable(f.status || f.last) ]);
		var timer = null;
		var watch = function() {
			if (timer) return;
			timer = window.setInterval(function() {
				callFinderGet().then(function(g) {
					box.innerHTML = ''; box.appendChild(finderTable(g.status));
					if (!g.running) { window.clearInterval(timer); timer = null; }
				});
			}, 5000);
		};
		if (f.running) watch();
		var mb = (+f.down_mb || 25) + (+f.up_mb || 5);
		return E('div', { 'class': 'cbi-section' }, [
			E('h3', {}, [ _('Auto best frequency (optional)') ]),
			E('p', { 'class': 'cbi-section-descr' }, [
				_('Tries each 5G frequency seen here as the main carrier (a short speed test on each), then keeps the fastest. '),
				_('Skipped when the internet is busy. If anything goes wrong the previous setting comes back. Mobile data: about %d MB per frequency.').format(mb) ]),
			row(_('Mode'), mode), row(_('When'), E('span', {}, [ hour, ' ', every ])), row(_('Keep the best as'), result),
			E('div', { 'class': 'cbi-page-actions' }, [
				E('button', { 'class': 'cbi-button cbi-button-neutral', 'click': ui.createHandlerFn(this, function() {
					return callFinderRun().then(function(r) {
						if (r.error) return ui.addNotification(null, E('p', {}, [ _('Error') + ': ' + r.error ]), 'warning');
						ui.addNotification(null, E('p', {}, [ _('Finder started: about 1–2 minutes per frequency. The internet may pause for a few seconds at each switch.') ]), 'info');
						watch();
					});
				}) }, [ _('Run now') ]), ' ',
				E('button', { 'class': 'cbi-button cbi-button-reset', 'click': ui.createHandlerFn(this, function() {
					return callFinderStop().then(function(r) {
						ui.addNotification(null, E('p', {}, [ r.error ? r.error : _('Stopping: the previous setting is put back.') ]), r.error ? 'warning' : 'info');
					});
				}) }, [ _('Stop') ]), ' ',
				E('button', { 'class': 'cbi-button cbi-button-apply', 'click': ui.createHandlerFn(this, function() {
					return callFinderSet(mode.value, +hour.value, every.value, result.value).then(function(r) {
						ui.addNotification(null, E('p', {}, [ r.error ? _('Error') + ': ' + r.error : _('Saved.') ]), r.error ? 'danger' : 'info');
					});
				}) }, [ _('Save') ])
			]),
			box
		]);
	},

	renderFreq: function(fq) {
		if (!fq || fq.error)
			return E('div', { 'class': 'cbi-section' }, [ E('h3', {}, [ _('5G frequency lock') ]),
				E('div', { 'class': 'alert-message warning' }, [ _('Error') + ': ' + ((fq && fq.error) || '?') ]) ]);

		var lock = parseFreqList(fq.lock), pref = parseFreqList(fq.pref);
		/* every frequency we know: locked/preferred now, in use now, seen in the carrier log (count) */
		var known = {}, order = [];
		function add(a, scs, why) {
			if (!/^\d+$/.test(a)) return;
			if (!known[a]) { known[a] = { arfcn: a, scs: scs || defaultScs(a), seen: 0, now: '' }; order.push(a); }
			if (scs) known[a].scs = scs;
			if (why === 'seen') known[a].seen++;
			if (why === 'main' || why === 'extra') known[a].now = why;
		}
		lock.forEach(function(e) { add(e.arfcn, e.scs); });
		pref.forEach(function(e) { add(e.arfcn, e.scs); });
		(fq.calog || '').split('\n').forEach(function(l) {
			l.split('|').forEach(function(p) { var m = p.match(/(PCC|SCC)\s+n\d+\s+(\d+)/); if (m) add(m[2], null, 'seen'); });
		});
		(fq.ca || '').split('|').forEach(function(p) { var m = p.match(/(PCC|SCC)\s+n\d+\s+(\d+)/); if (m) add(m[2], null, m[1] === 'PCC' ? 'main' : 'extra'); });
		order.sort(function(a, b) { return nrMHz(a) - nrMHz(b); });

		var mode = lock.length ? 'lock' : pref.length ? 'pref' : 'off';
		var inList = function(a) { return (mode === 'lock' ? lock : pref).some(function(e) { return e.arfcn === a; }); };
		var boxes = [];
		var rows = order.map(function(a) {
			var k = known[a];
			var cb = E('input', { 'type': 'checkbox' }); cb.checked = mode !== 'off' ? inList(a) : !!k.now; cb.arfcn = a;
			var scs = E('select', { 'class': 'cbi-input-select', 'style': 'width:auto' }, [ '15', '30' ].map(function(v) {
				return E('option', { 'value': v, 'selected': v === k.scs ? '' : null }, [ v + ' kHz' ]); }));
			boxes.push({ cb: cb, scs: scs });
			return E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td' }, [ cb ]),
				E('td', { 'class': 'td' }, [ E('strong', {}, [ nrBand(a) ]) ]),
				E('td', { 'class': 'td' }, [ nrMHz(a).toFixed(2) + ' MHz' ]),
				E('td', { 'class': 'td' }, [ a ]),
				E('td', { 'class': 'td' }, [ scs ]),
				E('td', { 'class': 'td' }, [ k.now ? E('strong', { 'style': 'color:#27ae60' }, [ k.now === 'main' ? _('in use (main)') : _('in use (extra)') ]) : (k.seen ? _('seen %d×').format(k.seen) : '') ])
			]);
		});

		var addIn = E('input', { 'class': 'cbi-input-text', 'style': 'width:9em', 'placeholder': _('ARFCN, e.g. 627360') });
		var addBtn = E('button', { 'class': 'cbi-button cbi-button-neutral', 'click': function() {
			var a = addIn.value.trim();
			if (!/^\d{5,7}$/.test(a)) return ui.addNotification(null, E('p', {}, [ _('ARFCN must be a number (5 to 7 digits).') ]), 'warning');
			if (known[a]) return;
			add(a); var k = known[a];
			var cb = E('input', { 'type': 'checkbox' }); cb.checked = true; cb.arfcn = a;
			var scs = E('select', { 'class': 'cbi-input-select', 'style': 'width:auto' }, [ '15', '30' ].map(function(v) {
				return E('option', { 'value': v, 'selected': v === k.scs ? '' : null }, [ v + ' kHz' ]); }));
			boxes.push({ cb: cb, scs: scs });
			table.appendChild(E('tr', { 'class': 'tr' }, [ E('td', { 'class': 'td' }, [ cb ]), E('td', { 'class': 'td' }, [ E('strong', {}, [ nrBand(a) ]) ]),
				E('td', { 'class': 'td' }, [ nrMHz(a).toFixed(2) + ' MHz' ]), E('td', { 'class': 'td' }, [ a ]), E('td', { 'class': 'td' }, [ scs ]), E('td', { 'class': 'td' }, [ _('added') ]) ]));
			addIn.value = '';
		} }, [ _('Add') ]);

		var table = E('table', { 'class': 'table' }, [ E('tr', { 'class': 'tr table-titles' }, [
			E('th', { 'class': 'th' }, [ '' ]), E('th', { 'class': 'th' }, [ _('Band') ]), E('th', { 'class': 'th' }, [ _('Frequency') ]),
			E('th', { 'class': 'th' }, [ 'ARFCN' ]), E('th', { 'class': 'th' }, [ 'SCS' ]), E('th', { 'class': 'th' }, [ _('Seen here') ]) ]) ].concat(rows));

		var modeSel = E('select', { 'class': 'cbi-input-select' }, [
			[ 'off', _('Off: the modem chooses freely') ],
			[ 'pref', _('Prefer: try the ticked frequencies first, others still allowed') ],
			[ 'lock', _('Lock: only the ticked frequencies') ]
		].map(function(o) { return E('option', { 'value': o[0], 'selected': o[0] === mode ? '' : null }, [ o[1] ]); }));

		var run = function(p, msg) {
			return p.then(function(r) {
				if (r.error) ui.addNotification(null, E('p', {}, [ _('Error') + ': ' + r.error ]), 'danger');
				else { ui.addNotification(null, E('p', {}, [ msg ]), 'info'); window.setTimeout(function() { location.reload(); }, 2000); }
			});
		};

		var apply = E('button', { 'class': 'cbi-button cbi-button-apply', 'click': ui.createHandlerFn(this, function() {
			var m = modeSel.value;
			var list = boxes.filter(function(b) { return b.cb.checked; }).map(function(b) { return b.cb.arfcn + ':' + b.scs.value; });
			var other = m === 'lock' ? 'pref' : 'lock';
			if (m === 'off') {
				if (!confirm(_('Remove the 5G frequency lock and preference list? The modem chooses freely again.'))) return;
				return run(callFreqClear('lock').then(function(r) { return r.error ? r : callFreqClear('pref'); }), _('Frequency lists removed.'));
			}
			if (!list.length) return ui.addNotification(null, E('p', {}, [ _('Tick at least one frequency.') ]), 'warning');
			var miss = m !== 'lock' ? [] : Object.keys(known).filter(function(a) { return known[a].now && list.join(',').indexOf(a + ':') < 0; });
			var names = list.map(function(e) { var a = e.split(':')[0]; return nrBand(a) + ' ' + a; }).join(', ');
			var msg = (m === 'lock' ? _('Lock 5G to only: %s?') : _('Prefer (try first): %s?')).format(names);
			if (miss.length) msg += '\n\n' + _('Warning: %s is in use now and is not ticked.').format(miss.join(', '));
			msg += '\n\n' + _('Safety net: if there is no internet 3 minutes later, the previous setting is put back by itself.');
			if (!confirm(msg)) return;
			/* only one kind active at a time: clear the other list first */
			return run(callFreqClear(other).then(function(r) { return r.error ? r : callFreqSet(m, list.join(',')); }),
				m === 'lock' ? _('Frequency lock set.') : _('Preference list set.'));
		}) }, [ _('Apply') ]);

		return E('div', { 'class': 'cbi-section' }, [
			E('h3', {}, [ _('5G frequency lock (several frequencies)') ]),
			E('p', { 'class': 'cbi-section-descr' }, [
				_('Keep 5G on chosen frequencies (up to 32) while the modem still picks the best tower among them. Softer than a cell lock. '),
				_('The list shows every frequency the router has seen here. Stored in the modem; "Off" removes it.') ]),
			fq.guard ? E('div', { 'class': 'alert-message notice' }, [ _('A recent change is being checked (3 minutes).') ]) : '',
			E('div', { 'class': 'cbi-value' }, [ E('label', { 'class': 'cbi-value-title' }, [ _('Now') ]),
				E('div', { 'class': 'cbi-value-field' }, [ E('code', {}, [ 'lock ' + (fq.lock || '?') + ' · prefer ' + (fq.pref || '?') ]) ]) ]),
			E('div', { 'class': 'cbi-value' }, [ E('label', { 'class': 'cbi-value-title' }, [ _('Mode') ]), E('div', { 'class': 'cbi-value-field' }, [ modeSel ]) ]),
			table,
			E('div', {}, [ addIn, ' ', addBtn ]),
			E('div', { 'class': 'cbi-page-actions' }, [ apply ])
		]);
	},

	render: function(d) {
		var g = d[0];
		/* "ca=PCC n78 627360 | SCC n28 152670" from the modem monitor -> "n78 (main) + n28 (extra)" */
		var ca = (((d[1] || {}).now || '').match(/^ca=(.*)$/m) || [])[1] || '';
		ca = ca.split('|').map(function(p) { var m = p.trim().match(/^(PCC|SCC)\s+(\S+)/); return m ? m[2] + (m[1] === 'PCC' ? ' (main)' : ' (extra)') : ''; })
			.filter(function(x) { return x; }).join(' + ');
		if (g.error)
			return E('div', { 'class': 'alert-message warning' }, [ _('Error') + ': ' + g.error ]);

		var cur = currentCell(g.servingcell) || { rat: '5g', pci: '', arfcn: '', band: '', scs: '30' };

		var rat = E('select', { 'class': 'cbi-input-select' }, [
			E('option', { 'value': '5g', 'selected': cur.rat === '5g' ? '' : null }, [ '5G SA' ]),
			E('option', { 'value': '4g', 'selected': cur.rat === '4g' ? '' : null }, [ '4G LTE' ])
		]);
		var arfcn = E('input', { 'class': 'cbi-input-text', 'value': cur.arfcn });
		var pci = E('input', { 'class': 'cbi-input-text', 'value': cur.pci });
		var scs = E('select', { 'class': 'cbi-input-select' }, SCS.map(function(s) {
			return E('option', { 'value': s, 'selected': s === (cur.scs || '30') ? '' : null }, [ s + ' kHz' ]);
		}));
		var band = E('input', { 'class': 'cbi-input-text', 'value': cur.band });

		function row(label, el, note) {
			return E('div', { 'class': 'cbi-value' }, [
				E('label', { 'class': 'cbi-value-title' }, [ label ]),
				E('div', { 'class': 'cbi-value-field' }, [ el, note ? E('div', { 'class': 'cbi-value-description' }, [ note ]) : '' ])
			]);
		}

		function run(p, msg) {
			return p.then(function(r) {
				if (r.error) ui.addNotification(null, E('p', {}, [ _('Error') + ': ' + r.error ]), 'danger');
				else { ui.addNotification(null, E('p', {}, [ msg ]), 'info'); window.setTimeout(function() { location.reload(); }, 2000); }
			});
		}

		var lock = E('button', { 'class': 'cbi-button cbi-button-apply', 'click': ui.createHandlerFn(this, function() {
			if (!confirm(_('Lock the modem to this cell? If the cell is wrong there is no signal. Safety net: the lock is removed automatically if there is no internet 3 minutes later.')))
				return;
			return run(callSet(rat.value, arfcn.value.trim(), pci.value.trim(), scs.value, band.value.trim()),
				_('Cell lock set. If 5G does not come back, the modem may need a restart (AT console: AT+CFUN=1,1).'));
		}) }, [ _('Lock to this cell') ]);

		function unlockBtn(r, label) {
			return E('button', { 'class': 'cbi-button cbi-button-reset', 'click': ui.createHandlerFn(this, function() {
				return run(callClear(r), _('Lock removed.'));
			}) }, [ label ]);
		}

		return E('div', {}, [
			E('h2', {}, [ _('Cell lock') ]),
			this.renderFreq(d[2]),
			this.renderFinder(d[3]),
			E('h3', {}, [ _('Tower lock (one cell)') ]),
			E('p', { 'class': 'cbi-section-descr' }, [
				_('Keep the modem on one cell (tower sector). The form is filled with the cell in use now. '),
				_('The lock is stored in the modem; the unlock buttons are always available.')
			]),
			/* 2026-12-13 (owner asked why only n78 shows): a lock is for the MAIN cell only */
			E('div', { 'class': 'alert-message notice' }, [
				_('A cell lock holds only the main cell (one band, one PCI). Extra bands used together with it (carrier aggregation) are added by the network from the same tower; they are not part of the lock and are not entered here. '),
				ca ? E('br') : '', ca ? _('In use now: ') + ca : '',
				E('br'), _('Only lock if the modem keeps jumping to a worse cell; an unlocked modem follows the best cell by itself.')
			]),
			E('div', { 'class': 'cbi-section' }, [
				E('h3', {}, [ _('Current lock') ]),
				E('table', { 'class': 'table' }, [
					E('tr', { 'class': 'tr' }, [ E('td', { 'class': 'td left', 'style': 'width:200px;font-weight:bold' }, [ '4G LTE' ]), E('td', { 'class': 'td left' }, [ lockText(g.lte) ]) ]),
					E('tr', { 'class': 'tr' }, [ E('td', { 'class': 'td left', 'style': 'width:200px;font-weight:bold' }, [ '5G SA' ]), E('td', { 'class': 'td left' }, [ lockText(g.nr) ]) ])
				]),
				E('div', { 'class': 'cbi-page-actions' }, [ unlockBtn('4g', _('Unlock 4G')), ' ', unlockBtn('5g', _('Unlock 5G')) ])
			]),
			E('div', { 'class': 'cbi-section' }, [
				E('h3', {}, [ _('New lock') ]),
				row(_('Network'), rat),
				row(_('ARFCN / EARFCN'), arfcn),
				row(_('PCI'), pci),
				row(_('SCS (5G only)'), scs),
				row(_('Band (5G only)'), band, _('Number only, e.g. 78 for n78')),
				E('div', { 'class': 'cbi-page-actions' }, [ lock ])
			])
		]);
	},

	handleSave: null,
	handleSaveApply: null,
	handleReset: null
});

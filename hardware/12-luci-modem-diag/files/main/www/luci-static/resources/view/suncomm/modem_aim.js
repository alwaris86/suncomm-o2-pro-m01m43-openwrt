'use strict';
'require view';
'require rpc';
'require ui';

// Modem -> Antenna aim (POWERUSER_PLAN §8 F1 + F2, phase 3, 2026-12-13). Read-only: polls the modem once a second
// while the page is visible; colour and tone come from the signal, computed here in the browser.

var callAim = rpc.declare({ object: 'modem-diag', method: 'aim', expect: { '': {} } });

function num(v) { var n = parseInt(v, 10); return isNaN(n) ? null : n; }

function parseCell(text) {
	var r = {};
	(text || '').split('\n').forEach(function(l) {
		var f = l.replace(/^\+QENG: /, '').split(',').map(function(x) { return x.replace(/"/g, ''); });
		if (f[0] === 'servingcell' && f[2] === 'NR5G-SA') r = { rat: '5G SA', pci: f[7], band: 'n' + f[10], rsrp: num(f[12]), rsrq: num(f[13]), sinr: num(f[14]) };
		else if (f[0] === 'servingcell' && f[2] === 'LTE') r = { rat: '4G', pci: f[7], band: 'B' + f[9], rsrp: num(f[13]), rsrq: num(f[14]), sinr: num(f[16]) };
		else if (f[0] === 'NR5G-NSA') r = { rat: '5G NSA', pci: f[3], band: 'n' + f[8], rsrp: num(f[4]), sinr: num(f[5]), rsrq: num(f[6]) };
	});
	return r;
}

function parseAnt(text) {
	return (text || '').split('\n').filter(function(l) { return l.indexOf('+QRSRP:') === 0; }).map(function(l) {
		var f = l.replace(/^\+QRSRP: */, '').split(',');
		return { rat: f[4] || '', v: f.slice(0, 4).map(num) };
	});
}

/* 2026-12-13 (owner): green / yellow / red per value. Limits are common 5G guide values:
 * RSRP (strength) >= -90 good, -90..-105 fair, < -105 poor; SINR (quality) >= 13 good, 0..13 fair, < 0 poor;
 * RSRQ (quality incl. load) >= -10 good, -10..-15 fair, < -15 poor. */
var LIMITS = { rsrp: [ -90, -105 ], sinr: [ 13, 0 ], rsrq: [ -10, -15 ] };
var LEVELS = [ [ '#27ae60', _('Good') ], [ '#d4ac0d', _('Fair') ], [ '#c0392b', _('Poor') ] ];

function level(kind, v) {
	if (v == null) return null;
	var l = LIMITS[kind];
	return v >= l[0] ? 0 : v >= l[1] ? 1 : 2;
}

return view.extend({
	render: function() {
		/* 2026-12-13 (owner): one card per value (wrap on a phone), each with its own green / yellow / red */
		var cards = {};
		var big = E('div', { 'style': 'display:flex;flex-wrap:wrap;justify-content:center;gap:0.5em' },
			[ [ 'rsrp', _('Signal strength (RSRP)'), 'dBm' ], [ 'sinr', _('Signal quality (SINR)'), 'dB' ], [ 'rsrq', _('Signal quality (RSRQ)'), 'dB' ] ].map(function(k) {
				var val = E('div', { 'style': 'font-size:clamp(1.8em, 9vw, 2.6em);font-weight:bold;white-space:nowrap;line-height:1.1' }, [ '...' ]);
				var word = E('div', { 'style': 'font-size:1em;font-weight:bold' }, [ '' ]);
				var card = E('div', { 'style': 'flex:1 1 9em;max-width:16em;text-align:center;padding:0.5em;border-radius:8px;color:#fff;background:#777' }, [
					E('div', { 'style': 'font-size:0.85em;opacity:0.95' }, [ k[1] ]), val, word ]);
				cards[k[0]] = { card: card, val: val, word: word, unit: k[2] };
				return card;
			}));
		var legend = E('div', { 'class': 'cbi-value-description', 'style': 'text-align:center' }, [
			_('Green = good, yellow = fair, red = poor. Strength RSRP: good from -90 dBm, poor below -105. Quality SINR: good from 13 dB, poor below 0. RSRQ: good from -10 dB, poor below -15.') ]);
		var show = function(k, v) {
			var c = cards[k], lv = level(k, v);
			c.val.textContent = v != null ? v + ' ' + c.unit : '-';
			c.word.textContent = lv != null ? LEVELS[lv][1] : '';
			c.card.style.background = lv != null ? LEVELS[lv][0] : '#777';
		};
		var info = E('div', { 'style': 'text-align:center;margin:0.5em 0 1em' }, [ _('Waiting for the modem...') ]);
		var antBody = E('tbody', {});
		var sound = E('input', { 'type': 'checkbox' });
		var audio = null, osc = null, gain = null;

		/* 2026-12-13 (owner: "which signal does the sound follow?"): choose RSRP, SINR or RSRQ of the main cell */
		var follow = E('select', { 'class': 'cbi-input-select', 'style': 'width:auto' }, [
			E('option', { 'value': 'rsrp' }, [ _('signal strength (RSRP)') ]),
			E('option', { 'value': 'sinr' }, [ _('signal quality (SINR)') ]),
			E('option', { 'value': 'rsrq' }, [ _('signal quality (RSRQ)') ]) ]);
		var RANGE = { rsrp: [ -120, -70 ], sinr: [ -5, 30 ], rsrq: [ -20, -3 ] };   /* low tone .. high tone */
		var beep = function(c) {
			var r = RANGE[follow.value], v = c[follow.value];
			if (v == null) return;
			if (!sound.checked) return;
			if (!audio) {
				audio = new (window.AudioContext || window.webkitAudioContext)();
				osc = audio.createOscillator(); gain = audio.createGain();
				osc.connect(gain); gain.connect(audio.destination); gain.gain.value = 0; osc.start();
			}
			// -120 dBm -> 300 Hz ... -70 dBm -> 1200 Hz: higher tone = stronger signal
			var f = 300 + Math.max(0, Math.min(1, (v - r[0]) / (r[1] - r[0]))) * 900;
			osc.frequency.setValueAtTime(f, audio.currentTime);
			gain.gain.setValueAtTime(0.2, audio.currentTime);
			gain.gain.setValueAtTime(0, audio.currentTime + 0.15);
		};

		var update = function(r) {
			if (r.error) { info.textContent = _('Modem busy, retrying...'); return; }
			var c = parseCell(r.servingcell);
			show('rsrp', c.rsrp); show('sinr', c.sinr); show('rsrq', c.rsrq);
			info.textContent = [ c.rat, c.band, c.pci ? 'PCI ' + c.pci : '' ].filter(function(v) { return v; }).join('  ·  ');
			beep(c);
			var rows = parseAnt(r.qrsrp);
			antBody.replaceChildren.apply(antBody, rows.map(function(a) {
				var real = a.v.filter(function(v) { return v != null && v > -140; });
				var best = real.length ? Math.max.apply(null, real) : null;
				return E('tr', { 'class': 'tr' }, [ E('td', { 'class': 'td' }, [ a.rat ]) ].concat(a.v.map(function(v) {
					var bad = v == null || v <= -140 || (best != null && best - v >= 10);
					/* same green / yellow / red as the cards (RSRP limits); a weak path stays red */
					var col = bad ? LEVELS[2][0] : LEVELS[level('rsrp', v)][0];
					return E('td', { 'class': 'td', 'style': 'color:' + col + ';font-weight:bold' },
						[ v == null || v <= -140 ? _('no signal') : v + ' dBm' ]);
				})));
			}));
		};

		var busy = false;
		var tick = function() {
			if (document.hidden || busy) return;
			busy = true;
			callAim().then(update).catch(function() { info.textContent = _('No answer, retrying...'); }).finally(function() { busy = false; });
		};
		window.setInterval(tick, 1000);
		tick();

		return E('div', {}, [
			E('h2', {}, [ _('Antenna aim') ]),
			E('p', { 'class': 'cbi-section-descr' }, [
				_('Turn or move the router slowly and watch the three cards: green is good, yellow fair, red poor. '),
				_('The big number is the signal strength RSRP: closer to zero is better. With sound on, a higher tone means a stronger signal. '),
				_('Readings stop while this page is not visible.')
			]),
			E('div', { 'class': 'cbi-section' }, [
				big, legend, info,
				E('label', {}, [ sound, ' ', _('Sound (tap once to allow audio on a phone)') ]),
				E('div', { 'style': 'margin-top:0.4em' }, [ _('Sound follows: '), follow, ' ', _('of the main band (higher tone = better)') ])
			]),
			E('h3', {}, [ _('Antenna health') ]),
			E('p', { 'class': 'cbi-section-descr' }, [ _('Signal strength per receive path, same colours as above. Red also means no signal or 10 dB or more weaker than the best path (check that antenna and its cable).') ]),
			E('table', { 'class': 'table' }, [
				E('thead', {}, [ E('tr', { 'class': 'tr table-titles' }, [ E('th', { 'class': 'th' }, [ _('Network') ]),
					E('th', { 'class': 'th' }, [ 'PRX' ]), E('th', { 'class': 'th' }, [ 'DRX' ]), E('th', { 'class': 'th' }, [ 'RX2' ]), E('th', { 'class': 'th' }, [ 'RX3' ]) ]) ]),
				antBody
			])
		]);
	},

	handleSave: null,
	handleSaveApply: null,
	handleReset: null
});

'use strict';
'require view';
'require rpc';
'require poll';

var callStatus = rpc.declare({ object: 'modem-diag', method: 'status', expect: { '': {} } });
var callInfo = rpc.declare({ object: 'modem-diag', method: 'info', expect: { '': {} } });

/* Field names of AT+QENG="servingcell" replies (Quectel RM520N). */
var FIELDS = {
	'NR5G-SA':  [ 'Duplex', 'MCC', 'MNC', 'Cell ID', 'PCI', 'TAC', 'ARFCN', 'Band', 'DL bandwidth', 'RSRP (dBm)', 'RSRQ (dB)', 'SINR (dB)', 'SCS', 'Srxlev' ],
	'LTE':      [ 'Duplex', 'MCC', 'MNC', 'Cell ID', 'PCI', 'EARFCN', 'Band', 'UL bandwidth', 'DL bandwidth', 'TAC', 'RSRP (dBm)', 'RSRQ (dB)', 'RSSI (dBm)', 'SINR', 'CQI', 'TX power', 'Srxlev' ],
	'NR5G-NSA': [ 'MCC', 'MNC', 'PCI', 'RSRP (dBm)', 'SINR (dB)', 'RSRQ (dB)', 'ARFCN', 'Band', 'DL bandwidth', 'SCS' ]
};
var SCS = [ '15 kHz', '30 kHz', '60 kHz', '120 kHz', '240 kHz' ];
/* NR DL bandwidth codes (Quectel): 0=5 ... 12=100, 13=200, 14=400 MHz. */
var NRBW = [ 5, 10, 15, 20, 25, 30, 40, 50, 60, 70, 80, 90, 100, 200, 400 ];

function fields(line) {
	return line.replace(/^\+[A-Z]+:\s*/, '').split(',').map(function(s) { return s.trim().replace(/^"|"$/g, ''); });
}

/* Returns [ { title, rows: [[name, value]] } ] from the servingcell reply. */
function parseServing(text) {
	var out = [], state = null;
	(text || '').split('\n').forEach(function(l) {
		if (l.indexOf('+QENG:') !== 0) return;
		var f = fields(l), mode, vals;
		if (f[0] === 'servingcell') {
			state = f[1];
			mode = f[2];
			vals = f.slice(3);
		}
		else {
			mode = f[0];
			vals = f.slice(1);
		}
		if (!FIELDS[mode]) return;
		var rows = FIELDS[mode].map(function(n, i) {
			var v = vals[i] || '—';
			if (n === 'SCS' && /^[0-4]$/.test(v)) v = SCS[+v];
			if (n === 'DL bandwidth' && mode !== 'LTE' && /^\d+$/.test(v) && NRBW[+v]) v = NRBW[+v] + ' MHz';
			return [ n, v ];
		}).filter(function(r) { return r[1] !== '-' && r[1] !== '—'; });
		out.push({ title: mode === 'NR5G-SA' ? '5G SA' : mode === 'NR5G-NSA' ? '5G NSA' : '4G LTE', rows: rows });
	});
	return { state: state, cells: out };
}

function table(rows) {
	return E('table', { 'class': 'table' }, rows.map(function(r) {
		return E('tr', { 'class': 'tr' }, [
			E('td', { 'class': 'td left', 'style': 'width:200px;font-weight:bold' }, [ r[0] ]),
			E('td', { 'class': 'td left' }, [ r[1] ])
		]);
	}));
}

/* +QCAINFO: "PCC",627360,12,"NR5G BAND 78",364  /  "SCC",152670,3,"NR5G BAND 28",1,364,0,-,-  (LTE: "LTE BAND 3") */
function parseCa(l) {
	var f = l.split(',').map(function(s) { return s.trim().replace(/^"|"$/g, ''); });
	var bm = (f[3] || '').match(/^(NR5G|LTE) BAND (\d+)/);
	if (!bm) return null;
	var nr = bm[1] === 'NR5G', bw = f[2];
	var LTERB = { 6: 1.4, 15: 3, 25: 5, 50: 10, 75: 15, 100: 20 };   /* LTE reports resource blocks */
	if (/^\d+$/.test(bw)) bw = nr ? (NRBW[+bw] ? NRBW[+bw] + ' MHz' : bw) : (LTERB[+bw] ? LTERB[+bw] + ' MHz' : bw);
	return { role: f[0], arfcn: f[1], bw: bw, band: (nr ? 'n' : 'B') + bm[2], pci: (nr && f[0] === 'PCC') ? f[4] : f[5] };   /* LTE PCC has a state field before the PCI */
}

function lines(text, prefix) {
	return (text || '').split('\n').filter(function(l) { return l.indexOf(prefix) === 0; })
		.map(function(l) { return l.replace(prefix, '').trim(); });
}

return view.extend({
	load: function() {
		return callStatus().catch(function(err) { return { error: err.message || String(err) }; });
	},

	renderBody: function(st) {
		if (st.error)
			return E('div', { 'class': 'alert-message warning' }, [ _('Error') + ': ' + st.error ]);

		var sc = parseServing(st.servingcell), body = [];
		var ca = lines(st.cainfo, '+QCAINFO:').map(parseCa).filter(function(c) { return c; });

		body.push(E('h3', {}, [ _('Network') ]));
		body.push(table([ [ _('Connection state'), sc.state || '—' ] ].concat(
			ca.length ? [ [ _('Bands in use'), E('strong', {}, [ ca.map(function(c) {
				return c.band + ' (' + (c.role === 'PCC' ? _('main') : _('extra')) + ')'; }).join(' + ') ]) ] ] : [],
			lines(st.nwinfo, '+QNWINFO:').map(function(l) { return [ _('Main band (operator / access)'), l.replace(/"/g, '') ]; }))));

		sc.cells.forEach(function(c) {
			body.push(E('h3', {}, [ _('Main cell') + ' — ' + c.title ]));
			body.push(table(c.rows));
		});

		if (ca.length) {
			/* 2026-12-13: readable table instead of the raw reply. PCC = main carrier, SCC = extra carrier added by the network */
			body.push(E('h3', {}, [ _('Carrier aggregation (bands used together)') ]));
			body.push(E('table', { 'class': 'table' }, [ E('tr', { 'class': 'tr table-titles' }, [
				E('th', { 'class': 'th' }, [ _('Role') ]), E('th', { 'class': 'th' }, [ _('Band') ]), E('th', { 'class': 'th' }, [ 'ARFCN' ]),
				E('th', { 'class': 'th' }, [ _('Bandwidth') ]), E('th', { 'class': 'th' }, [ 'PCI' ]) ]) ].concat(ca.map(function(c) {
				return E('tr', { 'class': 'tr' }, [ c.role === 'PCC' ? _('main (PCC)') : _('extra (SCC)'), c.band, c.arfcn, c.bw, c.pci ].map(function(v) {
					return E('td', { 'class': 'td' }, [ v ]); }));
			}))));
			var pcis = ca.map(function(c) { return c.pci; }).filter(function(p, i, a) { return p && a.indexOf(p) === i; });
			if (ca.length > 1 && pcis.length === 1)
				body.push(E('p', { 'class': 'cbi-value-description' }, [ _('All carriers have the same PCI (%s): they come from the same tower and sector.').format(pcis[0]) ]));
		}

		/* Sensors that read 0 are not fitted on this modem: hide them. */
		var t = lines(st.temp, '+QTEMP:').filter(function(l) { return !/"0"\s*$/.test(l); });
		if (t.length) {
			body.push(E('h3', {}, [ _('Modem temperatures') ]));
			body.push(table(t.map(function(l) { var f = l.replace(/"/g, '').split(','); return [ f[0], (f[1] || '—') + ' °C' ]; })));
		}
		return E('div', {}, body);
	},

	/* 2026-12-13 (owner): model and full firmware build, read once (the serial number / IMEI is not shown) */
	renderModem: function(i) {
		if (!i || i.error) return E('div', {}, [ E('h3', {}, [ _('Modem') ]), E('p', { 'class': 'cbi-value-description' }, [ i && i.error ? i.error : _('not available') ]) ]);
		return E('div', {}, [ E('h3', {}, [ _('Modem') ]), table([
			[ _('Model'), [ i.manufacturer, i.model ].filter(function(v) { return v; }).join(' ') || '—' ],
			[ _('Firmware (full)'), i.firmware || i.revision || '—' ]
		]) ]);
	},

	render: function(st) {
		var self = this, box = E('div', {}, [ this.renderBody(st) ]);
		var modem = E('div', {}, [ E('p', { 'class': 'cbi-value-description' }, [ _('Reading modem model and firmware...') ]) ]);
		callInfo().then(function(i) { modem.replaceChildren(self.renderModem(i)); })
			.catch(function(err) { modem.replaceChildren(self.renderModem({ error: err.message || String(err) })); });

		poll.add(function() {
			return callStatus().then(function(s) {
				box.replaceChildren(self.renderBody(s));
			}).catch(function() {});
		}, 15);

		return E('div', { 'class': 'cbi-section' }, [
			E('h2', {}, [ _('5G info') ]),
			E('p', { 'class': 'cbi-section-descr' }, [ _('Live modem values, refreshed every 15 seconds.') ]),
			box,
			modem
		]);
	},

	handleSave: null,
	handleSaveApply: null,
	handleReset: null
});

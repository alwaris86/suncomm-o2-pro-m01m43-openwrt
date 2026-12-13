'use strict';
'require view';
'require rpc';
'require ui';
'require poll';

// Services -> Blocking categories (owner 2026-12-13): one on/off switch per category on top of adblock.
// On = adblock downloads that list; off = adblock drops it. Memory: about 80 bytes per blocked domain.

var callGet = rpc.declare({ object: 'suncomm-adblock', method: 'get', expect: { '': {} } });
var callSet = rpc.declare({ object: 'suncomm-adblock', method: 'set', params: [ 'cats' ], expect: { '': {} } });

return view.extend({
	load: function() {
		return callGet().catch(function(err) { return { error: err.message || String(err) }; });
	},

	statusBox: function(m) {
		var mb = m.mem_avail_kb ? Math.round(m.mem_avail_kb / 1024) : '-';
		return E('div', { 'id': 'adb-status' }, [
			E('p', {}, [ E('strong', {}, [ _('Free memory: ') + mb + ' MB' ]),
				m.mem_avail_kb && m.mem_avail_kb < 60000 ? E('span', { 'style': 'color:#c00' }, [ ' ' + _('(low: keep at least 60 MB free)') ]) : '' ]),
			m.busy ? E('p', { 'style': 'color:#b60' }, [ _('Adblock is working on the last change (about a minute)...') ]) : '',
			E('pre', { 'style': 'white-space:pre-wrap' }, [ m.status || '-' ]),
			m.log ? E('details', {}, [ E('summary', {}, [ _('Recent changes') ]), E('pre', { 'style': 'white-space:pre-wrap' }, [ m.log ]) ]) : ''
		]);
	},

	render: function(m) {
		if (m.error)
			return E('div', { 'class': 'alert-message warning' }, [ _('Could not read the settings: ') + m.error ]);

		var self = this;
		var rows = [ E('tr', { 'class': 'tr table-titles' }, [
			E('th', { 'class': 'th' }, [ _('On') ]), E('th', { 'class': 'th' }, [ _('Category') ]),
			E('th', { 'class': 'th' }, [ _('What it blocks') ]), E('th', { 'class': 'th' }, [ _('Memory') ]) ]) ];
		(m.cats || []).forEach(function(c) {
			rows.push(E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td' }, [ E('input', { 'type': 'checkbox', 'data-id': c.id, 'checked': c.on ? '' : null }) ]),
				E('td', { 'class': 'td' }, [ E('strong', {}, [ c.label ]) ]),
				E('td', { 'class': 'td' }, [ c.descr ]),
				E('td', { 'class': 'td' }, [ c.size ])
			]));
		});

		var apply = function() {
			var ids = Array.prototype.slice.call(document.querySelectorAll('input[data-id]'))
				.filter(function(i) { return i.checked; }).map(function(i) { return i.getAttribute('data-id'); });
			var msg = ids.length ? _('Apply these categories? Adblock downloads the lists again (about a minute; websites may load slowly meanwhile).')
				: _('Nothing ticked: this removes all the categories on this page (lists chosen on the Services -> Adblock page stay). Continue?');
			if (!confirm(msg)) return;
			return callSet(ids.join(',')).then(function(r) {
				ui.addNotification(null, E('p', {}, [ r.error ? _('Not applied: ') + r.error : r.result ]), r.error ? 'warning' : 'info');
			});
		};

		poll.add(function() {
			return callGet().then(function(n) {
				var old = document.getElementById('adb-status');
				if (old && !n.error) old.replaceWith(self.statusBox(n));
			});
		}, 10);

		return E('div', { 'class': 'cbi-map' }, [
			E('h2', {}, [ _('Blocking categories') ]),
			E('div', { 'class': 'cbi-map-descr' }, [
				_('Tick what to block for every device on this router. Each ticked category is a list that adblock downloads and keeps in memory (about 8 MB per 100,000 sites). Untick to remove it. More lists and details: Services -> Adblock.') ]),
			E('table', { 'class': 'table' }, rows),
			E('div', { 'class': 'cbi-page-actions' }, [ E('button', { 'class': 'btn cbi-button-apply', 'click': ui.createHandlerFn(this, apply) }, [ _('Apply') ]) ]),
			E('h3', {}, [ _('Status') ]),
			this.statusBox(m)
		]);
	},

	handleSaveApply: null,
	handleSave: null,
	handleReset: null
});

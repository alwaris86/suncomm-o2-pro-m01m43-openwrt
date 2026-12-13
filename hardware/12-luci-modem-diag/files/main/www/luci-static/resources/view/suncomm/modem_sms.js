'use strict';
'require view';
'require rpc';
'require ui';

var callList = rpc.declare({ object: 'modem-diag', method: 'sms_list', expect: { '': {} } });
var callSend = rpc.declare({ object: 'modem-diag', method: 'sms_send', params: [ 'number', 'text' ], expect: { '': {} } });
var callDelete = rpc.declare({ object: 'modem-diag', method: 'sms_delete', params: [ 'path' ], expect: { '': {} } });

function notify(r, msg) {
	if (r.error) ui.addNotification(null, E('p', {}, [ _('Error') + ': ' + r.error ]), 'danger');
	else { ui.addNotification(null, E('p', {}, [ msg ]), 'info'); window.setTimeout(function() { location.reload(); }, 1500); }
}

return view.extend({
	load: function() {
		return callList().catch(function(err) { return { error: err.message || String(err) }; });
	},

	render: function(l) {
		if (l.error)
			return E('div', { 'class': 'alert-message warning' }, [ _('Error') + ': ' + l.error ]);

		var msgs = (l.messages || []).slice().sort(function(a, b) { return (b.timestamp || '').localeCompare(a.timestamp || ''); });

		var rows = [ E('tr', { 'class': 'tr table-titles' }, [
			E('th', { 'class': 'th' }, [ _('From / to') ]),
			E('th', { 'class': 'th' }, [ _('Time') ]),
			E('th', { 'class': 'th' }, [ _('Message') ]),
			E('th', { 'class': 'th' }, [ '' ])
		]) ];

		msgs.forEach(function(m) {
			rows.push(E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td' }, [ (m.type === 'submit' ? '→ ' : '') + (m.number || '—') ]),
				E('td', { 'class': 'td' }, [ (m.timestamp || '').replace('T', ' ').replace(/[+-]\d\d(:?\d\d)?$/, '') ]),
				E('td', { 'class': 'td', 'style': 'white-space:pre-wrap' }, [ m.text || '' ]),
				E('td', { 'class': 'td' }, [ E('button', { 'class': 'cbi-button cbi-button-remove', 'click': ui.createHandlerFn(this, function() {
					if (!confirm(_('Delete this message?'))) return;
					return callDelete(m.path).then(function(r) { notify(r, _('Message deleted.')); });
				}) }, [ _('Delete') ]) ])
			]));
		});
		if (!msgs.length)
			rows.push(E('tr', { 'class': 'tr' }, [ E('td', { 'class': 'td', 'colspan': 4 }, [ _('No messages.') ]) ]));

		var number = E('input', { 'class': 'cbi-input-text', 'placeholder': '+60123456789' });
		var text = E('textarea', { 'class': 'cbi-input-textarea', 'rows': 4, 'style': 'width:100%', 'maxlength': 640 });
		var count = E('span', {}, [ '0 / 640' ]);
		text.addEventListener('input', function() { count.textContent = text.value.length + ' / 640'; });

		var send = E('button', { 'class': 'cbi-button cbi-button-apply', 'click': ui.createHandlerFn(this, function() {
			var t = text.value.replace(/'/g, '’');
			if (!number.value.trim() || !t.trim())
				return ui.addNotification(null, E('p', {}, [ _('Enter a number and a message.') ]), 'warning');
			return callSend(number.value.trim(), t).then(function(r) { notify(r, _('Message sent.')); });
		}) }, [ _('Send') ]);

		return E('div', {}, [
			E('h2', {}, [ _('SMS') ]),
			E('p', { 'class': 'cbi-section-descr' }, [ _('Messages stored by the modem (through ModemManager).') ]),
			E('div', { 'class': 'cbi-section' }, [ E('table', { 'class': 'table' }, rows) ]),
			E('div', { 'class': 'cbi-section' }, [
				E('h3', {}, [ _('New message') ]),
				E('div', { 'class': 'cbi-value' }, [ E('label', { 'class': 'cbi-value-title' }, [ _('Number') ]), E('div', { 'class': 'cbi-value-field' }, [ number ]) ]),
				E('div', { 'class': 'cbi-value' }, [ E('label', { 'class': 'cbi-value-title' }, [ _('Message') ]), E('div', { 'class': 'cbi-value-field' }, [ text, E('div', { 'class': 'cbi-value-description' }, [ count ]) ]) ]),
				E('div', { 'class': 'cbi-page-actions' }, [ send ])
			])
		]);
	},

	handleSave: null,
	handleSaveApply: null,
	handleReset: null
});

'use strict';
'require view';
'require rpc';
'require ui';

var callGet = rpc.declare({ object: 'modem-diag', method: 'ttl_get', expect: { '': {} } });
var callSet = rpc.declare({ object: 'modem-diag', method: 'ttl_set', params: [ 'enabled', 'value' ], expect: { '': {} } });

return view.extend({
	load: function() {
		return callGet().catch(function(err) { return { error: err.message || String(err) }; });
	},

	render: function(t) {
		if (t.error)
			return E('div', { 'class': 'alert-message warning' }, [ _('Error') + ': ' + t.error ]);

		var on = E('input', { 'type': 'checkbox' });
		on.checked = !!t.enabled;
		var val = E('input', { 'class': 'cbi-input-text', 'type': 'number', 'min': 1, 'max': 255, 'value': t.value || 64 });

		var save = E('button', { 'class': 'cbi-button cbi-button-apply', 'click': ui.createHandlerFn(this, function() {
			var v = parseInt(val.value, 10);
			if (!(v >= 1 && v <= 255))
				return ui.addNotification(null, E('p', {}, [ _('TTL must be 1 to 255.') ]), 'warning');
			if (!on.checked && !confirm(_('Switch TTL off? Many operators then treat your devices as tethering and websites may stop loading.')))
				return;
			return callSet(on.checked, v).then(function(r) {
				if (r.error) ui.addNotification(null, E('p', {}, [ _('Error') + ': ' + r.error ]), 'danger');
				else { ui.addNotification(null, E('p', {}, [ _('TTL setting saved and firewall reloaded.') ]), 'info'); window.setTimeout(function() { location.reload(); }, 1500); }
			});
		}) }, [ _('Save') ]);

		function row(label, el, note) {
			return E('div', { 'class': 'cbi-value' }, [
				E('label', { 'class': 'cbi-value-title' }, [ label ]),
				E('div', { 'class': 'cbi-value-field' }, [ el, note ? E('div', { 'class': 'cbi-value-description' }, [ note ]) : '' ])
			]);
		}

		return E('div', {}, [
			E('h2', {}, [ _('TTL') ]),
			E('p', { 'class': 'cbi-section-descr' }, [
				_('Sets the TTL (IPv4) and hop limit (IPv6) of everything leaving through the 5G link, like the stock "TTL Config" page. '),
				_('The default 64 makes traffic from your devices look like the router\'s own; without it the operator may block or slow it as tethering.')
			]),
			E('div', { 'class': 'cbi-section' }, [
				row(_('Firewall rule active now'), E('span', {}, [ t.active ? _('yes') : _('no') ])),
				row(_('Set TTL on the 5G link'), on),
				row(_('TTL / hop limit'), val, _('Default 64')),
				E('div', { 'class': 'cbi-page-actions' }, [ save ])
			])
		]);
	},

	handleSave: null,
	handleSaveApply: null,
	handleReset: null
});

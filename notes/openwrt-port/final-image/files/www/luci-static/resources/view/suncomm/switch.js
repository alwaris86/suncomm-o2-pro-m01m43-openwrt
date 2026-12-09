'use strict';
'require view';
'require fs';
'require ui';

// Suncomm O2 Pro: System > Firmware switch (the owner 2026-12-05). "Start Suncomm" sets fb_fell=yes in the U-Boot settings
// (0:APPSBLENV) via /usr/sbin/suncomm-switch, then the router restarts into Suncomm 3.4.2. Neither firmware is rewritten.

function parseStatus(res) {
	var out = (res && res.stdout) || '', next = (out.match(/next=(\w+)/) || [])[1] || 'unknown';
	return { next: next, raw: out.trim() };
}

return view.extend({
	load: function() {
		return L.resolveDefault(fs.exec('/usr/sbin/suncomm-switch', [ 'status' ]), null).then(parseStatus);
	},

	doSwitch: function() {
		ui.showModal(_('Start Suncomm?'), [
			E('p', _('The router restarts into the Suncomm firmware (about 2 minutes). Your OpenWrt settings stay saved here.')),
			E('p', _('To come back: open https://192.168.100.1/cgi-bin/luci , log in, then System > Firmware switch > Start OpenWrt now.')),
			E('div', { 'class': 'right' }, [
				E('button', { 'class': 'btn', 'click': ui.hideModal }, _('Cancel')), ' ',
				E('button', { 'class': 'btn cbi-button-action important', 'click': function() {
					ui.showModal(_('Switching…'), [ E('p', { 'class': 'spinning' }, _('Setting the next start to Suncomm…')) ]);
					return fs.exec('/usr/sbin/suncomm-switch', [ 'stock' ]).then(function(res) {
						if (res.code !== 0) {
							ui.hideModal();
							ui.addNotification(null, E('p', _('Nothing changed: ') + ((res.stdout || '') + (res.stderr || '')).trim()), 'error');
							return;
						}
						ui.showModal(_('Restarting into Suncomm'), [
							E('p', _('Done. The router is restarting into Suncomm now.')),
							E('p', _('In about 2 minutes, open http://192.168.100.1 (the Suncomm page).'))
						]);
					}).catch(function(e) {
						ui.hideModal();
						ui.addNotification(null, E('p', _('Nothing changed: ') + e.message), 'error');
					});
				} }, _('Start Suncomm now'))
			])
		]);
	},

	render: function(st) {
		var nextTxt = { openwrt: _('OpenWrt (this firmware)'), suncomm: _('Suncomm 3.4.2'), unknown: _('unknown') }[st.next] || st.next;
		return E('div', { 'class': 'cbi-map' }, [
			E('h2', _('Firmware switch')),
			E('div', { 'class': 'cbi-map-descr' }, _('This router has two firmware halves: OpenWrt (running now) and the original Suncomm firmware, which is kept untouched. Choose which one starts.')),
			E('div', { 'class': 'cbi-section' }, [
				E('table', { 'class': 'table' }, [
					E('tr', { 'class': 'tr' }, [ E('td', { 'class': 'td left', 'width': '33%' }, _('Running now')), E('td', { 'class': 'td left' }, 'OpenWrt') ]),
					E('tr', { 'class': 'tr' }, [ E('td', { 'class': 'td left' }, _('Next start')), E('td', { 'class': 'td left' }, nextTxt) ])
				]),
				E('p', {}, E('button', {
					'class': 'btn cbi-button-action important',
					'disabled': st.next === 'unknown' ? '' : null,
					'click': ui.createHandlerFn(this, 'doSwitch')
				}, _('Start Suncomm…'))),
				E('p', { 'style': 'opacity:.7' }, _('Safety: if OpenWrt ever fails to start, switching the router off and on 3 times also brings Suncomm back.'))
			])
		]);
	},

	handleSaveApply: null,
	handleSave: null,
	handleReset: null
});

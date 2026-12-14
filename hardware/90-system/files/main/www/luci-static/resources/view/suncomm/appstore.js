'use strict';
'require view';
'require fs';
'require ui';

// Suncomm O2 Pro: System > App store (owner 2026-12-14). Switches OpenWrt's daily store on or off through
// /usr/sbin/suncomm-appstore; our own app store and the lock on the system parts always stay on.

function parseStatus(res) {
	var out = (res && res.code === 0 && res.stdout) || '';
	var store = out.match(/^app store: (on|off)(?: \((.*)\))?/m),
	    daily = out.match(/^OpenWrt daily store: (on|off)/m),
	    lock = out.match(/^locked system parts: (\d+) of (\d+)/m);
	return {
		ok: !!(store && daily && lock),
		store: store && store[1] === 'on', id: (store && store[2]) || '',
		daily: daily && daily[1] === 'on',
		locked: lock ? +lock[1] : 0, total: lock ? +lock[2] : 0
	};
}

function readStatus() {
	return L.resolveDefault(fs.exec('/usr/sbin/suncomm-appstore', [ 'status' ]), null).then(parseStatus);
}

return view.extend({
	load: readStatus,

	apply: function(on) {
		ui.showModal(_('App store'), [ E('p', { 'class': 'spinning' }, _('Saving…')) ]);
		return fs.exec('/usr/sbin/suncomm-appstore', [ on ? 'daily' : 'frozen' ]).then(function(res) {
			if (res.code !== 0)
				throw new Error(((res.stdout || '') + (res.stderr || '')).trim() || _('unknown error'));
			return readStatus();
		}).then(L.bind(function(st) {
			if (!st.ok || st.daily !== on)
				throw new Error(_('the setting did not change'));
			ui.hideModal();
			this.draw(st);
			ui.addTimeLimitedNotification(null, E('p', on
				? _('OpenWrt daily store is on. Open the Software page and press "Update lists" to see its apps.')
				: _('OpenWrt daily store is off. Open the Software page and press "Update lists" to refresh the list.')), 8000, 'info');
		}, this)).catch(function(e) {
			ui.hideModal();
			ui.addNotification(null, E('p', _('Could not switch: ') + e.message), 'error');
		});
	},

	confirmOn: function() {
		ui.showModal(_('Turn on the OpenWrt daily store?'), [
			E('p', _('It has more and newer apps, but they are not built for this exact system.')),
			E('ul', [
				E('li', _('Some apps may refuse to install, or may not work properly. You can remove them again.')),
				E('li', _('The system parts stay locked, so "upgrade all" does not replace them.')),
				E('li', _('Take kernel drivers (kmod-…) only from our own driver store; the daily ones do not fit.'))
			]),
			E('div', { 'class': 'right' }, [
				E('button', { 'class': 'btn', 'click': ui.hideModal }, _('Cancel')), ' ',
				E('button', { 'class': 'btn cbi-button-action important', 'click': L.bind(this.apply, this, true) }, _('Turn on'))
			])
		]);
	},

	draw: function(st) {
		var row = function(name, value) {
			return E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td left', 'width': '33%' }, name), E('td', { 'class': 'td left' }, value) ]);
		};
		var rows = st.ok ? [
			row(_('Suncomm O2 app store'), st.store ? _('On') + ' (' + st.id + ')' : _('Off')),
			row(_('OpenWrt daily store'), st.daily ? _('On') : _('Off (recommended)')),
			row(_('Locked system parts'), _('%d of %d').format(st.locked, st.total))
		] : [ row(_('Status'), _('Could not be read')) ];

		L.dom.content(this.box, [
			E('table', { 'class': 'table' }, rows),
			E('p', {}, [
				E('button', {
					'class': 'btn cbi-button-action important',
					'disabled': (st.ok && L.hasViewPermission()) ? null : '',
					'click': ui.createHandlerFn(this, function() { return st.daily ? this.apply(false) : this.confirmOn(); })
				}, st.daily ? _('Turn off the daily store') : _('Turn on the daily store…')), ' ',
				E('a', { 'class': 'btn', 'href': L.url('admin/system/package-manager') }, _('Open the Software page'))
			])
		]);
	},

	render: function(st) {
		this.box = E('div', { 'class': 'cbi-section' });
		this.draw(st);
		return E('div', { 'class': 'cbi-map' }, [
			E('h2', _('App store')),
			E('div', { 'class': 'cbi-map-descr' }, _('Apps come from our own store, built together with this firmware, so they fit. The OpenWrt daily store can be added for more and newer apps, at your own risk. Your choice is kept after firmware updates.')),
			this.box,
			E('p', { 'style': 'opacity:.7' }, _('Turning the daily store off does not remove apps already installed from it.'))
		]);
	},

	handleSaveApply: null,
	handleSave: null,
	handleReset: null
});

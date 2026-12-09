'use strict';
'require view';
'require form';
'require fs';
'require poll';

// Suncomm O2 Pro: Network -> Speed tuning. Settings live in /etc/config/suncomm-tune and are applied by
// /etc/init.d/suncomm-tune (runtime only, re-applied at boot and when the modem link comes up).

var last = null;

function readStatus() {
	return Promise.all([
		fs.read('/sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq').catch(function() { return ''; }),
		fs.read('/sys/class/thermal/thermal_zone0/temp').catch(function() { return ''; }),
		fs.read('/proc/stat').catch(function() { return ''; })
	]).then(function(r) {
		var mhz = Math.round(parseInt(r[0]) / 1000), temp = Math.round(parseInt(r[1]) / 1000);
		var cores = [], now = {};
		r[2].split('\n').forEach(function(l) {
			var m = l.match(/^cpu(\d+) (.*)$/);
			if (!m) return;
			var v = m[2].trim().split(/\s+/).map(Number);
			var total = v.slice(0, 8).reduce(function(a, b) { return a + b; }, 0), idle = v[3] + v[4];
			now[m[1]] = [total, idle];
			if (last && last[m[1]]) {
				var dt = total - last[m[1]][0], di = idle - last[m[1]][1];
				cores.push('core ' + m[1] + ': ' + (dt > 0 ? Math.round(100 * (dt - di) / dt) : 0) + '% busy');
			}
		});
		last = now;
		return (isNaN(mhz) ? '' : 'CPU ' + mhz + ' MHz') + (isNaN(temp) ? '' : ' · ' + temp + ' °C') +
			(cores.length ? ' · ' + cores.join(', ') : '');
	});
}

return view.extend({
	render: function() {
		var m, s, o;
		m = new form.Map('suncomm-tune', _('Speed tuning'),
			_('Settings for the 5G download path. Defaults are the best results from the 2026-12-07 tests. ' +
			  'Keep "Software flow offloading" (Network → Firewall) and "Packet steering" (Network → Interfaces → Global) OFF: ' +
			  'they take traffic away from the NSS network processor.'));

		s = m.section(form.NamedSection, 'main', 'tune', _('Status'));
		o = s.option(form.DummyValue, '_status', _('Now'));
		o.rawhtml = true;
		o.cfgvalue = function() { return '<span id="suncomm-tune-status">…</span>'; };

		s = m.section(form.NamedSection, 'main', 'tune', _('Settings'));
		o = s.option(form.ListValue, 'cpu', _('CPU speed'),
			_('Fixed 1296 MHz gave about +20 Mbit/s on a phone; the chip stayed at or below 77 °C in the tests (thermal limit 100 °C).'));
		o.value('performance', _('Fixed 1296 MHz (fastest; above the rated 1008 MHz)'));
		o.value('schedutil', _('Automatic (1008–1296 MHz)'));
		o.value('stock', _('Capped at 1008 MHz (like the Suncomm firmware)'));
		o.default = 'schedutil';

		o = s.option(form.Flag, 'balance', _('Core balancing'),
			_('Modem receive work on core 1, the rest on core 0.'));
		o.default = '1';

		o = s.option(form.Flag, 'gro', _('Packet bundling (GRO) on the modem link'),
			_('Leave OFF with NSS: bundled packets bypass the NSS chip and load the main cores.'));
		o.default = '0';

		poll.add(function() {
			return readStatus().then(function(t) {
				var e = document.getElementById('suncomm-tune-status');
				if (e) e.textContent = t || '-';
			});
		}, 3);

		// Save & Apply: the procd reload trigger of /etc/init.d/suncomm-tune applies the new settings
		return m.render();
	}
});

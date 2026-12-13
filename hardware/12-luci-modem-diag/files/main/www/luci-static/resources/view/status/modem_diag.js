'use strict';
'require view';
'require rpc';

var callInfo = rpc.declare({
	object: 'modem-diag',
	method: 'info',
	expect: { '': {} }
});

var callExec = rpc.declare({
	object: 'modem-diag',
	method: 'exec',
	params: ['cmd'],
	expect: { '': {} }
});

return view.extend({
	load: function() {
		return callInfo().catch(function(err) {
			return { error: err.message || String(err) };
		});
	},

	render: function(info) {
		/* ---- info table ----------------------------------------- */
		var rows = info.error
			? [[ _('Error'), info.error ]]
			: [
				[ _('Manufacturer'), info.manufacturer || '—' ],
				[ _('Model'),        info.model        || '—' ],
				[ _('Revision'),     info.revision     || '—' ],
				[ _('Serial'),       info.serial       || '—', true ],
				[ _('AT Port'),      info.port         || '—' ],
			];

        /* Luhn check for 15-digit IMEI */
        function isValid15Digit(s) {
            if (!/^\d{15}$/.test(s)) return false;
            var sum = 0;
            for (var i = 0; i < 15; i++) {
                var d = parseInt(s.charAt(i), 10);
                if (i % 2 === 1) { d *= 2; if (d > 9) d -= 9; }
                sum += d;
            }
            return (sum % 10) === 0;
        }

        /* small "Copy" button next to a value */
        function copyButton(getText) {
            var b = E('button', {
                'class': 'cbi-button',
                'style': 'margin-left:8px;',
                'click': function(ev) {
                    ev.preventDefault();
                    var text = (typeof getText === 'function') ? getText() : getText;
                    var done = function() {
                        b.textContent = _('Copied');
                        window.setTimeout(function() { b.textContent = _('Copy'); }, 1500);
                    };
                    if (navigator.clipboard && window.isSecureContext)
                        navigator.clipboard.writeText(text).then(done);
                    else {
                        var t = E('textarea', { 'style': 'position:fixed;opacity:0;' }, [ text ]);
                        document.body.appendChild(t); t.select();
                        try { document.execCommand('copy'); done(); } catch (e) {}
                        document.body.removeChild(t);
                    }
                }
            }, [ _('Copy') ]);
            return b;
        }

        /* inline editable field + Save button + inline status message */
        function serialControls(currentVal) {
            var inp = E('input', {
                'type': 'text',
                'class': 'cbi-input-text',
                'maxlength': '15',
                'style': 'width:170px;font-family:monospace;',
                'placeholder': currentVal,
                'value': currentVal
            });
            var statusMsg = E('span', {
                'style': 'margin-left:10px;font-size:0.9em;font-weight:500;'
            });
            function setStatus(text, isError) {
                statusMsg.style.color = isError ? '#c9190b' : '#2e7d32';
                statusMsg.textContent = text;
            }

            var saveBtn = E('button', {
                'class': 'cbi-button cbi-button-apply',
                'style': 'margin-left:8px;',
                'click': function(ev) {
                    ev.preventDefault();
                    setStatus('', false);
                    var val = (inp.value || '').trim();

                    if (!isValid15Digit(val)) {
                        setStatus(_('Invalid 15-digit number (Luhn check failed)'), true);
                        inp.focus();
                        return;
                    }
                    if (!window.confirm(_('Write new identifier and reboot the modem? The 5G connection will drop for ~60 seconds.')))
                        return;

                    saveBtn.disabled = true;
                    saveBtn.textContent = _('Saving...');
                    callExec('AT+EGMR=1,7,"' + val + '"').then(function(res) {
                        if (res.error || !/\bOK\b/.test(res.output || '')) {
                            setStatus(_('Failed: ') + (res.error || (res.output || '').trim() || 'Unknown error'), true);
                            saveBtn.disabled = false;
                            saveBtn.textContent = _('Save');
                            return;
                        }
                        inp.placeholder = val;
                        saveBtn.textContent = _('Rebooting...');
                        return callExec('AT+CFUN=1,1');
                    }).then(function(r2) {
                        if (r2) {
                            setStatus(r2.output || _('Saved — modem rebooting (~60s)'), false);
                            saveBtn.disabled = false;
                            saveBtn.textContent = _('Save');
                            window.setTimeout(function() { setStatus('', false); }, 10000);
                        }
                    }).catch(function(err) {
                        setStatus(_('RPC error: ') + (err.message || String(err)), true);
                        saveBtn.disabled = false;
                        saveBtn.textContent = _('Save');
                    });
                }
            }, [ _('Save') ]);

            return [ inp, saveBtn, copyButton(function() { return inp.value || currentVal; }), statusMsg ];
        }

        var infoTable = E('table', { 'class': 'table' },
            rows.map(function(r) {
                var cellContent = r[2] ? serialControls(r[1]) : [ r[1] ];
                return E('tr', { 'class': 'tr' }, [
                    E('td', { 'class': 'td left', 'style': 'width:160px;font-weight:bold' }, [ r[0] ]),
                    E('td', { 'class': 'td left' }, cellContent),
                ]);
            })
        );

		/* ---- output box ----------------------------------------- */
		var output = E('textarea', {
			'style': 'width:100%;height:220px;font-family:monospace;font-size:0.85em;resize:vertical;',
			'readonly': true,
			'wrap': 'off',
		});

		/* ---- input + send --------------------------------------- */
		var input = E('input', {
			'type': 'text',
			'style': 'flex:1;font-family:monospace;',
			'placeholder': _('AT command…'),
		});
		var sendBtn = E('button', {
			'class': 'cbi-button cbi-button-action',
			'style': 'margin-left:6px;',
		}, [ _('Send') ]);

		function doSend() {
			var cmd = input.value.trim();
			if (!cmd || sendBtn.disabled) return;
			if (/^AT\+CFUN=1,1$/i.test(cmd) &&
			    !confirm(_('Reset the modem? The 5G link drops for about a minute.')))
				return;
			sendBtn.disabled = true;
			output.value += '> ' + cmd + '\n';
			input.value = '';

			callExec(cmd).then(function(res) {
				if (res.error)
					output.value += _('Error') + ': ' + res.error + '\n';
				else
					output.value += (res.output || '') + '\n---\n';
			}).catch(function(err) {
				output.value += 'RPC error: ' + (err.message || err) + '\n';
			}).then(function() {
				sendBtn.disabled = false;
				output.scrollTop = output.scrollHeight;
				input.focus();
			});
		}

		sendBtn.addEventListener('click', doSend);
		input.addEventListener('keydown', function(e) {
			if (e.key === 'Enter') doSend();
		});

		/* ---- preset buttons ------------------------------------- */
		var PRESETS = [
			'ATI',
			'AT+CGMI', 'AT+CGMM', 'AT+CGMR', 'AT+CGSN',
			'AT+CSQ',  'AT+CREG?', 'AT+CGREG?', 'AT+CEREG?',
			'AT+COPS?', 'AT+QNWINFO', 'AT+QCAINFO', 'AT+QRSRP',
			'AT+CFUN?', 'AT+CFUN=1,1',
		];
		var presetRow = E('div', { 'style': 'margin-bottom:8px;' },
			PRESETS.map(function(p) {
				return E('button', {
					'class': 'cbi-button cbi-button-neutral',
					'style': 'margin:2px;font-size:0.8em;font-family:monospace;',
					'click': function() { input.value = p; input.focus(); },
				}, [ p ]);
			})
		);

		/* ---- assemble page -------------------------------------- */
		return E('div', { 'class': 'cbi-section' }, [
			E('h2', {}, [ _('Modem Diagnostic') ]),

			E('h3', {}, [ _('Modem Info') ]),
			infoTable,

			E('h3', { 'style': 'margin-top:18px;' }, [ _('AT Console') ]),
			presetRow,
			E('div', { 'style': 'display:flex;align-items:center;' }, [ input, sendBtn ]),
			E('div', { 'style': 'margin-top:6px;' }, [ output ]),
		]);
	},

	handleSave:      null,
	handleSaveApply: null,
	handleReset:     null,
});

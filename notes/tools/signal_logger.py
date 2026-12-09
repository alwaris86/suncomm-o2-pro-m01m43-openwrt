#!/usr/bin/env python3
"""Long-term 5G signal + temperature logger (read-only), runs on the PC.

Every INTERVAL seconds it opens one short SSH session (via suncomm_run.py) and reads:
AT+QENG="servingcell" (RAT, PCI, ARFCN, band, RSRP, RSRQ, SINR), AT+QTEMP max modem temp,
router thermal zones, load, rmnet RX/TX bytes. Appends one CSV row to recon/signal_log/signal_YYYYMMDD.csv.
No writes on the router. Stops after HOURS. Usage: python signal_logger.py [interval_s=600] [hours=24]
"""
import csv, datetime, os, subprocess, sys, time

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
INTERVAL = int(sys.argv[1]) if len(sys.argv) > 1 else 600
HOURS = float(sys.argv[2]) if len(sys.argv) > 2 else 24
OUT = os.path.join(ROOT, 'recon', 'signal_log')
os.makedirs(OUT, exist_ok=True)

CMD = (
    'at(){ dd if=/dev/ttyUSB2 bs=1 count=4096 iflag=nonblock >/dev/null 2>&1; '
    'echo -e "$1\\r" | microcom -t 2500 /dev/ttyUSB2 2>/dev/null | tr -d "\\r"; }; '
    'echo "ENG $(at \'AT+QENG="servingcell"\' | grep "+QENG")"; '
    'echo "TMP $(at AT+QTEMP | grep -o \'"[0-9]*"\' | tr -d \'"\' | sort -n | tail -1)"; '
    'echo "THZ $(cat /sys/class/thermal/thermal_zone*/temp | sort -n | tail -1)"; '
    'echo "LOAD $(cut -d" " -f1 /proc/loadavg)"; '
    'echo "NET $(awk \'/rmnet_mhi0.1:/{print $2, $10}\' /proc/net/dev)"'
)
FIELDS = ['time', 'state', 'rat', 'pci', 'arfcn', 'band', 'rsrp', 'rsrq', 'sinr',
          'modem_temp', 'soc_temp', 'load1', 'rx_bytes', 'tx_bytes', 'error']


def sample():
    row = {k: '' for k in FIELDS}
    row['time'] = datetime.datetime.now().strftime('%Y-%m-%d %H:%M:%S')
    try:
        r = subprocess.run([sys.executable, os.path.join(ROOT, 'suncomm_run.py'), '--timeout', '40', CMD],
                           capture_output=True, text=True, timeout=90, cwd=ROOT)
        for line in r.stdout.splitlines():
            tag, _, val = line.partition(' ')
            if line.startswith('+QENG:'):
                # (the modem echoes the command on the ENG line; the answer is its own line)
                # +QENG: "servingcell","NOCONN","NR5G-SA","TDD",MCC,MNC,cellID,PCI,TAC,ARFCN,band,NR_DL_bw,RSRP,RSRQ,SINR,...
                f = [x.strip('" ') for x in line.split(':', 1)[1].split(',')]
                row.update(state=f[1], rat=f[2])
                if f[2] == 'NR5G-SA' and len(f) >= 15:
                    row.update(pci=f[7], arfcn=f[9], band=f[10], rsrp=f[12], rsrq=f[13], sinr=f[14])
            elif tag == 'TMP':
                row['modem_temp'] = val.strip()
            elif tag == 'THZ':
                row['soc_temp'] = val.strip()
            elif tag == 'LOAD':
                row['load1'] = val.strip()
            elif tag == 'NET' and val.strip():
                row['rx_bytes'], row['tx_bytes'] = val.split()[:2]
        if r.returncode and not row['rat']:
            row['error'] = (r.stderr or r.stdout).strip().splitlines()[-1][:120] if (r.stderr or r.stdout) else f'rc={r.returncode}'
    except Exception as e:  # keep logging even if one sample fails
        row['error'] = repr(e)[:120]
    return row


end = time.time() + HOURS * 3600
while time.time() < end:
    row = sample()
    path = os.path.join(OUT, f'signal_{row["time"][:10].replace("-", "")}.csv')
    new = not os.path.exists(path)
    with open(path, 'a', newline='') as fh:
        w = csv.DictWriter(fh, FIELDS)
        if new:
            w.writeheader()
        w.writerow(row)
    print(row['time'], row['band'], row['arfcn'], row['rsrp'], row['sinr'], row['soc_temp'], row['error'], flush=True)
    time.sleep(max(5, INTERVAL - 30))

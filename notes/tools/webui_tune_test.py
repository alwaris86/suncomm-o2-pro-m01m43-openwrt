"""Check (a) 2026-12-08: test the LuCI "Speed tuning" page the way a browser uses it.

Runs on the PC while the router is in an OpenWrt test session (LAN/Wi-Fi):
  1. web login (/cgi-bin/luci, form post) -> session cookie
  2. the page itself (/cgi-bin/luci/admin/network/suncomm-tune) and its view file (tune.js) load
  3. the status reads the page polls (fs read of CPU clock, temperature, /proc/stat) work with that session
  4. Save & Apply for each setting exactly like LuCI: ubus uci set -> uci apply (rollback) -> uci confirm,
     then the real effect is read back over SSH (governor, max clock, RPS, GRO, syslog line)
  5. back to the defaults (Automatic, balancing on, GRO off)
Usage: python notes/tools/webui_tune_test.py <out.txt>
"""
import http.cookiejar, json, os, re, ssl, subprocess, sys, time, urllib.parse, urllib.request

HOST = "https://192.168.100.1"   # the image has luci-ssl: plain http answers 307 -> https (self-signed certificate)
OUT = open(sys.argv[1], "w", encoding="utf-8")
PASSWD = os.environ.get("SUNCOMM_PASS", "")
fails = 0


def log(s):
    line = time.strftime("%H:%M:%S ") + s
    print(line); OUT.write(line + "\n"); OUT.flush()


def check(name, ok, detail=""):
    global fails
    if not ok:
        fails += 1
    log(("PASS " if ok else "FAIL ") + name + (" | " + detail if detail else ""))


cj = http.cookiejar.CookieJar()


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *a, **k):
        return None


CTX = ssl.create_default_context(); CTX.check_hostname = False; CTX.verify_mode = ssl.CERT_NONE   # router's own self-signed cert, LAN only
op = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(cj), urllib.request.HTTPSHandler(context=CTX), NoRedirect)


def http(path, data=None, ctype=None):
    req = urllib.request.Request(HOST + path, data=data)
    if ctype:
        req.add_header("Content-Type", ctype)
    try:
        r = op.open(req, timeout=20)
        return r.status, r.read().decode("utf-8", "replace")
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode("utf-8", "replace")


def ubus(sid, obj, method, args):
    body = json.dumps({"jsonrpc": "2.0", "id": 1, "method": "call", "params": [sid, obj, method, args]}).encode()
    st, txt = http("/ubus", body, "application/json")
    try:
        res = json.loads(txt).get("result", [None])
    except ValueError:
        res = [None]
    return res


def ssh(cmd):
    env = dict(os.environ, SUNCOMM_VIA="lan")
    p = subprocess.run([sys.executable, "suncomm_run.py", "--timeout", "30", cmd], capture_output=True, text=True, env=env)
    return p.stdout.replace("\r", "").strip()


STATE = ("g=$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor) m=$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_max_freq) "
         "g1=$(cat /sys/devices/system/cpu/cpu1/cpufreq/scaling_governor) m1=$(cat /sys/devices/system/cpu/cpu1/cpufreq/scaling_max_freq) "
         "rps=$(cat /sys/class/net/wwan0/queues/rx-0/rps_cpus) gro=$(ethtool -k wwan0 2>/dev/null | awk '/generic-receive-offload/{print $2}'); "
         "echo $g $m $g1 $m1 rps=$rps gro=$gro; logread -e suncomm-tune | tail -1 | sed 's/.*suncomm-tune[^:]*: //'")


# 1. login
st, _ = http("/cgi-bin/luci/", urllib.parse.urlencode({"luci_username": "root", "luci_password": PASSWD}).encode(),
             "application/x-www-form-urlencoded")
sid = next((c.value for c in cj if c.name.startswith("sysauth")), "")
check("web login", st in (200, 302) and len(sid) == 32, "HTTP %s, session %s" % (st, "yes" if sid else "no"))
if not sid:
    log("RESULT: FAIL (no login)"); sys.exit(1)

# 2. page + view file + menu entry
st, txt = http("/cgi-bin/luci/admin/network/suncomm-tune")
check("page /admin/network/suncomm-tune loads", st == 200 and "suncomm/tune" in txt, "HTTP %s" % st)
st, txt = http("/luci-static/resources/view/suncomm/tune.js")
check("view file tune.js", st == 200 and "Speed tuning" in txt, "HTTP %s, %d bytes" % (st, len(txt)))
m = ssh("grep -o '\"title\": *\"[^\"]*\"' /usr/share/luci/menu.d/luci-app-suncomm-tune.json; ls /usr/share/rpcd/acl.d/luci-app-suncomm-tune.json")
check("menu entry + access rules installed", "Speed tuning" in m and "acl.d" in m, m.replace("\n", " | "))

# 3. status reads (what the page polls every 3 s)
for f in ("/sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq", "/sys/class/thermal/thermal_zone0/temp", "/proc/stat"):
    r = ubus(sid, "file", "read", {"path": f})
    ok = r[0] == 0 and len(r) > 1 and r[1].get("data", "") != ""
    check("status read " + f, ok, (r[1]["data"].split("\n")[0][:40] if ok else str(r)[:80]))
r = ubus(sid, "uci", "get", {"config": "suncomm-tune", "section": "main"})
check("settings read (uci get)", r[0] == 0, str(r[1].get("values", {}) if len(r) > 1 else r)[:120])

# 4. Save & Apply per setting
CASES = [
    ("CPU = Fixed 1296 (performance)", {"cpu": "performance"}, lambda s: s.startswith("performance 1296000 performance 1296000")),
    ("CPU = Capped at 1008 (stock)", {"cpu": "stock"}, lambda s: s.startswith("schedutil 1008000 schedutil 1008000")),
    ("CPU = Automatic (schedutil)", {"cpu": "schedutil"}, lambda s: s.startswith("schedutil 1296000 schedutil 1296000")),
    ("Core balancing OFF", {"balance": "0"}, lambda s: re.search(r"rps=0+ ", s) is not None),
    ("Core balancing ON", {"balance": "1"}, lambda s: re.search(r"rps=0*1 ", s) is not None),
    ("GRO ON", {"gro": "1"}, lambda s: "gro=on" in s),
    ("GRO OFF (default)", {"gro": "0"}, lambda s: "gro=off" in s),
]
log("before: " + ssh(STATE).replace("\n", " | "))
for name, vals, good in CASES:
    r1 = ubus(sid, "uci", "set", {"config": "suncomm-tune", "section": "main", "values": vals})
    r2 = ubus(sid, "uci", "apply", {"rollback": True, "timeout": 30})
    time.sleep(3)
    r3 = ubus(sid, "uci", "confirm", {})
    time.sleep(4)
    s = ssh(STATE)
    check("Save&Apply " + name, r1[0] == 0 and r2[0] == 0 and good(s), "set/apply/confirm rc %s/%s/%s -> %s" % (r1[0], r2[0], r3[0], s.replace("\n", " | ")))

# 5. defaults stay saved
s = ssh("uci -q show suncomm-tune.main | tr '\\n' ' '")
check("saved defaults (cpu schedutil, balance 1, gro 0)", "cpu='schedutil'" in s and "balance='1'" in s and "gro='0'" in s, s)
log("RESULT: %s (%d failed)" % ("PASS" if fails == 0 else "FAIL", fails))

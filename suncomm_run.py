#!/usr/bin/env python3
"""
Run ONE shell command on the Suncomm router over SSH and print the output.
Built for Claude Code: non-interactive, uses suncomm_settings.json.

Usage:
  python suncomm_run.py "cat /proc/mtd"
  python suncomm_run.py --via zt "uptime"              # use ZeroTier IP instead of WiFi IP
  python suncomm_run.py --out fdt.dtb "cat /sys/firmware/fdt"   # save raw/binary output to a file
  python suncomm_run.py --timeout 300 "logread"
  python suncomm_run.py --stream --timeout 900 "<long loop>" > log.txt   # output saved as it arrives
  python suncomm_run.py --allow-write "<command>"      # ONLY after the owner approves that exact command

Safety: commands that can change flash, boot settings or config are BLOCKED
unless --allow-write is given.
"""
import sys, os, re, subprocess

try:
    import paramiko
except ImportError:
    subprocess.check_call([sys.executable, "-m", "pip", "install", "--user", "-q", "paramiko<4"])
    import paramiko

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import suncomm_config

BLOCKED = [
    r"\bmtd\s+(write|erase|unlock|refresh|jffs2write)", r"\bflash_erase", r"\bflashcp", r"\bnandwrite",
    r"\bubiformat", r"\bubiupdatevol", r"\bubirmvol", r"\bubimkvol", r"\bubirsvol", r"\bubiattach", r"\bubidetach",
    r"\bdd\b[^|;&]*\bof=", r"\bsysupgrade", r"\bfw_setenv", r"\bfirstboot", r"\bjffs2reset", r"\bmkfs",
    r"\breboot\b", r"\bpoweroff\b", r"\bhalt\b", r"\buci\s+(set|delete|commit|add|rename|revert|import)",
    r"\brm\s+-?r?f?\s*/(etc|lib|usr|bin|sbin|overlay|rom)\b", r"\bkillall\b", r"/etc/init\.d/\S+\s+(stop|restart|disable)",
    r">\s*/dev/mtd", r">\s*/etc/", r"\bwifi\s+(down|up)\b", r"\bifdown\b", r"\bifup\b", r"\bopkg\s+(install|remove|upgrade)",
    r"\bpasswd\b", r"\bchmod\b|\bchown\b",
]


def main():
    a = sys.argv[1:]
    if not a or a[0] in ("-h", "--help"):
        print(__doc__); sys.exit(0)
    allow = via_zt = stream = False; out = None; timeout = 120
    while a and a[0].startswith("--"):
        o = a.pop(0)
        if o == "--allow-write": allow = True
        elif o == "--stream": stream = True
        elif o == "--via": via_zt = a.pop(0).lower() in ("zt", "zerotier")
        elif o == "--out": out = a.pop(0)
        elif o == "--timeout": timeout = int(a.pop(0))
    cmd = " ".join(a)

    if not allow:
        for pat in BLOCKED:
            if re.search(pat, cmd):
                print(f"[BLOCKED] This command can change the router: matched '{pat}'.\n"
                      f"Explain it to the owner; rerun with --allow-write only after she approves it.")
                sys.exit(2)

    cfg = suncomm_config.get()
    if not cfg.get("PASS"):
        print("[ERROR] No password saved. Ask the owner to run setup_settings.bat first."); sys.exit(3)
    host = cfg["ROUTER_ZT"] if via_zt else cfg["ROUTER_WIFI"]

    c = paramiko.SSHClient()
    c.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    # retry: the router drops new connections above 25/s (SYN-flood rule), e.g. during scans
    for attempt in range(1, 4):
        try:
            c.connect(host, port=int(cfg.get("PORT", 22)), username=cfg["USER"], password=cfg["PASS"],
                      timeout=15, allow_agent=False, look_for_keys=False)
            break
        except Exception as e:
            if attempt == 3:
                print(f"[ERROR] Cannot connect to {host} after 3 attempts: {e}\n"
                      f"Check the PC is on the router WiFi (ping {cfg['ROUTER_WIFI']})."); sys.exit(4)
            import time; time.sleep(3)

    ch = c.get_transport().open_session()
    ch.settimeout(timeout)
    ch.exec_command(cmd)
    if out:
        n = 0
        with open(out, "wb") as f:
            while True:
                d = ch.recv(65536)
                if not d: break
                f.write(d); n += len(d)
        err = ch.recv_stderr(65536).decode("utf-8", "replace")
        print(f"[OK] {n} bytes saved to {out}" + (f"\nstderr: {err}" if err else ""))
    elif stream:
        # write each chunk as it arrives, so a long job can be stopped without losing data
        while True:
            try:
                d = ch.recv(65536)
            except Exception:
                if not ch.exit_status_ready():
                    sys.stdout.write(f"\n[TIMEOUT] no output for {timeout} s; stopping (data so far is saved)\n")
                    sys.stdout.flush(); c.close(); sys.exit(5)
                break
            if not d: break
            sys.stdout.buffer.write(d); sys.stdout.flush()
        sys.stdout.buffer.write(ch.recv_stderr(1 << 20)); sys.stdout.flush()
    else:
        buf = b""
        while True:
            d = ch.recv(65536)
            if not d: break
            buf += d
        buf += ch.recv_stderr(1 << 20)
        sys.stdout.buffer.write(buf); sys.stdout.flush()
    rc = ch.recv_exit_status()
    c.close()
    sys.exit(rc)


if __name__ == "__main__":
    main()

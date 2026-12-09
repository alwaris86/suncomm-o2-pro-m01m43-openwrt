"""PC-side load test for the T21 freeze hunt (owner 2026-12-06: automatic test loop).

This PC is a real Wi-Fi client of the router, so its traffic goes through the same forwarding path
as a phone. The script keeps running when the internet is down: it only writes local files.

  python notes/tools/pc_loadtest.py --minutes 12 --streams 8 --out recon/loadtest_<name>

Writes:
  timeline.csv  one line per second: time, Mbit/s downloaded, ping 1.1.1.1 ms (or -), web check ok/fail
  events.txt    start/stop, outages (begin, end, length), summary
"""
import argparse, os, subprocess, threading, time, urllib.request, ssl

# Several sources: DR13 (2026-12-06) Cloudflare refused us (HTTP 403) after ~3.5 min of 8 streams, so the
# load silently dropped to 0 while the router was fine. Now: rotate sources, pause a refusing source 120 s,
# count every error. Checked 2026-12-06: tele2/linode/leaseweb unreachable, speed.hetzner.de gone.
URLS = ["https://download.microsoft.com/download/2/0/E/20E90413-712F-438C-988E-FDAA79A8AC3D/dotnetfx35.exe",  # 243 MB, CDN
        "https://speed.cloudflare.com/__down?bytes=50000000",   # max 50 MB per request (100 MB = 403)
        "https://proof.ovh.net/files/100Mb.dat"]
UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64)"   # Cloudflare refuses unknown agents
WEB = "http://connectivitycheck.gstatic.com/generate_204"   # small page = "websites open"

lock = threading.Lock(); got = 0; sent = 0; stop = False
errors = {}            # "source: error" -> count
paused = {}            # url -> time until which it is skipped


def downloader(i):
    global got
    ctx = ssl.create_default_context()
    k = i
    while not stop:
        url = URLS[k % len(URLS)]; k += 1
        if paused.get(url, 0) > time.time():
            time.sleep(0.2); continue
        try:
            r = urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": UA}), timeout=10, context=ctx)
            while not stop:
                b = r.read(65536)
                if not b:
                    break
                with lock:
                    got += len(b)
        except Exception as e:
            code = getattr(e, "code", None)
            key = url.split("/")[2] + ": " + (f"HTTP {code}" if code else type(e).__name__)
            with lock:
                errors[key] = errors.get(key, 0) + 1
            if code in (403, 429):
                paused[url] = time.time() + 120
            time.sleep(1)


def uploader(i):
    """POST 10 MB blocks to Cloudflare's speed-test upload endpoint (counts bytes as they are sent)."""
    global sent
    import http.client
    blk = os.urandom(10_000_000)
    while not stop:
        try:
            c = http.client.HTTPSConnection("speed.cloudflare.com", timeout=15)
            c.putrequest("POST", "/__up"); c.putheader("User-Agent", UA); c.putheader("Content-Length", str(len(blk)))
            c.putheader("Content-Type", "application/octet-stream"); c.endheaders()
            for o in range(0, len(blk), 65536):
                if stop:
                    break
                c.send(blk[o:o + 65536])
                with lock:
                    sent += min(65536, len(blk) - o)
            c.getresponse().read(); c.close()
        except Exception as e:
            key = "upload: " + (f"HTTP {getattr(e, 'code', '')}" if getattr(e, "code", None) else type(e).__name__)
            with lock:
                errors[key] = errors.get(key, 0) + 1
            time.sleep(1)


def ping_ms():
    try:
        o = subprocess.run(["ping", "-n", "1", "-w", "1000", "1.1.1.1"], capture_output=True, text=True, timeout=3).stdout
        for part in o.replace("=", " ").replace("<", " ").split():
            if part.endswith("ms") and part[:-2].isdigit():
                return int(part[:-2])
    except Exception:
        pass
    return None


def web_ok():
    try:
        return urllib.request.urlopen(WEB, timeout=4).status == 204
    except Exception:
        return False


def main():
    global stop, got, sent
    ap = argparse.ArgumentParser()
    ap.add_argument("--minutes", type=float, default=12)
    ap.add_argument("--streams", type=int, default=8)
    ap.add_argument("--up", type=int, default=0, help="upload streams (Cloudflare)")
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    ev = open(os.path.join(a.out, "events.txt"), "a", buffering=1)
    tl = open(os.path.join(a.out, "timeline.csv"), "a", buffering=1)
    log = lambda s: ev.write(time.strftime("%H:%M:%S ") + s + "\n")
    log(f"start: {a.streams} download + {a.up} upload streams, {a.minutes} min")
    tl.write("time,mbit_s,ping_ms,web,up_mbit_s\n")
    for i in range(a.streams):
        threading.Thread(target=downloader, args=(i,), daemon=True).start()
    for i in range(a.up):
        threading.Thread(target=uploader, args=(i,), daemon=True).start()
    end = time.time() + a.minutes * 60
    down_since = None; outages = []; peak = 0; total = 0; n = 0; last_web = True; tick = 0
    last = time.time()   # rate = bytes since the previous sample / real time since it (bug before 2026-12-06 22:00: divided by the ping time only, ~2x too high)
    while time.time() < end:
        t0 = time.time()
        p = ping_ms()
        if tick % 5 == 0:
            last_web = web_ok()
        tick += 1
        with lock:
            b = got; got = 0; ub = sent; sent = 0
        now = time.time(); el = max(now - last, 0.2); last = now
        mbit = b * 8 / 1e6 / el
        peak = max(peak, mbit); total += mbit; n += 1
        tl.write(f"{time.strftime('%H:%M:%S')},{mbit:.1f},{p if p is not None else '-'},{'ok' if last_web else 'fail'},{ub * 8 / 1e6 / el:.1f}\n")
        bad = p is None and not last_web
        if bad and down_since is None:
            down_since = time.time(); log(f"OUTAGE begins (rate before: {mbit:.0f} Mbit/s)")
        elif not bad and down_since is not None:
            d = time.time() - down_since; outages.append(d); down_since = None; log(f"OUTAGE ends after {d:.0f} s")
        if tick % 60 == 0 and errors:
            with lock:
                log("errors so far: " + ", ".join(f"{k} x{v}" for k, v in sorted(errors.items())))
        time.sleep(max(0, 1 - (time.time() - t0)))
    stop = True
    if down_since is not None:
        d = time.time() - down_since; outages.append(d); log(f"OUTAGE still running at the end ({d:.0f} s)")
    log(f"SUMMARY avg {total / max(n, 1):.0f} Mbit/s, peak {peak:.0f} Mbit/s, outages {len(outages)}"
        + (f" (longest {max(outages):.0f} s)" if outages else "")
        + (", download errors: " + ", ".join(f"{k} x{v}" for k, v in sorted(errors.items())) if errors else ""))


if __name__ == "__main__":
    main()

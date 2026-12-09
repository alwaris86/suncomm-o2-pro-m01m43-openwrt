#!/usr/bin/env python3
"""Copy a local file to the router's RAM (/tmp only) over SSH and verify it with sha256.

Usage: python notes/tools/router_put.py LOCAL_FILE /tmp/tools/NAME [--exec]
  --exec   make the uploaded file executable (chmod 755)
  --untar  LOCAL_FILE is a .tar.gz: stream it into tar and unpack into the /tmp/... folder given

Safety: the destination must be under /tmp/ (tmpfs = RAM). Nothing is written to flash, and
everything disappears when the router restarts.
"""
import hashlib, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", ".."))
import paramiko  # noqa: E402
import suncomm_config  # noqa: E402


def main():
    a = sys.argv[1:]
    if len(a) < 2:
        print(__doc__); sys.exit(1)
    local, remote = a[0], a[1]; make_exec = "--exec" in a; untar = "--untar" in a
    if not remote.startswith("/tmp/") or ".." in remote:
        print("[REFUSED] destination must be under /tmp/ (RAM only)"); sys.exit(2)
    data = open(local, "rb").read(); want = hashlib.sha256(data).hexdigest()
    cfg = suncomm_config.get()
    c = paramiko.SSHClient(); c.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    c.connect(cfg["ROUTER_WIFI"], port=int(cfg.get("PORT", 22)), username=cfg["USER"], password=cfg["PASS"],
              timeout=15, allow_agent=False, look_for_keys=False)
    if untar:
        # stream a .tar.gz straight into tar in the destination folder (no copy of the archive kept in RAM)
        ch = c.get_transport().open_session()
        ch.exec_command(f"mkdir -p '{remote}' && /tmp/tools/busybox tar -xzf - -C '{remote}' && echo files=$(find '{remote}' -type f | wc -l)")
        ch.sendall(data); ch.shutdown_write(); out = b""
        while True:
            d = ch.recv(4096)
            if not d: break
            out += d
        rc = ch.recv_exit_status(); c.close()
        print(f"[{'OK' if rc == 0 else 'ERROR'}] {local} (sha256 {want}) unpacked into {remote}: {out.decode().strip()}")
        sys.exit(0 if rc == 0 else 3)
    d = os.path.dirname(remote)
    ch = c.get_transport().open_session()
    ch.exec_command(f"mkdir -p '{d}' && cat > '{remote}'")
    ch.sendall(data); ch.shutdown_write(); rc = ch.recv_exit_status()
    if rc != 0:
        print(f"[ERROR] upload failed, exit {rc}"); sys.exit(3)
    cmd = (f"chmod 755 '{remote}'; " if make_exec else "") + f"sha256sum '{remote}' 2>/dev/null || md5sum '{remote}'"
    _, out, _ = c.exec_command(cmd); got = out.read().decode().split()[0] if out else ""
    c.close()
    algo = "sha256" if len(got) == 64 else "md5"
    ref = want if algo == "sha256" else hashlib.md5(data).hexdigest()
    print(f"[{'OK' if got == ref else 'MISMATCH'}] {local} -> {remote} ({len(data)} bytes, {algo} {got})")
    sys.exit(0 if got == ref else 4)


if __name__ == "__main__":
    main()

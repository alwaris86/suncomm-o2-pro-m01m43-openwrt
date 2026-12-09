"""Log TFTP requests from the router's U-Boot recovery mode without serving any file.

Every read request is answered with TFTP error 1 "File not found", so U-Boot receives
nothing it could write to flash. Run on the PC that is cabled to a router LAN port,
with the PC's wired address set to 192.168.2.88/24.

    python -I tftp_watch.py            (stop with Ctrl+C)

Log: tftp_watch.log next to this script.
"""
import os
import socket
import struct
import time

LOG = os.path.join(os.path.dirname(os.path.abspath(__file__)), "tftp_watch.log")


def log(msg):
    line = time.strftime("%Y-%m-%d %H:%M:%S ") + msg
    print(line, flush=True)
    with open(LOG, "a", encoding="utf-8") as f:
        f.write(line + "\n")


def main():
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    s.bind(("0.0.0.0", 69))
    log("listening on UDP 69; every request gets 'File not found'")
    while True:
        data, peer = s.recvfrom(2048)
        if len(data) < 4:
            log(f"short packet from {peer}: {data.hex()}")
            continue
        op = struct.unpack(">H", data[:2])[0]
        parts = data[2:].split(b"\0")
        name = parts[0].decode("latin1", "replace") if parts else ""
        mode = parts[1].decode("latin1", "replace") if len(parts) > 1 else ""
        opts = [p.decode("latin1", "replace") for p in parts[2:] if p]
        kind = {1: "READ", 2: "WRITE"}.get(op, f"op{op}")
        log(f"{kind} request from {peer[0]}:{peer[1]} file={name!r} mode={mode!r} options={opts}")
        err = struct.pack(">HH", 5, 1) + b"File not found\0"
        s.sendto(err, peer)


if __name__ == "__main__":
    main()

"""Minimal DIAG probe: wait for the router on :2500, send one DIAG 'version info' request (cmd 0x00),
print any bytes that come back within 8 s. Read-only request; nothing is configured on the modem."""
import socket, sys, time
import crcmod

crc = crcmod.predefined.mkCrcFun("x-25")


def frame(payload: bytes) -> bytes:
    c = crc(payload)
    body = payload + bytes([c & 0xFF, c >> 8])
    out = bytearray()
    for b in body:
        if b in (0x7E, 0x7D):
            out += bytes([0x7D, b ^ 0x20])
        else:
            out.append(b)
    return bytes(out) + b"\x7e"


srv = socket.socket(); srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
srv.bind(("0.0.0.0", 2500)); srv.listen(1); srv.settimeout(60)
print(time.strftime("%T"), "waiting for router on :2500", flush=True)
conn, peer = srv.accept(); print("router connected from", peer, flush=True)
conn.settimeout(0.5)
for name, payload in (("version info (0x00)", b"\x00"), ("extended build id (0x7c)", b"\x7c")):
    conn.sendall(frame(payload)); got = b""; t0 = time.time()
    while time.time() - t0 < 8:
        try:
            d = conn.recv(4096)
            if not d: break
            got += d
        except socket.timeout:
            pass
    print(f"{name}: sent {frame(payload).hex()} -> received {len(got)} bytes: {got[:96].hex()}", flush=True)
    printable = bytes(c for c in got if 32 <= c < 127).decode()
    if printable: print("   text in reply:", printable[:160], flush=True)
conn.close()

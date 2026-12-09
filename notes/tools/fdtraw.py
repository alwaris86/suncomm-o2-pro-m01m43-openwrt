import struct

NUL = bytes([0])


def parse(b):
    """Minimal FDT walker -> nested dict {name: {'props':{}, 'nodes':{}}}"""
    magic, tot, off_st, off_str = struct.unpack(">IIII", b[:16])
    assert magic == 0xd00dfeed
    p = off_st
    stack = []
    root = None

    def s(o):
        e = b.index(NUL, off_str + o)
        return b[off_str + o:e].decode()

    while True:
        tok = struct.unpack(">I", b[p:p + 4])[0]
        p += 4
        if tok == 1:
            e = b.index(NUL, p)
            name = b[p:e].decode()
            p = (e + 4) & ~3
            n = {"name": name, "props": {}, "nodes": {}}
            if stack:
                stack[-1]["nodes"][name] = n
            else:
                root = n
            stack.append(n)
        elif tok == 3:
            ln, no = struct.unpack(">II", b[p:p + 8])
            p += 8
            stack[-1]["props"][s(no)] = b[p:p + ln]
            p = (p + ln + 3) & ~3
        elif tok == 2:
            stack.pop()
        elif tok == 4:
            continue
        elif tok == 9:
            return root, tot


def _is_text(v):
    body = v[:-1]
    first = body.split(NUL)[0]
    return (v[-1:] == NUL and len(first) >= 2 and NUL * 2 not in v
            and all(32 <= c < 127 or c == 0 for c in body))


def txt(v):
    if v and _is_text(v):
        return v.rstrip(NUL).decode().replace("\0", ",")
    if len(v) == 4:
        return hex(struct.unpack(">I", v)[0])
    return v.hex() if len(v) <= 64 else f"<{len(v)} bytes>"

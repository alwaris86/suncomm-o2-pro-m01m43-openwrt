#!/usr/bin/env python3
"""
Suncomm O2 Pro - shared settings for all scripts in this folder.
Settings live in suncomm_settings.json (same folder). Create it once with:
    setup_settings.bat      (or: python suncomm_config.py)
No password is stored in this .py file.
"""
import os, json, getpass

# ONE settings file for every tool (also toolkit/sc_*.py). SUNCOMM_SETTINGS can point to another file.
CONFIG_FILE = os.environ.get("SUNCOMM_SETTINGS") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "suncomm_settings.json")

DEFAULT = {
    "ROUTER_WIFI": "192.168.100.1",
    "ROUTER_ZT":   "",
    "USER":        "root",
    "PASS":        "",
    "PORT":        22,
}


def load():
    cfg = dict(DEFAULT)
    if os.path.exists(CONFIG_FILE):
        try:
            with open(CONFIG_FILE, encoding="utf-8") as f:
                cfg.update(json.load(f))
        except Exception:
            pass
    # Remote work through the Tailscale tunnel (router runs Tailscale in RAM as "suncomm-o2"):
    # set SUNCOMM_VIA=ts (or =auto: use the LAN IP when reachable, else Tailscale) so EVERY tool
    # (suncomm_run.py, router_put.py, ...) talks to the router's Tailscale IP instead of 192.168.100.1.
    via = os.environ.get("SUNCOMM_VIA", "").lower()
    ts_ip = cfg.get("ROUTER_TS", "")   # Tailscale IP of the router: private, set in suncomm_settings.json
    if via in ("ts", "tailscale"):
        cfg["ROUTER_WIFI"] = ts_ip
    elif via == "auto":
        import socket
        try:
            socket.create_connection((cfg["ROUTER_WIFI"], int(cfg.get("PORT", 22))), timeout=3).close()
        except OSError:
            cfg["ROUTER_WIFI"] = ts_ip
    return cfg


def save(cfg):
    with open(CONFIG_FILE, "w", encoding="utf-8") as f:
        json.dump(cfg, f, indent=2)
    print(f"[OK] Settings saved to {CONFIG_FILE}")


def prompt_and_save():
    cfg = load()
    print("\nRouter settings (press Enter to keep the value in brackets)")
    for key, label in (("ROUTER_WIFI", "WiFi/LAN IP"), ("ROUTER_ZT", "ZeroTier IP"), ("USER", "Username")):
        v = input(f"  {label} [{cfg[key]}]: ").strip()
        if v:
            cfg[key] = v
    v = getpass.getpass("  Password (same as WiFi; hidden, Enter = keep): ")
    if v:
        cfg["PASS"] = v
    save(cfg)
    return cfg


def get(ask_if_missing=False):
    cfg = load()
    if os.environ.get("SUNCOMM_PASS"):   # one-off override (e.g. the OpenWrt dress rehearsal), never stored
        cfg["PASS"] = os.environ["SUNCOMM_PASS"]
    if (not os.path.exists(CONFIG_FILE) or not cfg.get("PASS")) and ask_if_missing:
        cfg = prompt_and_save()
    return cfg


if __name__ == "__main__":
    prompt_and_save()

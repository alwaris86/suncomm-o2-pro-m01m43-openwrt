#!/usr/bin/env python3
"""
Suncomm O2 Pro - OpenWrt porting recon + full flash backup (Windows / Linux / Mac)

READ-ONLY: nothing on the router is changed or written to flash.
(The only change: debugfs is mounted in RAM to read GPIO/clock info. A reboot undoes it.)

Menu:
  1. Hardware/software recon  -> recon.txt + device tree + kernel config
  2. Full flash backup         -> every mtd partition + md5 check
  3. Both (recommended)

Output: <this folder>/recon/suncomm_recon_YYYYMMDD_HHMMSS/  and a .zip of that folder
Non-interactive (for Claude Code):  python suncomm_openwrt_recon.py --mode 3
"""
import os, sys, time, json, zipfile, getpass, subprocess, hashlib
from datetime import datetime

# ---------- dependency check ----------
try:
    import paramiko
except ImportError:
    print("[*] Installing paramiko (needed for SSH)...")
    subprocess.check_call([sys.executable, "-m", "pip", "install", "--user", "paramiko<4"])
    import paramiko

# ---------- settings (shared with the other suncomm scripts if present) ----------
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
try:
    import suncomm_config
    cfg = suncomm_config.get(ask_if_missing=sys.stdin.isatty())
    HOST = cfg.get("ROUTER_WIFI", "192.168.100.1")
    USER = cfg.get("USER", "root")
    PASS = cfg.get("PASS", "")
    PORT = int(cfg.get("PORT", 22))
except Exception:
    print("Router settings (press Enter for default)")
    HOST = input("  IP [192.168.100.1]: ").strip() or "192.168.100.1"
    USER = input("  Username [root]: ").strip() or "root"
    PASS = getpass.getpass("  Password (same as WiFi): ")
    PORT = 22

# ---------- recon commands (all read-only) ----------
AT = ('dd if=/dev/ttyUSB2 bs=1 count=4096 iflag=nonblock >/dev/null 2>&1; '
      'echo -e "{c}\\r" | microcom -t 2500 /dev/ttyUSB2 2>/dev/null | tr -d "\\r" | grep -v "^$"')

SECTIONS = {
"01 SYSTEM": [
    "cat /proc/version", "cat /proc/cmdline", "cat /etc/openwrt_release",
    "cat /tmp/sysinfo/board_name /tmp/sysinfo/model", "uname -a", "uptime",
    "cat /proc/cpuinfo", "cat /proc/meminfo", "cat /proc/iomem",
    "cat /proc/interrupts", "cat /proc/devices", "free",
],
"02 DEVICE TREE": [
    "cat /proc/device-tree/model; echo", "cat /proc/device-tree/compatible | tr '\\0' ' '; echo",
    "ls -la /sys/firmware/ 2>&1", "find /proc/device-tree -maxdepth 2 | sort",
    "find /proc/device-tree -name compatible | while read f; do echo \"$f: $(tr '\\0' ' ' < $f)\"; done",
    "find /proc/device-tree -name status | while read f; do echo \"$f: $(cat $f)\"; done",
    "find /proc/device-tree -name '*gpio*' | head -200",
],
"03 FLASH / PARTITIONS": [
    "cat /proc/mtd", "cat /proc/partitions", "ubinfo -a 2>&1",
    "for m in /sys/class/mtd/mtd*; do [ -f $m/name ] && echo \"$(basename $m) $(cat $m/name) type=$(cat $m/type) size=$(cat $m/size) erase=$(cat $m/erasesize) write=$(cat $m/writesize) oob=$(cat $m/oobsize)\"; done",
    "dmesg | grep -iE 'nand|spi|mtd|ubi|qpic|flash|onfi|gigadevice|winbond|micron|toshiba|macronix|esmt|ecc'",
    "mount", "df -h",
],
"04 BOOTLOADER / SECURE BOOT": [
    "which fw_printenv && fw_printenv 2>&1", "cat /etc/fw_env.config 2>&1",
    "strings /dev/mtd10 2>/dev/null | head -80",
    "strings /dev/mtd11 2>/dev/null | grep -iE 'U-Boot|version|ipq|machid|bootm|bootipq|secure|auth|aarch64|arm64|booti' | head -60",
    "strings /dev/mtd0 2>/dev/null | grep -iE 'BOOT\\.|SBL|version|QC_IMAGE' | head -20",
    "hexdump -C /dev/mtd2 2>/dev/null | head -20", "hexdump -C /dev/mtd3 2>/dev/null | head -20",
    "ls -la /sys/sec_upgrade/ 2>&1; cat /sys/sec_upgrade/* 2>&1",
    "find /sys -maxdepth 4 -iname '*qfprom*' 2>/dev/null; find /sys -maxdepth 5 -iname '*authenticate*' 2>/dev/null | while read f; do echo \"$f: $(cat $f 2>&1)\"; done",
    "dmesg | grep -iE 'secure|auth|tz|qsee|scm|psci'",
    "cat /proc/device-tree/chosen/bootargs 2>/dev/null; echo",
    "ls /proc/device-tree/chosen/ 2>&1",
],
"05 GPIO / LEDS / BUTTONS": [
    "mount -t debugfs none /sys/kernel/debug 2>/dev/null; cat /sys/kernel/debug/gpio 2>&1",
    "cat /sys/kernel/debug/pinctrl/*/pinmux-pins 2>/dev/null | grep -v UNCLAIMED | head -120",
    "ls -la /sys/class/leds/ 2>&1",
    "for l in /sys/class/leds/*; do echo \"$l trigger=$(cat $l/trigger 2>/dev/null | grep -o '\\[.*\\]')\"; done",
    "ls -la /sys/class/gpio/ 2>&1", "cat /etc/config/system",
    "find /proc/device-tree -iname '*key*' -o -iname '*button*' -o -iname '*led*' | head -60",
    "cat /proc/bus/input/devices 2>&1",
],
"06 ETHERNET / SWITCH": [
    "ip -d link", "ifconfig -a", "swconfig list 2>&1",
    "for s in $(swconfig list 2>/dev/null | awk '{print $2}'); do swconfig dev $s show; done",
    "ssdk_sh port linkstatus get 0 2>&1 | head; ssdk_sh debug phy get 0 2 2>&1 | head",
    "dmesg | grep -iE 'rtl83|8367|ssdk|mdio|phy|eth[0-9]|nss-dp|gmac|uniphy|switch|qca8'",
    "find /proc/device-tree -iname '*mdio*' -o -iname '*switch*' -o -iname '*ess*' -o -iname '*dp[0-9]*' | head -50",
    "cat /etc/config/network", "cat /etc/board.json 2>&1",
    "ethtool eth0 2>&1; ethtool eth1 2>&1",
],
"07 PCIE / MODEM": [
    "for d in /sys/bus/pci/devices/*; do echo \"$d vendor=$(cat $d/vendor) device=$(cat $d/device) subv=$(cat $d/subsystem_vendor) subd=$(cat $d/subsystem_device) class=$(cat $d/class) driver=$(basename $(readlink $d/driver) 2>/dev/null)\"; done",
    "lspci -vvv 2>&1 | head -80",
    "dmesg | grep -iE 'pcie|pci |mhi|qcom-pcie|link up|17cb|quectel|rmnet|wwan'",
    "ls -la /dev/mhi* /dev/ttyUSB* /dev/cdc-wdm* 2>&1",
    "find /proc/device-tree -iname '*pci*' | head -40",
    "cat /etc/config/lte", "ps w | grep -iE 'ledeat|lmonitor|quectel|lte' | grep -v grep",
],
"08 MODEM AT INFO": [AT.format(c=c) for c in [
    "ATI", "AT+QGMR", "AT+GSN", "AT+QCFG=\\\"data_interface\\\"", "AT+QCFG=\\\"pcie/mode\\\"",
    "AT+QCFG=\\\"usbnet\\\"", "AT+QCFG=\\\"usbcfg\\\"", "AT+QPCIE=\\\"id\\\"",
    "AT+QPCIE=\\\"pcie_gen\\\"", "AT+QSIMDET?", "AT+QUIMSLOT?", "AT+QMBNCFG=\\\"select\\\"",
]],
"09 USB": [
    "for d in /sys/bus/usb/devices/*; do [ -f $d/idVendor ] && echo \"$d $(cat $d/idVendor):$(cat $d/idProduct) $(cat $d/manufacturer 2>/dev/null) $(cat $d/product 2>/dev/null) speed=$(cat $d/speed)\"; done",
    "dmesg | grep -iE 'usb|xhci|dwc3'",
],
"10 WIFI": [
    "ls -laR /lib/firmware/ 2>&1 | head -150",
    "dmesg | grep -iE 'cnss|wlan|bdf|caldata|ath11k|qcn6122|board.bin|bdwlan|wcss|q6v5|remoteproc'",
    "cat /etc/config/wireless | grep -v key", "iw dev 2>&1", "iw phy 2>&1 | head -80",
    "hexdump -C /dev/mtd13 2>/dev/null | head -10",
],
"11 KERNEL / MODULES / DRIVERS": [
    "lsmod", "ls /sys/bus/platform/drivers/", "ls /sys/bus/platform/devices/",
    "ls /sys/class/", "ls /sys/class/i2c-dev/ /sys/bus/i2c/devices/ 2>&1",
    "ls /sys/class/thermal/; for t in /sys/class/thermal/thermal_zone*; do echo \"$t $(cat $t/type) $(cat $t/temp)\"; done",
    "cat /sys/kernel/debug/clk/clk_summary 2>/dev/null | head -150",
    "cat /sys/kernel/debug/regulator/regulator_summary 2>/dev/null",
    "ls -la /proc/config.gz 2>&1",
],
"12 SOFTWARE / SERVICES": [
    "opkg list-installed", "ls /etc/init.d/", "ls /etc/rc.d/", "ps w",
    "cat /etc/crontabs/root 2>&1", "netstat -tlnup 2>&1", "ubus list",
    "ls -la /usr/sbin /usr/bin | grep -iE 'lede|lte|quectel|lmon|sun' ",
    "ls /lib/upgrade/ && cat /lib/upgrade/platform.sh 2>&1 | head -200",
],
"13 LOGS": ["dmesg", "logread 2>&1 | tail -400"],
}

BIN_FILES = {                      # binary copies (read-only)
    "device_tree.dtb": "cat /sys/firmware/fdt",
    "kernel_config.gz": "cat /proc/config.gz",
}


def connect():
    print(f"\n[*] Connecting to {USER}@{HOST}:{PORT} ...")
    c = paramiko.SSHClient()
    c.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    c.connect(HOST, port=PORT, username=USER, password=PASS, timeout=15,
              allow_agent=False, look_for_keys=False)
    print("[OK] Connected")
    return c


def run(c, cmd, timeout=60):
    try:
        _, out, err = c.exec_command(cmd, timeout=timeout)
        return (out.read() + err.read()).decode("utf-8", "replace")
    except Exception as e:
        return f"[ERROR] {e}"


def stream_to_file(c, cmd, path):
    """Copy raw binary output of a command into a local file."""
    ch = c.get_transport().open_session()
    ch.exec_command(cmd)
    n = 0
    with open(path, "wb") as f:
        while True:
            data = ch.recv(65536)
            if not data:
                break
            f.write(data); n += len(data)
    ch.recv_exit_status()
    return n


def recon(c, outdir):
    rpt = os.path.join(outdir, "recon.txt")
    with open(rpt, "w", encoding="utf-8") as f:
        f.write(f"SUNCOMM O2 OPENWRT RECON  {datetime.now()}  host={HOST}\n")
        for title, cmds in SECTIONS.items():
            print(f"[*] {title}")
            f.write("\n" + "=" * 70 + f"\n  {title}\n" + "=" * 70 + "\n")
            for cmd in cmds:
                f.write(f"\n$ {cmd}\n{run(c, cmd)}\n")
    for name, cmd in BIN_FILES.items():
        p = os.path.join(outdir, name)
        size = stream_to_file(c, cmd, p)
        if size == 0:
            os.remove(p); print(f"[--] {name}: not available")
        else:
            print(f"[OK] {name}: {size} bytes")
    print(f"[OK] Report: {rpt}")


def backup(c, outdir):
    bdir = os.path.join(outdir, "mtd_backup"); os.makedirs(bdir, exist_ok=True)
    mtd = run(c, "cat /proc/mtd").splitlines()[1:]
    has_nanddump = "nanddump" in run(c, "which nanddump")
    log = open(os.path.join(bdir, "backup_log.txt"), "w")
    for line in mtd:
        dev, size, _, name = line.split(None, 3)
        dev = dev.rstrip(":"); name = name.strip('"').replace(":", "_")
        idx = int(dev[3:])
        if idx >= 18:   # mtd18-22 are UBI volumes already inside 'rootfs' (mtd17)
            continue
        fn = os.path.join(bdir, f"{dev}_{name}.bin")
        print(f"[*] {dev} {name} ({int(size,16)//1024} KB) ...", end=" ", flush=True)
        cmd = f"nanddump -q -f - /dev/{dev}" if (has_nanddump and int(size, 16) > 0x100000) else f"cat /dev/{dev}"
        got = stream_to_file(c, cmd, fn)
        local = hashlib.md5(open(fn, "rb").read()).hexdigest()
        remote = run(c, f"cat /dev/{dev} | md5sum", timeout=300).split()[0] if got else "-"
        ok = "MATCH" if local == remote else "MISMATCH"
        print(f"{got} bytes  md5 {ok}")
        log.write(f"{dev} {name} size={int(size,16)} got={got} md5_local={local} md5_router={remote} {ok}\n")
    log.close()
    print(f"[OK] Backup in {bdir}\n     Copy this folder to 2 safe places (PC + cloud/USB). Never delete it.")


def make_zip(outdir, include_backup):
    z = outdir + ".zip"
    with zipfile.ZipFile(z, "w", zipfile.ZIP_DEFLATED) as zf:
        for root, _, files in os.walk(outdir):
            if not include_backup and "mtd_backup" in root:
                continue
            for fn in files:
                p = os.path.join(root, fn)
                zf.write(p, os.path.relpath(p, os.path.dirname(outdir)))
    print(f"[OK] Zip for Claude: {z}")


def main():
    print("=" * 50 + "\n SUNCOMM O2 - OPENWRT RECON & BACKUP (read-only)\n" + "=" * 50)
    print(" 1. Recon (hardware + software info)\n 2. Full flash backup\n 3. Both (recommended)")
    args = sys.argv[1:]
    auto = "--mode" in args            # non-interactive use (Claude Code)
    ch = args[args.index("--mode")+1] if auto else (input("Choose [3]: ").strip() or "3")
    outdir = os.path.join(HERE, "recon",
                          "suncomm_recon_" + datetime.now().strftime("%Y%m%d_%H%M%S"))
    os.makedirs(outdir, exist_ok=True)
    try:
        c = connect()
    except Exception as e:
        print(f"[ERROR] {e}\n -> Connect your PC to the router WiFi and try 192.168.100.1")
        if not auto: input("Enter to exit")
        sys.exit(1)
    t = time.time()
    if ch in ("1", "3"): recon(c, outdir)
    if ch in ("2", "3"): backup(c, outdir)
    c.close()
    make_zip(outdir, include_backup=False)
    print(f"\nDone in {int(time.time()-t)} s. Upload the .zip (recon only, no backup) to Claude.")
    if not auto: input("Press Enter to close")


if __name__ == "__main__":
    main()

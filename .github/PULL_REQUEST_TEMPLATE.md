## What this changes

<!-- Short description: which file(s), why. -->

## Evidence

<!-- How was it checked? e.g. dtc/dt-schema clean, build log, QEMU test, RAM test output (masked). -->

## Checklist

- [ ] No private data (IMEI/ICCID/IMSI, passwords, keys, full MAC, public IP addresses, serial numbers)
- [ ] No firmware images, flash dumps or calibration data (`*.bin`, `*.itb`, `*.ubi`, ART, ledeinfo)
- [ ] Nothing here writes to a router's boot chain (NOR) without a guard, read-back and a documented undo
- [ ] Docs updated (`docs/` or `notes/`) if behaviour changed

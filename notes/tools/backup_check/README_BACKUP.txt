SUNCOMM O2 - FLASH BACKUP (made 2026-11-28, checked again 2026-12-01)

WHAT IT IS
  A full copy of the router's two memory chips. It is the only way back if the router's boot chip or
  identity data were ever damaged. Never edit, rename or "clean up" these files.

MOST IMPORTANT FILES (cannot be recreated anywhere else)
  mtd13_0_ART.bin        Wi-Fi calibration (made at the factory for THIS router)
  mtd14_ledeinfo.bin     identity: MAC addresses, serial, factory keys
  mtd0 ... mtd12         boot chip (no spare copy on the router)
  nor_full_4MB.bin       the whole boot chip in one file, ready for an SPI programmer
  mtd16 / mtd17          the two firmware slots (old 1.5.2 / current 3.4.2)
  mtd17_rootfs.bin.orig_with_bad_page   first read with one bad page; kept for the record (use mtd17_rootfs.bin)

KEEP AT LEAST 2 COPIES, ON DIFFERENT THINGS
  1. this PC (F:\p-suncomm\recon\suncomm_recon_20261128_221106\mtd_backup)
  2. a USB stick or external disk
  3. (optional) private cloud storage
  Each copy = the .bin files + backup_log.txt + nor_full_4MB.bin + the 3 checker files below, in ONE folder.

PRIVATE
  These files contain this router's MAC addresses, identity and old settings (incl. Wi-Fi password).
  Do not share them. For cloud storage, put the folder in a password-protected ZIP (7-Zip, AES-256) first.

HOW TO CHECK A COPY (read-only, 1 minute)
  Copy MD5SUMS.txt, verify_backup.ps1 and VERIFY_BACKUP.bat into the backup folder of that copy,
  double-click VERIFY_BACKUP.bat.
  "RESULT: GOOD - 21 files checked"  = the copy is perfect.
  "RESULT: PROBLEM ..."              = copy that folder again from a GOOD copy.
  Check each copy once now, and again every few months or before any risky step (e.g. the OpenWrt install).

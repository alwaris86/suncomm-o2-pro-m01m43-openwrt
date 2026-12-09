#!/usr/bin/env python3
# Read-only NOR OTP probe (replacement for mtd-utils flash_otp_info).
# Only uses OTPSELECT (sets the read mode of this open file, not the flash), OTPGETREGIONCOUNT,
# OTPGETREGIONINFO and read(). Never uses OTPLOCK / write.  Usage: otp_info.py /dev/mtd0
import fcntl, os, struct, sys, errno
OTPSELECT, OTPGETREGIONCOUNT, OTPGETREGIONINFO = 0x80044d0d, 0x40044d0e, 0x400c4d0f
dev = sys.argv[1] if len(sys.argv) > 1 else '/dev/mtd0'
for name, mode in (('factory', 1), ('user', 2)):
    fd = os.open(dev, os.O_RDONLY)
    try:
        fcntl.ioctl(fd, OTPSELECT, struct.pack('i', mode))
        n = struct.unpack('i', fcntl.ioctl(fd, OTPGETREGIONCOUNT, struct.pack('i', 0)))[0]
        print(f'{dev} {name}: {n} region(s)')
        if n > 0:
            buf = fcntl.ioctl(fd, OTPGETREGIONINFO, bytes(12 * n))
            for i in range(n):
                start, length, locked = struct.unpack_from('III', buf, 12 * i)
                print(f'  region {i}: start=0x{start:x} len=0x{length:x} locked={locked}')
            data = os.read(fd, 4096)
            print(f'  read {len(data)} bytes, non-0xff={sum(b != 0xff for b in data)}: {data[:64].hex()}')
    except OSError as e:
        print(f'{dev} {name}: {errno.errorcode.get(e.errno, e.errno)} ({e.strerror})')
    finally:
        os.close(fd)

#!/usr/bin/env python3
"""Is this a file a PS5 loader takes, with the whole menu inside?

check_elf.py <Noctra.elf> <noctra.gscc>
SPDX-License-Identifier: GPL-3.0-or-later"""
import struct
import sys

elf, menu = (open(name, 'rb').read() for name in sys.argv[1:3])
if elf[:6] != b'\x7fELF\x02\x01':
    sys.exit('not a 64 bit program')
kind, machine = struct.unpack_from('<HH', elf, 16)
entry, headers = struct.unpack_from('<QQ', elf, 24)
size, count = struct.unpack_from('<HH', elf, 54)
parts = [struct.unpack_from('<IIQQQQQQ', elf, headers + size * i) for i in range(count)]
loads = [p for p in parts if p[0] == 1]

if machine != 62:
    sys.exit('not for the PS5\'s processor')
if kind != 3:
    sys.exit('has to be a program that can be loaded anywhere, this one is of kind %d' % kind)
if not any(p[3] <= entry < p[3] + p[6] and p[1] & 1 for p in loads):
    sys.exit('starts outside of its own code')
if len(loads) != 3 or sum(p[1] & 1 for p in loads) != 1:
    sys.exit('has %d parts, the kit always makes 3, and only one of them with code' % len(loads))
if sum(p[6] for p in loads) > 16 << 20:
    sys.exit('needs more than 16 MB of memory')
if elf.find(menu) < 0:
    sys.exit('the menu is missing')
print('%d parts, starts at 0x%x, the menu is inside' % (len(loads), entry))

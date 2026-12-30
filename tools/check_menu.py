#!/usr/bin/env python3
"""Looks through the compiled menu before it goes anywhere near the game.

check_menu.py <noctra.gscc>

Walks every instruction of every function. Every jump has to land on an instruction, and every
text and every called function has to be in the tables the game uses to link the script.
SPDX-License-Identifier: GPL-3.0-or-later"""
import os
import re
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
data = open(sys.argv[1], 'rb').read()
u16 = lambda at: struct.unpack_from('<H', data, at)[0]
u32 = lambda at: struct.unpack_from('<I', data, at)[0]
s16 = lambda at: struct.unpack_from('<h', data, at)[0]
even = lambda at, n: (at + n - 1) // n * n
bad = []

# the instructions, straight from the compiler's own list
source = open(os.path.join(HERE, '..', 'compiler', 't7', 't7_opcodes.hpp')).read()
name = {int(number, 16): word for word, number in re.findall(r'(\w+)\s*=\s*(0x[0-9A-Fa-f]+)', source)}

TEXT = {'GetString', 'GetIString'}
FOUR = TEXT | {'GetInteger', 'GetFloat', 'GetHash', 'EvalFieldVariable', 'EvalFieldVariableRef', 'ClearFieldVariable'}
TWO = {'GetShort', 'GetNegUnsignedShort'}
JUMP = {'Jump', 'JumpOnTrue', 'JumpOnFalse', 'JumpOnTrueExpr', 'JumpOnFalseExpr', 'DevblockBegin'}
ONE = {'GetByte', 'GetNegByte', 'VectorConstant', 'EvalLocalVariableCached', 'EvalLocalVariableRefCached', 'SetWaittillVariable',
       'ScriptFunctionCallPointer', 'ScriptThreadCallPointer', 'ScriptMethodCallPointer', 'ScriptMethodThreadCallPointer'}
CALL = {'ScriptFunctionCall', 'ScriptThreadCall', 'ScriptMethodCall', 'ScriptMethodThreadCall'}

if data[:8].hex() != '804753430d0a001c':
    sys.exit('not a script for version 1.33')

code, texts, functions, calls = u32(0x14), u32(0x18), u32(0x20), u32(0x24)
code_end = code + u32(0x30)
text_count, function_count, call_count = u16(0x38), u16(0x3A), u16(0x3C)
starts = sorted(u32(functions + 20 * i + 4) for i in range(function_count))
used_texts, used_calls, instructions = set(), set(), 0

for start, end in zip(starts, starts[1:] + [code_end]):
    if start % 8:
        bad.append('the function at %x is not on a multiple of 8' % start)
    at, places, jumps, last = start, set(), [], None
    while at + 1 < end:
        at = even(at, 2)
        word = name.get(u16(at))
        if word is None:
            if any(data[at:end]):
                bad.append('unknown instruction %04x at %x' % (u16(at), at))
            break
        if last == 'End' and not any(j >= at for j in jumps) and not any(data[at:end]):
            break
        here, at, last = at, at + 2, word
        places.add(here)
        instructions += 1
        if word == 'SafeCreateLocalVariables':
            count = data[at]
            at += 1
            for _ in range(count):
                at = even(at, 4) + 5
        elif word in FOUR:
            at = even(at, 4)
            if word in TEXT:
                used_texts.add(at)
            at += 4
        elif word in TWO:
            at = even(at, 2) + 2
        elif word in JUMP:
            at = even(at, 2) + 2
            jumps.append(even(at + s16(at - 2), 2))
        elif word in ONE:
            at += 1
        elif word in CALL or word == 'GetFunction':
            used_calls.add(here)
            at = even(at + (word in CALL), 8) + 8
        # everything else has nothing behind it
    for jump in jumps:
        if jump not in places:
            bad.append('a jump into the middle of something, to %x in the function at %x' % (jump, start))
    if last not in ('End', 'Return'):
        bad.append('the function at %x has no end' % start)

listed, at, different = set(), texts, 0
for _ in range(text_count):
    if data.find(b'\0', u32(at)) < 0:
        bad.append('a text goes past the end')
    count = data[at + 4]
    at += 8
    listed.update(u32(at + 4 * i) for i in range(count))
    at += 4 * count
if listed != used_texts:
    bad.append('%d texts are used and %d are listed' % (len(used_texts), len(listed)))

listed, at = set(), calls
for _ in range(call_count):
    count = u16(at + 8)
    at += 12
    listed.update(u32(at + 4 * i) for i in range(count))
    at += 4 * count
if listed != used_calls:
    bad.append('%d calls are used and %d are listed' % (len(used_calls), len(listed)))

print('%d functions, %d instructions, %d texts, %d calls to %d functions' % (function_count, instructions, len(used_texts), len(used_calls), call_count))
for line in bad[:20]:
    print('WRONG:', line)
sys.exit(bool(bad))

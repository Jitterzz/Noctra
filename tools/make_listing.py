#!/usr/bin/env python3
"""Writes the listing that Payload Manager reads.

make_listing.py <Noctra.elf> <version> <address of the folder it will be in> <payloads.json>
SPDX-License-Identifier: GPL-3.0-or-later"""
import hashlib
import json
import sys

elf, version, folder, out = sys.argv[1:5]
listing = {
    # Payload Manager wants the name before the list
    'name': 'Noctra',
    'payloads': [{
        'name': 'Noctra',
        'filename': 'Noctra.elf',
        'url': folder.rstrip('/') + '/Noctra.elf',
        'description': 'Mod menu for Black Ops III Zombies, version 1.33. Start it once, then go to the Zombies lobby.',
        'version': 'v' + version,
        'category': 'Cheats & Modding',
        'checksum': hashlib.sha256(open(elf, 'rb').read()).hexdigest(),
    }],
}
with open(out, 'w', encoding='utf-8') as f:
    json.dump(listing, f, indent=2, ensure_ascii=False)
    f.write('\n')
print(open(out, encoding='utf-8').read())

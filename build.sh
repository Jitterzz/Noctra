#!/usr/bin/env bash
# Builds Noctra.elf.
#
#   PS5_PAYLOAD_SDK=/opt/ps5-payload-sdk ./build.sh [folder]
#
# 1. builds the script compiler, 2. compiles the menu, 3. tries the loader against a pretend
# game, 4. builds the loader with the menu inside. Needs clang-18, lld-18, gcc and python3.
set -euo pipefail
cd "$(dirname "$0")"
sdk="${PS5_PAYLOAD_SDK:-/opt/ps5-payload-sdk}"
out="${1:-out}"
version="$(tr -d '[:space:]' < VERSION)"
mkdir -p "$out"
out="$(cd "$out" && pwd)"

echo "== the script compiler"
bash compiler/build.sh "$out/compiler" > /dev/null

echo "== the menu"
"$out/compiler/gscc" menu/noctra.gsc "$out/noctra.gscc"
python3 tools/check_menu.py "$out/noctra.gscc"

echo "== the loader against a pretend game"
bash test/run.sh "$out"

echo "== the loader"
flags=(-std=gnu11 -O2 -Wall -Wextra -Wshadow -Werror "-DVERSION=\"$version\"")
"$sdk/bin/prospero-clang" "${flags[@]}" -o "$out/Noctra.elf" \
    loader/noctra.c loader/game.c loader/ps5.c loader/script.S "-Wa,-I$out"
"$sdk/bin/prospero-strip" "$out/Noctra.elf"
python3 tools/check_elf.py "$out/Noctra.elf" "$out/noctra.gscc"
echo "== done: $out/Noctra.elf, Noctra $version, $(stat -c%s "$out/Noctra.elf") bytes"

#!/usr/bin/env bash
# Tries the loader on a PC against a pretend game. test/run.sh <folder with noctra.gscc>
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; menu="$(cd "$1" && pwd)"; out="$(mktemp -d)"; trap 'rm -rf "$out"' EXIT
cc="${CC:-gcc}"; flags=(-std=gnu11 -g -Wall -Wextra -Wshadow -Werror -fsanitize=address,undefined -fno-sanitize-recover=undefined)
"$cc" "${flags[@]}" -Dmain=loader_main -c "$here/../loader/noctra.c" -o "$out/noctra.o"
"$cc" "${flags[@]}" -c "$here/../loader/game.c" -o "$out/game.o"
"$cc" "${flags[@]}" -c "$here/pretend.c" -o "$out/pretend.o"
"$cc" -c "$here/../loader/script.S" -Wa,-I"$menu" -o "$out/script.o"
"$cc" "${flags[@]}" "$out"/*.o -o "$out/try"
ASAN_OPTIONS=detect_leaks=0 "$out/try"

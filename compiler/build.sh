#!/usr/bin/env bash
# Builds the script compiler. build.sh <folder to put it in>
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
out="$(mkdir -p "$1" && cd "$1" && pwd)"
cxx="${CXX:-clang++-18}"
mkdir -p "$out/obj"
cd "$here"
find main.cpp t6 t7 utils -name '*.cpp' -print0 |
  xargs -0 -P "$(nproc)" -I{} sh -c '"$0" -c -std=c++20 -O1 -w -I. -include cstring "$1" -o "$2/$(echo "$1" | tr / _).o"' "$cxx" {} "$out/obj"
"$cxx" "$out"/obj/*.o -o "$out/gscc"
echo "built $out/gscc"

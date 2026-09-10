#!/bin/sh
# Compile wallpaper transition shaders to .qsb.
#
# The .qsb files are committed alongside .frag sources. Rerun whenever
# a .frag changes and commit the regenerated .qsb with it.
#
# qsb ships with qt6-shadertools; it is typically not on PATH.
set -eu

cd "$(dirname "$0")"

QSB=${QSB:-/usr/lib/qt6/bin/qsb}

for f in *.frag; do
    "$QSB" --glsl "300es,330" --hlsl 50 --msl 12 -O -o "$f.qsb" "$f"
    echo "compiled $f.qsb"
done

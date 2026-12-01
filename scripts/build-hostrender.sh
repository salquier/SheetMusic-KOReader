#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Compile sur l'hôte les moteurs SVG embarqués par KOReader, pour tester les variantes:
#  - LunaSVG v2.3.9 + patches koreader-base (crengine: ouverture d'un .svg comme document)
#  - NanoSVG ea6a6ac (visionneuse d'images de KOReader)
#  - MuPDF 1.28.7 (version de koreader-base/thirdparty/mupdf): mutool, pour .svg et .pdf
set -euo pipefail
source "$(dirname "$0")/env.sh"
H="$EXT/hostrender"; mkdir -p "$H"; cd "$H"
[ -d koreader-base ] || git clone -q --depth 1 https://github.com/koreader/koreader-base
[ -d lunasvg ] || { git clone -q --depth 1 --branch v2.3.9 https://github.com/sammycage/lunasvg.git
  for p in cmake_tweaks extended pkgconfig; do (cd lunasvg && patch -p1 -s < ../koreader-base/thirdparty/lunasvg/$p.patch); done; }
[ -d nanosvg ] || { git clone -q https://github.com/memononen/nanosvg.git; git -C nanosvg checkout -q ea6a6aca009422bba0dbad4c80df6e6ba0c82183; }
cmake -S lunasvg -B lunasvg/build -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=OFF \
  -DXTENDED_DIR="$H/koreader-base/thirdparty/lunasvg/xtended" >/dev/null
cmake --build lunasvg/build -j "$JOBS" >/dev/null
STB=koreader-base/thirdparty/nanosvg
g++ -O2 -std=c++17 -I lunasvg/include -I koreader-base/thirdparty/lunasvg/xtended -I "$STB" "$ROOT/tools/hostrender/lunasvg_render.cpp" \
  $(find lunasvg/build -name 'liblunasvg.a') -o lunasvg_render
gcc -O2 -I nanosvg/src -I "$STB" "$ROOT/tools/hostrender/nanosvg_render.c" -lm -o nanosvg_render
MUPDF_VER=1.28.7
if [ ! -x "$H/mutool" ]; then
  [ -f mupdf-$MUPDF_VER.tar.lz ] || curl -fsSL -o mupdf-$MUPDF_VER.tar.lz \
    https://github.com/ArtifexSoftware/mupdf-downloads/releases/download/$MUPDF_VER/mupdf-$MUPDF_VER-source.tar.lz
  [ -d mupdf-$MUPDF_VER-source ] || tar --lzip -xf mupdf-$MUPDF_VER.tar.lz
  make -C mupdf-$MUPDF_VER-source -j "$JOBS" HAVE_X11=no HAVE_GLUT=no HAVE_CURL=no USE_TESSERACT=no build=release tools >/dev/null
  cp mupdf-$MUPDF_VER-source/build/release/mutool "$H/mutool"
fi
ls -l "$H/lunasvg_render" "$H/nanosvg_render" "$H/mutool"

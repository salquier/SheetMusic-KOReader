#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Build croisé de la CLI Verovio. Usage: scripts/build-cross.sh [kindlehf]
set -euo pipefail
source "$(dirname "$0")/env.sh"
TC="${1:-kindlehf}"
TRIPLET=arm-$TC-linux-gnueabihf
"$ROOT/scripts/get-toolchain.sh" "$TC" >/dev/null
"$ROOT/scripts/get-verovio.sh"
export KOX_ROOT="$EXT/x-tools/$TRIPLET"
B="$ROOT/build/$TC"
cmake -S "$VEROVIO_SRC/cmake" -B "$B" \
  -DCMAKE_TOOLCHAIN_FILE="$ROOT/cmake/toolchain-$TC.cmake" -DKOX_ROOT="$KOX_ROOT" \
  -DCMAKE_BUILD_TYPE=MinSizeRel \
  -DCMAKE_CXX_FLAGS="-ffunction-sections -fdata-sections -Wno-psabi"
cmake --build "$B" -j "$JOBS" --target verovio
"$KOX_ROOT/bin/$TRIPLET-strip" --strip-all -o "$B/verovio.stripped" "$B/verovio"
# Variante entièrement statique (re-link des mêmes objets, sans recompiler).
# Raison: qemu-arm >= 8.1 fournit un vDSO que le ld.so de glibc 2.20 (sysroot kindlehf)
# refuse (assertion do-rel.h:116); le binaire dynamique ne peut donc pas être testé sous
# qemu sur cet hôte. Le statique sert aux tests qemu et de repli sur l'appareil.
(cd "$B" && sed -e 's/-static-libstdc++ -static-libgcc/-static/' -e 's/-o verovio /-o verovio-static /' \
   CMakeFiles/verovio.dir/link.txt | sh)
"$KOX_ROOT/bin/$TRIPLET-strip" --strip-all -o "$B/verovio-static.stripped" "$B/verovio-static"
ls -l "$B/verovio" "$B/verovio.stripped" "$B/verovio-static.stripped"
file "$B/verovio.stripped" "$B/verovio-static.stripped"

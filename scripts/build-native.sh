#!/usr/bin/env bash
# Build natif x86_64 de la CLI Verovio (référence pour valider corpus et options).
set -euo pipefail
source "$(dirname "$0")/env.sh"
"$ROOT/scripts/get-verovio.sh"
B="$ROOT/build/native"
cmake -S "$VEROVIO_SRC/cmake" -B "$B" -DCMAKE_BUILD_TYPE=Release
cmake --build "$B" -j "$JOBS" --target verovio
ls -l "$B/verovio"
"$B/verovio" --version

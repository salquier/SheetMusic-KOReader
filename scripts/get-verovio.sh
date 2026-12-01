#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Clone Verovio (shallow) au tag VEROVIO_REF et applique les patches de patches/.
set -euo pipefail
source "$(dirname "$0")/env.sh"
mkdir -p "$EXT"
if [ ! -d "$VEROVIO_SRC/.git" ]; then
  (cd /; GIT_LFS_SKIP_SMUDGE=1 git clone -q --depth 1 --branch "$VEROVIO_REF" "$VEROVIO_REPO" "$VEROVIO_SRC")
fi
for p in "$ROOT"/patches/*.patch; do
  [ -e "$p" ] || continue
  if git -C "$VEROVIO_SRC" apply --check "$p" 2>/dev/null; then
    git -C "$VEROVIO_SRC" apply "$p" && echo "patch appliqué: $(basename "$p")"
  else
    echo "patch déjà appliqué ou non applicable: $(basename "$p")"
  fi
done
git -C "$VEROVIO_SRC" log -1 --format='verovio %H %cd'

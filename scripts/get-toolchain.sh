#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Télécharge la toolchain précompilée koxtoolchain pour une cible (défaut: kindlehf).
set -euo pipefail
source "$(dirname "$0")/env.sh"
TC="${1:-kindlehf}"
DEST="$EXT/x-tools"
mkdir -p "$EXT"
ARCHIVE="$EXT/$TC-$KOX_TAG.tar.zst"
if [ ! -f "$ARCHIVE" ]; then
  curl -fL --retry 4 -o "$ARCHIVE.part" \
    "https://github.com/koreader/koxtoolchain/releases/download/$KOX_TAG/$TC.tar.zst"
  mv "$ARCHIVE.part" "$ARCHIVE"
fi
if ! ls -d "$DEST"/*"$TC"* >/dev/null 2>&1; then
  tar -C "$EXT" -xaf "$ARCHIVE"   # l'archive contient x-tools/<triplet>/
fi
ls -d "$DEST"/*

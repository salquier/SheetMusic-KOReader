#!/usr/bin/env bash
# Produit dist/verovio.koplugin.zip (plugin prêt à copier dans /mnt/us/koreader/plugins/ du Kindle Scribe).
#
#   scripts/package-plugin.sh                 -> dist/verovio.koplugin.zip (binaire ARM kindlehf)
#   scripts/package-plugin.sh --host DEST     -> copie le plugin avec le binaire natif x86_64
#                                                dans DEST (pour l'émulateur, voir scripts/emu.sh)
#
# Sources, par ordre de préférence :
#   binaire ARM : build/kindlehf/verovio-static.stripped (scripts/build-cross.sh), sinon le binaire
#                 statique de dist/testpack.zip (testpack/bin/verovio-static). Le statique est préféré :
#                 le dynamique n'a pas pu être testé (RAPPORT.md, question 1).
#   data/       : data/ minimal (Leipzig + Bravura.xml + text/, RAPPORT.md question 2), depuis
#                 .ext/verovio/data (scripts/get-verovio.sh) sinon dist/testpack.zip.
#   licences    : COPYING / COPYING.LESSER de Verovio (LGPL-3.0) + NOTICE.
set -euo pipefail
source "$(dirname "$0")/env.sh"
MODE=zip; HOST_DEST=
if [ "${1:-}" = "--host" ]; then MODE=host; HOST_DEST="${2:?--host DEST}"; fi

WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
P="$WORK/verovio.koplugin"
mkdir -p "$P/bin" "$P/data" "$P/LICENSES"
cp "$ROOT/verovio.koplugin/_meta.lua" "$ROOT/verovio.koplugin/main.lua" "$P/"
cp -r "$ROOT/verovio.koplugin/lib" "$P/"

TP=
testpack() { # extrait dist/testpack.zip une fois
  if [ -z "$TP" ]; then
    [ -f "$ROOT/dist/testpack.zip" ] || { echo "dist/testpack.zip absent: lancer scripts/make-testpack.sh" >&2; exit 1; }
    unzip -q "$ROOT/dist/testpack.zip" -d "$WORK/tp"; TP="$WORK/tp/testpack"
  fi
}

# Binaire
if [ "$MODE" = host ]; then
  BIN="$ROOT/build/native/verovio"
  [ -x "$BIN" ] || { echo "$BIN absent: lancer scripts/build-native.sh" >&2; exit 1; }
elif [ -f "$ROOT/build/kindlehf/verovio-static.stripped" ]; then
  BIN="$ROOT/build/kindlehf/verovio-static.stripped"
else
  testpack; BIN="$TP/bin/verovio-static"
fi
cp "$BIN" "$P/bin/verovio"; chmod 755 "$P/bin/verovio"
if [ "$MODE" = zip ]; then
  file -b "$P/bin/verovio" | grep -q "ARM, EABI5" || { echo "le binaire n'est pas ARM: $(file -b "$P/bin/verovio")" >&2; exit 1; }
fi

# Version (fait partie de la clé de cache du plugin). Le binaire ARM ne tourne pas sur l'hôte :
# on la demande au build natif s'il existe (même source), sinon on la reprend du spike.
VER=
[ -x "$ROOT/build/native/verovio" ] && VER="$("$ROOT/build/native/verovio" --version 2>/dev/null | head -1)"
echo "${VER:-Verovio 6.4.1-fbe8f46}" > "$P/bin/verovio.version"

# data/ minimal
if [ -d "$VEROVIO_SRC/data/Leipzig" ]; then
  S="$VEROVIO_SRC/data"
  cp -r "$S/Leipzig" "$S/Leipzig.xml" "$S/Leipzig.css" "$S/Bravura.xml" "$S/text" "$P/data/"
else
  testpack; cp -r "$TP/data/." "$P/data/"
fi

# Licences
if [ -f "$VEROVIO_SRC/COPYING" ]; then
  cp "$VEROVIO_SRC/COPYING" "$P/LICENSES/verovio-COPYING.txt"
  cp "$VEROVIO_SRC/COPYING.LESSER" "$P/LICENSES/verovio-COPYING.LESSER.txt"
else
  testpack; cp "$TP/licenses/verovio-COPYING.txt" "$TP/licenses/verovio-COPYING.LESSER.txt" "$P/LICENSES/"
fi
cat > "$P/LICENSES/NOTICE.txt" <<EOF
bin/verovio : $(cat "$P/bin/verovio.version"), LGPL-3.0 (verovio-COPYING.LESSER.txt complète verovio-COPYING.txt).
Sources : $VEROVIO_REPO, tag $VEROVIO_REF, compilé sans patch (voir patches/ du dépôt du plugin).
data/ : extrait de data/ de Verovio. Polices SMuFL Leipzig et Bravura (métadonnées) : SIL Open Font License 1.1.
Le plugin appelle bin/verovio comme exécutable séparé (pas de liaison avec le code Lua).
EOF

if [ "$MODE" = host ]; then
  rm -rf "$HOST_DEST"; mkdir -p "$(dirname "$HOST_DEST")"; cp -r "$P" "$HOST_DEST"
  echo "plugin (binaire hôte) copié dans $HOST_DEST"
else
  mkdir -p "$ROOT/dist"; rm -f "$ROOT/dist/verovio.koplugin.zip"
  (cd "$WORK" && zip -qr -X "$ROOT/dist/verovio.koplugin.zip" verovio.koplugin)
  unzip -l "$ROOT/dist/verovio.koplugin.zip" | tail -1
  ls -l "$ROOT/dist/verovio.koplugin.zip"
fi

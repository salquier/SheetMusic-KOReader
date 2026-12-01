#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Construit dist/testpack/ et dist/testpack.zip:
#  - binaire ARM (sous qemu-arm pour générer les sorties) + data/ minimal (Leipzig seul)
#  - pour chaque fichier du corpus: a_raw.svg, b_noxlink.svg, c_flat.svg, d.pdf
#  - variantes d'échelle 40/55/70 (+100/120) au format 1860x2480
#  - rendus PNG hôte avec MuPDF (mutool), LunaSVG et NanoSVG (moteurs de KOReader), rsvg (référence)
#  - mesures: dist/testpack/measures.csv
# Prérequis: scripts/build-cross.sh, scripts/build-native.sh, scripts/build-hostrender.sh, qemu-arm, mutool, rsvg-convert, python3+PIL
set -euo pipefail
source "$(dirname "$0")/env.sh"
TC="${1:-kindlehf}"
TRIPLET=arm-$TC-linux-gnueabihf
SYSROOT="$EXT/x-tools/$TRIPLET/$TRIPLET/sysroot"
ARMBIN="$ROOT/build/$TC/verovio.stripped"
NATIVE="$ROOT/build/native/verovio"
HR="$EXT/hostrender"
P="$ROOT/dist/testpack"
SRCDATA="$VEROVIO_SRC/data"
SCALE=100
LAYOUT=(--page-width 1860 --page-height 2480 --scale-to-page-size --footer none
        --page-margin-left 60 --page-margin-right 60 --page-margin-top 60 --page-margin-bottom 60)
MUTOOL="$HR/mutool"   # MuPDF 1.28.7 = version embarquée par KOReader
# Sous qemu on utilise le binaire statique: le dynamique ne peut pas démarrer sous qemu >= 8.1
# (vDSO refusé par le ld.so glibc 2.20, voir build-cross.sh). Le dynamique est testé sur l'appareil.
VARM() { qemu-arm "$P/bin/verovio-static" -r "$P/data" "$@"; }

rm -rf "$P"; mkdir -p "$P/bin" "$P/data" "$P/corpus" "$P/variants" "$P/scales" "$P/png"
cp "$ARMBIN" "$P/bin/verovio"
cp "$ROOT/build/$TC/verovio-static.stripped" "$P/bin/verovio-static"
# data/ minimal: Leipzig (police par défaut) + Bravura.xml (table code->nom chargée en dur
# par Resources::InitFonts) + métriques texte Times. Le reste (Bravura/, Leland, Petaluma,
# Gootville, footer.svg, Liberation.css, tuning-glyphnames.json) est retiré.
cp -r "$SRCDATA/Leipzig" "$SRCDATA/Leipzig.xml" "$SRCDATA/Leipzig.css" "$SRCDATA/Bravura.xml" "$SRCDATA/text" "$P/data/"
for f in "$ROOT"/corpus/abc/* "$ROOT"/corpus/musicxml/*; do cp "$f" "$P/corpus/"; done
cp "$ROOT/device/run_on_device.sh" "$P/"
cp "$ROOT/scripts/svg-flatten.py" "$P/"
# Licences: Verovio LGPL-3.0 (COPYING.LESSER complète COPYING = GPL-3.0), polices SIL OFL
mkdir -p "$P/licenses"
cp "$VEROVIO_SRC/COPYING" "$P/licenses/verovio-COPYING.txt"
cp "$VEROVIO_SRC/COPYING.LESSER" "$P/licenses/verovio-COPYING.LESSER.txt"
echo "Verovio $(git -C "$VEROVIO_SRC" describe --tags 2>/dev/null || echo "$VEROVIO_REF") - source: $VEROVIO_REPO (LGPL-3.0). Polices SMuFL (Leipzig, Bravura): SIL Open Font License." > "$P/licenses/NOTICE.txt"
# Plugin (bonus) prêt à copier dans /mnt/us/koreader/plugins/
cp -r "$ROOT/verovio.koplugin" "$P/"
mkdir -p "$P/verovio.koplugin/bin"
cp "$ARMBIN" "$P/verovio.koplugin/bin/verovio"
cp -r "$P/data" "$P/verovio.koplugin/data"

render_all() {  # $1=svg|pdf  $2=prefix png (rendu largeur 930 = 1/2 écran)
  local in=$1 out=$2
  "$MUTOOL" draw -q -w 930 -o "${out}_mupdf.png" "$in" 2>/dev/null || echo "mupdf KO: $in"
  case "$in" in *.svg)
    "$HR/lunasvg_render" "$in" "${out}_lunasvg.png" 930 || echo "lunasvg KO: $in"
    "$HR/nanosvg_render" "$in" "${out}_nanosvg.png" 930 || echo "nanosvg KO: $in"
    rsvg-convert -w 930 -b white "$in" -o "${out}_rsvg.png" ;;
  esac
}

echo "file,variant,bytes,use_count,qemu_ms" > "$P/measures.csv"
for f in "$P"/corpus/*; do
  n=$(basename "$f"); n=${n%.*}; d="$P/variants/$n"; mkdir -p "$d"
  t0=$(date +%s%N)
  VARM "${LAYOUT[@]}" --scale $SCALE -o "$d/a_raw.svg" "$f" > "$d/verovio.log" 2>&1
  t1=$(date +%s%N)
  VARM "${LAYOUT[@]}" --scale $SCALE --svg-remove-xlink -o "$d/b_noxlink.svg" "$f" >> "$d/verovio.log" 2>&1
  python3 -I "$ROOT/scripts/svg-flatten.py" "$d/a_raw.svg" "$d/c_flat.svg" 2>>"$d/verovio.log"
  # PDF de référence: MuPDF (1.23 comme 1.28.7) rend mal le <svg> imbriqué de a_raw, on part donc de c_flat
  "$MUTOOL" convert -o "$d/d.pdf" "$d/c_flat.svg" 2>/dev/null
  # contrôle: sortie ARM (qemu) == sortie native x86, aux identifiants aléatoires près
  "$NATIVE" -r "$P/data" "${LAYOUT[@]}" --scale $SCALE -o "$d/.native.svg" "$f" >/dev/null 2>&1
  for v in a_raw b_noxlink c_flat; do
    echo "$n,$v,$(wc -c < "$d/$v.svg"),$(grep -o '<use' "$d/$v.svg" | wc -l),$([ $v = a_raw ] && echo $(((t1-t0)/1000000)))" >> "$P/measures.csv"
    render_all "$d/$v.svg" "$P/png/${n}__$v"
  done
  echo "$n,d_pdf,$(wc -c < "$d/d.pdf"),0," >> "$P/measures.csv"
  render_all "$d/d.pdf" "$P/png/${n}__d_pdf"
  rsvg-convert -w 930 -b white "$d/.native.svg" -o "$P/png/${n}__native_rsvg.png"
  rm "$d/.native.svg"
done

# Variantes d'échelle (même morceau, format écran Scribe). Portée = 4 interlignes;
# interligne = 18 unités Verovio x scale/100 px; à 300 ppi, 11,81 px/mm.
for s in 40 55 70 100 120; do
  f="$P/corpus/02_piano_menuet.musicxml"
  VARM "${LAYOUT[@]}" --scale "$s" -o "$P/scales/menuet_s$s.svg" "$f" >/dev/null 2>&1
  python3 -I "$ROOT/scripts/svg-flatten.py" "$P/scales/menuet_s$s.svg" "$P/scales/menuet_s${s}_flat.svg" 2>/dev/null
  "$MUTOOL" convert -o "$P/scales/menuet_s$s.pdf" "$P/scales/menuet_s${s}_flat.svg" 2>/dev/null
  "$MUTOOL" draw -q -w 930 -o "$P/png/scale_s$s.png" "$P/scales/menuet_s$s.pdf" 2>/dev/null
  echo "menuet,scale_$s,$(wc -c < "$P/scales/menuet_s$s.svg"),," >> "$P/measures.csv"
done

python3 -I "$ROOT/scripts/compare-png.py" "$P/png" > "$P/png/compare.txt"
cat > "$P/LISEZMOI.txt" <<'TXT'
Pack de test du spike Verovio pour Kindle Scribe (KOReader).
Copier le dossier entier vers /mnt/us/verovio-spike/ puis, dans le terminal KOReader:
  sh /mnt/us/verovio-spike/run_on_device.sh
Résultats: /mnt/us/verovio-spike/results/run_<date>.log (+ results/out/*.svg)
variants/<morceau>/ : a_raw.svg (Verovio brut), b_noxlink.svg (--svg-remove-xlink),
  c_flat.svg (sans <use>/<defs>, voir svg-flatten.py), d.pdf (référence)
scales/ : même morceau en 40/55/70/100/120, en .svg, _flat.svg et .pdf
verovio.koplugin/ : squelette de plugin (bonus), à copier dans /mnt/us/koreader/plugins/
licenses/ : licences Verovio (LGPL-3.0) et polices (OFL)
bin/verovio : binaire dynamique (libstdc++ statique), bin/verovio-static : tout statique (repli)
png/ : rendus sur PC par MuPDF, LunaSVG (crengine), NanoSVG (visionneuse) et rsvg (référence)
TXT
(cd "$ROOT/dist" && rm -f testpack.zip && zip -qr -X testpack.zip testpack -x 'testpack/png/*_rsvg.png')
ls -l "$ROOT/dist/testpack.zip"

# SPDX-License-Identifier: AGPL-3.0-or-later
# Variables communes aux scripts du spike (source ce fichier).
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
EXT="${EXT:-$ROOT/.ext}"                       # dépendances téléchargées (non versionnées)
KOX_TAG="${KOX_TAG:-2026.08}"
VEROVIO_REPO="${VEROVIO_REPO:-https://github.com/rism-digital/verovio}"
VEROVIO_REF="${VEROVIO_REF:-version-6.4.1}"   # tag figé pour reproductibilité (voir RAPPORT.md)
VEROVIO_SRC="$EXT/verovio"
JOBS="${JOBS:-$(nproc)}"

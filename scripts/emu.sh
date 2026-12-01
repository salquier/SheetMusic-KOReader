#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Pilote l'émulateur KOReader (build Linux x86_64 officiel, voir RAPPORT-MVP.md, étape 0) sous Xvfb.
#   scripts/emu.sh start [fichier]     lance Xvfb + KOReader (ouvre le fichier s'il est donné)
#   scripts/emu.sh shot out.png        capture d'écran
#   scripts/emu.sh key <touche>...     envoie des touches (xdotool), ex: Right, Left, Escape
#   scripts/emu.sh tap X Y             clic à (X,Y)
#   scripts/emu.sh stop
# Variables: EMU_W/EMU_H (défaut 930x1240 = Scribe /2), EMU_HOME (profil KOReader isolé).
set -euo pipefail
source "$(dirname "$0")/env.sh"
KO="$EXT/kolinux"
DISP="${EMU_DISPLAY:-:42}"
W="${EMU_W:-930}"; H="${EMU_H:-1240}"
EMU_HOME="${EMU_HOME:-$EXT/emu-home}"
export DISPLAY="$DISP"
case "${1:-}" in
  start)
    shift
    pgrep -f "Xvfb $DISP" >/dev/null || { Xvfb "$DISP" -screen 0 "${W}x${H}x24" >/dev/null 2>&1 & sleep 1; }
    mkdir -p "$EMU_HOME"
    ( cd "$KO" && HOME="$EMU_HOME" EMULATE_READER_W="$W" EMULATE_READER_H="$H" EMULATE_READER_DPI="${EMU_DPI:-150}" \
      SDL_VIDEO_DRIVER=x11 nohup bin/koreader "$@" > "$EMU_HOME/koreader.log" 2>&1 & )
    sleep "${EMU_WAIT:-6}" ;;
  shot) import -window root "$2" ;;
  key) shift; for k in "$@"; do xdotool search --sync --onlyvisible --class "" key --clearmodifiers "$k" 2>/dev/null || xdotool key "$k"; sleep "${EMU_KEYWAIT:-2}"; done ;;
  tap) xdotool mousemove "$2" "$3" click 1; sleep "${EMU_KEYWAIT:-2}" ;;
  stop) pkill -f "^\./luajit \./reader\.lua" || true; pkill -f "^Xvfb $DISP" || true ;;
  *) sed -n 2,9p "$0"; exit 1 ;;
esac

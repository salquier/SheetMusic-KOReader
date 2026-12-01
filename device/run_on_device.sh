#!/bin/sh
# SPDX-License-Identifier: AGPL-3.0-or-later
# Spike Verovio sur Kindle Scribe. À lancer depuis le terminal de KOReader:
#   sh /mnt/us/verovio-spike/run_on_device.sh            (tout le corpus)
#   sh /mnt/us/verovio-spike/run_on_device.sh <fichier>  (un fichier, chemin absolu)
# Résultats: /mnt/us/verovio-spike/results/run_<date>.log et results/out/*.svg
BASE=/mnt/us/verovio-spike
BIN=$BASE/bin/verovio
DATA=$BASE/data
OUT=$BASE/results/out
STAMP=$(date +%Y%m%d_%H%M%S)
LOG=$BASE/results/run_$STAMP.log
mkdir -p "$OUT"
# Même mise en page que les variantes de dist/testpack (écran Scribe 1860x2480 portrait)
LAYOUT="--page-width 1860 --page-height 2480 --scale-to-page-size --footer none --page-margin-left 60 --page-margin-right 60 --page-margin-top 60 --page-margin-bottom 60"

log() { echo "$*" | tee -a "$LOG"; }

now_ms() {
    # date +%s%N n'est pas garanti sous busybox: repli sur /proc/uptime (résolution 10 ms)
    t=$(date +%s%N 2>/dev/null)
    case "$t" in
        *N|"") awk '{printf "%d\n", $1*1000}' /proc/uptime ;;
        *) echo $((t / 1000000)) ;;
    esac
}

run_one() {
    f=$1; s=$2; vbin=${3:-$BIN}
    name=$(basename "$f"); name=${name%.*}
    out=$OUT/${name}_s${s}_$(basename "$vbin").svg
    t0=$(now_ms)
    "$vbin" -r "$DATA" $LAYOUT --scale "$s" -o "$out" "$f" >>"$LOG" 2>&1 &
    pid=$!
    peak=0
    # mémoire résidente maximale (VmHWM), échantillonnée toutes les 50 ms: indicative,
    # sous-estimée si le processus se termine entre deux échantillons
    while kill -0 $pid 2>/dev/null; do
        h=$(awk '/VmHWM/{print $2}' /proc/$pid/status 2>/dev/null)
        [ -n "$h" ] && [ "$h" -gt "$peak" ] && peak=$h
        sleep 0.05 2>/dev/null || sleep 1
    done
    wait $pid; rc=$?
    t1=$(now_ms)
    size=$(wc -c < "$out" 2>/dev/null || echo 0)
    log "RESULT bin=$(basename "$vbin") file=$name scale=$s rc=$rc wall_ms=$((t1 - t0)) peak_rss_kb=$peak svg_bytes=$size"
}

log "=== Verovio spike $STAMP ==="
log "uname: $(uname -a)"
log "cpu: $(grep -m1 -E '^(model name|Processor)' /proc/cpuinfo) | $(grep -m1 -E '^Hardware' /proc/cpuinfo)"
log "cores: $(grep -c ^processor /proc/cpuinfo)"
log "mem: $(grep MemTotal /proc/meminfo)"
log "firmware: $(cat /etc/prettyversion.txt 2>/dev/null | head -1)"
log "verovio: $("$BIN" --version 2>&1)"
log "ldd: $(ldd "$BIN" 2>&1 | tr '\n' ' ')"
log "verovio-static: $("$BASE/bin/verovio-static" --version 2>&1)"
log "glibc: $(ls /lib/libc-*.so /lib/libc.so.6 2>/dev/null | tr '\n' ' ')"

if [ -n "$1" ]; then
    run_one "$1" 100
else
    # 1er passage = démarrage à froid (cache disque vide après copie USB probable)
    for f in "$BASE"/corpus/*; do run_one "$f" 100; done
    # 2e passage à chaud
    for f in "$BASE"/corpus/*; do run_one "$f" 100; done
    # binaire entièrement statique (repli si le dynamique ne démarre pas)
    for f in "$BASE"/corpus/*; do run_one "$f" 100 "$BASE/bin/verovio-static"; done
    # échelles sur un morceau
    for s in 40 55 70 100 120; do run_one "$BASE/corpus/02_piano_menuet.musicxml" "$s"; done
    # avec `time` si disponible (busybox ou shell), pour recoupement
    if command -v time >/dev/null 2>&1; then
        log "--- time (stderr) ---"
        { time "$BIN" -r "$DATA" $LAYOUT -o "$OUT/time_check.svg" "$BASE/corpus/03_ode_joie_duo.mxl" >/dev/null 2>&1 ; } 2>>"$LOG"
    fi
fi
log "=== fin, log: $LOG ==="

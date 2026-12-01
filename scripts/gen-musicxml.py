#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""Génère le corpus MusicXML du spike (mélodies du domaine public, écrites à la main).

Sorties: corpus/musicxml/01_ode_joie.musicxml, 02_piano_menuet.musicxml, 03_ode_joie_piano.mxl
"""
import os, sys, zipfile

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "corpus", "musicxml")
DIV = 4  # divisions par noire
TYPES = {16: "whole", 12: "half", 8: "half", 6: "quarter", 4: "quarter", 2: "eighth", 1: "16th"}
DOTTED = {12, 6, 3}


def note(tok, voice=1, staff=None, chord=False):
    """tok: 'C5:4' (pitch[#|b]octave:durée en 16es) ou 'R:4' pour un silence."""
    p, d = tok.split(":")
    d = int(d)
    x = "<note>"
    if chord:
        x += "<chord/>"
    if p == "R":
        x += "<rest/>"
    else:
        step, rest = p[0], p[1:]
        alter = 1 if rest.startswith("#") else -1 if rest.startswith("b") else 0
        octv = rest.lstrip("#b")
        x += f"<pitch><step>{step}</step>" + (f"<alter>{alter}</alter>" if alter else "") + f"<octave>{octv}</octave></pitch>"
    x += f"<duration>{d}</duration><voice>{voice}</voice><type>{TYPES[d]}</type>"
    if d in DOTTED:
        x += "<dot/>"
    if staff:
        x += f"<staff>{staff}</staff>"
    return x + "</note>"


def seq(s, **kw):
    out = []
    for t in s.split():
        if "+" in t:  # accord: C4+E4+G4:8
            pitches, d = t.split(":")
            for i, p in enumerate(pitches.split("+")):
                out.append(note(f"{p}:{d}", chord=i > 0, **kw))
        else:
            out.append(note(t, **kw))
    return "".join(out)


def score(title, composer, parts):
    head = ('<?xml version="1.0" encoding="UTF-8"?>\n'
            '<!DOCTYPE score-partwise PUBLIC "-//Recordare//DTD MusicXML 4.0 Partwise//EN" '
            '"http://www.musicxml.org/dtds/partwise.dtd">\n'
            f'<score-partwise version="4.0"><work><work-title>{title}</work-title></work>'
            f'<identification><creator type="composer">{composer}</creator>'
            '<rights>Domaine public</rights></identification><part-list>')
    for pid, name, _ in parts:
        head += f'<score-part id="{pid}"><part-name>{name}</part-name></score-part>'
    head += "</part-list>"
    body = ""
    for pid, _, measures in parts:
        body += f'<part id="{pid}">' + "".join(
            f'<measure number="{i+1}">{m}</measure>' for i, m in enumerate(measures)) + "</part>"
    return head + body + "</score-partwise>\n"


def attrs(key, beats, clefs):
    a = f"<attributes><divisions>{DIV}</divisions><key><fifths>{key}</fifths></key>"
    a += f"<time><beats>{beats}</beats><beat-type>4</beat-type></time>"
    if len(clefs) > 1:
        a += f"<staves>{len(clefs)}</staves>"
    for i, (sign, line) in enumerate(clefs):
        a += f'<clef number="{i+1}"><sign>{sign}</sign><line>{line}</line></clef>'
    return a + "</attributes>"


# 1) Ode à la joie (Beethoven), monophonique, ré majeur
ode = ["F#4:4 F#4:4 G4:4 A4:4", "A4:4 G4:4 F#4:4 E4:4", "D4:4 D4:4 E4:4 F#4:4", "F#4:6 E4:2 E4:8",
       "F#4:4 F#4:4 G4:4 A4:4", "A4:4 G4:4 F#4:4 E4:4", "D4:4 D4:4 E4:4 F#4:4", "E4:6 D4:2 D4:8",
       "E4:4 E4:4 F#4:4 D4:4", "E4:4 F#4:2 G4:2 F#4:4 D4:4", "E4:4 F#4:2 G4:2 F#4:4 E4:4", "D4:4 E4:4 A3:8",
       "F#4:4 F#4:4 G4:4 A4:4", "A4:4 G4:4 F#4:4 E4:4", "D4:4 D4:4 E4:4 F#4:4", "E4:6 D4:2 D4:8"]
m = [seq(x) for x in ode]
m[0] = attrs(2, 4, [("G", 2)]) + m[0]
ode_xml = score("Ode à la joie", "Ludwig van Beethoven", [("P1", "Flûte", m)])

# 2) Menuet en sol (Petzold, BWV Anh. 114), début, piano 2 portées, 2 voix
rh = ["D5:4 G4:2 A4:2 B4:2 C5:2", "D5:4 G4:4 G4:4", "E5:4 C5:2 D5:2 E5:2 F#5:2", "G5:4 G4:4 G4:4",
      "C5:4 D5:2 C5:2 B4:2 A4:2", "B4:4 C5:2 B4:2 A4:2 G4:2", "F#4:4 G4:2 A4:2 B4:2 G4:2", "A4:12"]
lh = ["G3+B3:8 A3:4", "B3:12", "C4:12", "B3:12", "A3:12", "G3:12", "D4:4 B3:4 G3:4", "D4:4 D3:2 C4:2 B3:2 A3:2"]
pm = []
for i, (r, l) in enumerate(zip(rh, lh)):
    x = (attrs(1, 3, [("G", 2), ("F", 4)]) if i == 0 else "") + seq(r, voice=1, staff=1)
    x += f"<backup><duration>{3*DIV}</duration></backup>" + seq(l, voice=2, staff=2)
    pm.append(x)
menuet_xml = score("Menuet en sol", "Christian Petzold", [("P1", "Piano", pm)])

# 3) .mxl: Ode à la joie, mélodie + basse sur 2 parties, compressé
bass = ["D3:8 A2:8", "D3:8 A2:8", "D3:8 D3:8", "A2:8 A2:8"] * 2 + ["A2:8 D3:8", "A2:8 D3:8", "A2:8 E3:8", "D3:8 A2:8"] + ["D3:8 A2:8", "D3:8 A2:8", "D3:8 D3:8", "A2:8 D3:8"]
bm = [seq(x) for x in bass]
bm[0] = attrs(2, 4, [("F", 4)]) + bm[0]
duo_xml = score("Ode à la joie (duo)", "Ludwig van Beethoven", [("P1", "Violon", m), ("P2", "Violoncelle", bm)])

os.makedirs(OUT, exist_ok=True)
open(os.path.join(OUT, "01_ode_joie.musicxml"), "w").write(ode_xml)
open(os.path.join(OUT, "02_piano_menuet.musicxml"), "w").write(menuet_xml)
container = ('<?xml version="1.0" encoding="UTF-8"?><container><rootfiles>'
             '<rootfile full-path="score.musicxml" media-type="application/vnd.recordare.musicxml+xml"/>'
             '</rootfiles></container>\n')
with zipfile.ZipFile(os.path.join(OUT, "03_ode_joie_duo.mxl"), "w") as z:
    # le mimetype doit être la première entrée, non compressée
    z.writestr(zipfile.ZipInfo("mimetype", (2020, 1, 1, 0, 0, 0)), "application/vnd.recordare.musicxml")
    for name, data in (("META-INF/container.xml", container), ("score.musicxml", duo_xml)):
        zi = zipfile.ZipInfo(name, (2020, 1, 1, 0, 0, 0)); zi.compress_type = zipfile.ZIP_DEFLATED
        z.writestr(zi, data)
print("ok", sorted(os.listdir(OUT)))

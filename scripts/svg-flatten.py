#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""Aplatit un SVG Verovio pour les moteurs SVG limités (NanoSVG, vieux MuPDF):
 1. remplace chaque <use href="#id"> par une copie du glyphe référencé, puis supprime <defs>;
 2. remplace le <svg class="definition-scale" viewBox=...> imbriqué par un <g transform="scale()">
    (MuPDF 1.23 ignore ce viewBox imbriqué et rend la page zoomée x10);
 3. ajoute stroke="black" aux éléments ayant un stroke-width (Verovio met le trait via CSS
    `stroke:currentColor`, que NanoSVG ignore: lignes de portée, hampes, barres invisibles).
 4. supprime les <g class="... placeholder"> (masqués seulement par CSS visibility:hidden,
    NanoSVG et MuPDF les dessinent sous forme de points parasites).
Résultat: aucun <use>, aucun xlink, aucun viewBox imbriqué. Usage: svg-flatten.py in.svg out.svg
"""
import re
import copy, sys
import xml.etree.ElementTree as ET

SVG = "http://www.w3.org/2000/svg"
XLINK = "http://www.w3.org/1999/xlink"
ET.register_namespace("", SVG)
ET.register_namespace("xlink", XLINK)


def main(src, dst):
    tree = ET.parse(src)
    root = tree.getroot()
    defs = {}
    for d in root.iter(f"{{{SVG}}}defs"):
        for el in d:
            if el.get("id"):
                defs[el.get("id")] = el
    parents = {c: p for p in root.iter() for c in p}
    n = 0
    for use in list(root.iter(f"{{{SVG}}}use")):
        href = use.get(f"{{{XLINK}}}href") or use.get("href") or ""
        ref = defs.get(href.lstrip("#"))
        if ref is None:
            sys.exit(f"référence introuvable: {href}")
        g = ET.Element(f"{{{SVG}}}g")
        tr = use.get("transform", "")
        x, y = use.get("x"), use.get("y")
        if x or y:
            tr = f"{tr} translate({x or 0},{y or 0})".strip()
        if tr:
            g.set("transform", tr)
        for k, v in use.attrib.items():
            if k not in ("transform", "x", "y", "href", f"{{{XLINK}}}href", "width", "height"):
                g.set(k, v)
        for child in ref:  # contenu du glyphe (<path ...>)
            g.append(copy.deepcopy(child))
        parent = parents[use]
        idx = list(parent).index(use)
        parent.remove(use)
        parent.insert(idx, g)
        n += 1
    for d in list(root.iter(f"{{{SVG}}}defs")):
        parents.get(d, root).remove(d)
    # 2. <svg> imbriqués -> <g transform=scale>
    rw = float(re.sub(r"[a-z]+$", "", root.get("width", "0")) or 0)
    rh = float(re.sub(r"[a-z]+$", "", root.get("height", "0")) or 0)
    if not (rw and rh) and root.get("viewBox"):
        _, _, rw, rh = map(float, root.get("viewBox").split())
    for inner in list(root.iter(f"{{{SVG}}}svg")):
        if inner is root or not inner.get("viewBox") or inner.get("width") or inner.get("height"):
            continue
        vx, vy, vw, vh = map(float, inner.get("viewBox").split())
        inner.tag = f"{{{SVG}}}g"
        del inner.attrib["viewBox"]
        inner.set("transform", f"scale({rw / vw:g},{rh / vh:g}) translate({-vx:g},{-vy:g})")
    # 4. placeholders
    parents = {c: p for p in root.iter() for c in p}
    for el in list(root.iter(f"{{{SVG}}}g")):
        if "placeholder" in (el.get("class") or "").split():
            parents[el].remove(el)
    # 3. trait explicite
    color = "black"
    for el in root.iter():
        if el.get("stroke-width") and not el.get("stroke"):
            el.set("stroke", color)
    xml = ET.tostring(root, encoding="unicode")
    # ElementTree conserve la déclaration xmlns:xlink si elle reste utilisée; on vérifie qu'elle ne l'est plus
    assert "<use" not in xml and "href=" not in xml, "il reste des références"
    xml = xml.replace(f' xmlns:xlink="{XLINK}"', "")
    with open(dst, "w", encoding="utf-8") as f:
        f.write('<?xml version="1.0" encoding="UTF-8" standalone="no"?>\n' + xml)
    print(f"{dst}: {n} <use> inlinés", file=sys.stderr)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])

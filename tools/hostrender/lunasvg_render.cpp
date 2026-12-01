// SPDX-License-Identifier: AGPL-3.0-or-later
// Rendu d'un SVG avec LunaSVG v2.3.9 + patches KOReader (moteur SVG de crengine).
// Sans callback texte: les <text> ne sont pas rendus (crengine les fournit sur l'appareil).
// Usage: lunasvg_render in.svg out.png width
#include <lunasvg.h>
#include <cstdio>
#include <cstdlib>
#define STB_IMAGE_WRITE_IMPLEMENTATION
#include "stb_image_write.h"
int main(int argc, char** argv) {
    if (argc < 4) return 2;
    auto doc = lunasvg::Document::loadFromFile(argv[1]);
    if (!doc) { fprintf(stderr, "lunasvg: échec de chargement\n"); return 1; }
    int w = atoi(argv[3]);
    int h = (int)(w * doc->height() / doc->width() + 0.5);
    auto bmp = doc->renderToBitmap(w, h, 0xFFFFFFFF);
    if (!bmp.valid()) { fprintf(stderr, "lunasvg: rendu invalide\n"); return 1; }
    bmp.convertToRGBA();
    return stbi_write_png(argv[2], bmp.width(), bmp.height(), 4, bmp.data(), bmp.stride()) ? 0 : 1;
}

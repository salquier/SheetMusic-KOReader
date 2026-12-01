// SPDX-License-Identifier: AGPL-3.0-or-later
// Rendu d'un SVG avec NanoSVG (commit utilisé par KOReader, visionneuse d'images).
// Usage: nanosvg_render in.svg out.png width
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#define NANOSVG_IMPLEMENTATION
#include "nanosvg.h"
#define NANOSVGRAST_IMPLEMENTATION
#include "nanosvgrast.h"
#define STB_IMAGE_WRITE_IMPLEMENTATION
#include "stb_image_write.h"
int main(int argc, char** argv) {
    if (argc < 4) return 2;
    NSVGimage* img = nsvgParseFromFile(argv[1], "px", 96.0f);
    if (!img) { fprintf(stderr, "nanosvg: échec\n"); return 1; }
    int w = atoi(argv[3]);
    float s = w / img->width;
    int h = (int)(img->height * s + 0.5f);
    unsigned char* buf = malloc((size_t)w * h * 4);
    memset(buf, 255, (size_t)w * h * 4);
    NSVGrasterizer* r = nsvgCreateRasterizer();
    nsvgRasterize(r, img, 0, 0, s, buf, w, h, w * 4);
    // composite sur blanc
    for (long i = 0; i < (long)w * h; i++) {
        unsigned a = buf[i*4+3];
        for (int c = 0; c < 3; c++) buf[i*4+c] = (unsigned char)((buf[i*4+c] * a + 255 * (255 - a)) / 255);
        buf[i*4+3] = 255;
    }
    return stbi_write_png(argv[2], w, h, 4, buf, w * 4) ? 0 : 1;
}

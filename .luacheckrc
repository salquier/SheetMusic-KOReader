-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Configuration luacheck, reprise de celle de KOReader (.luacheckrc de koreader/koreader fea6c1f),
-- avec la longueur de ligne maximale vérifiée (120).
std = "luajit"
unused_args = false
self = false -- self implicite des méthodes
max_line_length = 120
exclude_files = { ".ext/", "build/", "dist/", "tools/" }

globals = {
    "G_reader_settings",
    "G_defaults",
}

ignore = {
    "211/__*", -- variable locale inutilisée nommée __ (convention KOReader : _ est gettext)
    "213/__",  -- variable de boucle inutilisée nommée __
    "231/__",
}

files["spec/*"].std = "+busted"

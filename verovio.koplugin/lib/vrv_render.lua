-- SPDX-License-Identifier: AGPL-3.0-or-later
--[[--
Étape "SVG de Verovio vers document affichable" : interface unique (PLUGIN-MVP.md, hypothèse H1).

Implémentation actuelle : SVG brut + un XHTML qui référence chaque page en image pleine page,
avec un saut de page entre les pages. Le XHTML est ouvert par crengine (fournisseur par défaut
des .html, frontend/document/credocument.lua:1624), qui dessine les SVG avec LunaSVG.
Vérifié dans l'émulateur (docs/emulateur/) : une image par page, réduite pour tenir dans la page,
sans découpage.

Pour brancher plus tard un post-traitement (SVG aplati, PDF...), modifier seulement ce module
et incrémenter FORMAT_VERSION (fait partie de la clé de cache).

Post-traitement des pages SVG (FINITION.md, section 2) : police des textes.
Verovio place chaque syllabe dans son propre <text>, à une abscisse calculée avec les métriques
de Times (data/text/Times.xml) et déclare font-family="Times, serif". crengine dessine ces textes
avec ses propres polices (lunasvgTextToPathsHelper, crengine/src/lvimg.cpp:2019-2072, crengine
a459d92) : il cherche les familles du SVG puis la police du nœud <img>. Sans police "Times", c'est
la police par défaut (Noto Serif) qui sert, environ 20 % plus large : mots et syllabes se touchent.
On met donc en tête FreeSerif (GNU FreeFont, dessin et chasses de Times : écart médian 0,2 %),
livrée avec KOReader (fonts/freefont/) et déjà enregistrée dans crengine
(CreDocument:engineInit, frontend/document/credocument.lua:119-129). Aucun réglage de
l'utilisateur n'est modifié, aucune police n'est ajoutée.
Essayé sans effet : xml:space="preserve" et white-space:pre sur <text> (il n'y a pas d'espace
dans les syllabes, chacune est positionnée seule).

Module pur (io standard seulement), testé par spec/vrv_render_spec.lua.
--]]
local M = {}

M.FORMAT_VERSION = "xhtml-svg-2" -- 2 : police FreeSerif pour les textes (postprocessSvg)
M.DOC_NAME = "score.html"

local function xmlEscape(s)
    return (tostring(s):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;"))
end
M.xmlEscape = xmlEscape

--- Nom de fichier relatif à partir d'un chemin (les pages sont dans le même dossier que le document).
local function basename(p) return p:match("([^/]+)$") or p end

--- Trie les pages par numéro (<prefix>_NNN.svg ; un fichier sans numéro = page 1).
function M.sortPages(pages)
    local function num(p) return tonumber(basename(p):match("_(%d+)%.svg$")) or 0 end
    local t = {}
    for i, p in ipairs(pages) do t[i] = p end
    table.sort(t, function(a, b) return num(a) < num(b) end)
    return t
end

--- Contenu XHTML pour une liste de pages SVG (noms relatifs).
function M.xhtml(pages, title)
    local out = {
        '<?xml version="1.0" encoding="UTF-8"?>',
        '<!DOCTYPE html>',
        '<html xmlns="http://www.w3.org/1999/xhtml"><head><meta charset="UTF-8"/>',
        '<title>' .. xmlEscape(title or "Partition") .. '</title>',
        '<style>',
        'body { margin: 0; padding: 0; }',
        'div.page { page-break-before: always; margin: 0; padding: 0; text-align: center; }',
        'div.page.first { page-break-before: auto; }',
        'img { display: block; margin: 0; padding: 0; width: 100%; }',
        '</style></head><body>',
    }
    for i, p in ipairs(pages) do
        out[#out + 1] = string.format('<div class="page%s"><img src="%s" alt="%d"/></div>',
            i == 1 and " first" or "", xmlEscape(basename(p)), i)
    end
    out[#out + 1] = '</body></html>'
    return table.concat(out, "\n") .. "\n"
end

M.TEXT_FONT = "FreeSerif"

--- Post-traitement d'une page SVG : met M.TEXT_FONT en tête de chaque font-family qui nomme Times
-- (le <svg class="definition-scale"> de Verovio porte font-family="Times, serif").
-- @treturn string svg, number nombre de remplacements
function M.postprocessSvg(svg)
    local n = 0
    local out = svg:gsub('font%-family="([^"]*)"', function(families)
        if families:find(M.TEXT_FONT, 1, true) or not families:find("Times", 1, true) then return nil end
        n = n + 1
        return 'font-family="' .. M.TEXT_FONT .. ", " .. families .. '"'
    end)
    return out, n
end

local function postprocessFile(path)
    local f, err = io.open(path, "r")
    if not f then return nil, err end
    local s = f:read("*a")
    f:close()
    local out, n = M.postprocessSvg(s)
    if n == 0 then return true end
    f, err = io.open(path, "w")
    if not f then return nil, err end
    f:write(out)
    f:close()
    return true
end

--- Construit le document affichable dans `dir` à partir des pages SVG produites par Verovio.
-- @treturn string|nil chemin du document, ou nil + message d'erreur
function M.build(dir, pages, title)
    if not pages or #pages == 0 then return nil, "aucune page SVG" end
    for _, p in ipairs(pages) do
        local ok, err = postprocessFile(p)
        if not ok then return nil, err end
    end
    local path = dir .. "/" .. M.DOC_NAME
    local f, err = io.open(path, "w")
    if not f then return nil, err end
    f:write(M.xhtml(M.sortPages(pages), title))
    f:close()
    return path
end

return M

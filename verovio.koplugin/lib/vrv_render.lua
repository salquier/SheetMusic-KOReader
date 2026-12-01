--[[--
Étape "SVG de Verovio vers document affichable" : interface unique (PLUGIN-MVP.md, hypothèse H1).

Implémentation actuelle : SVG brut + un XHTML qui référence chaque page en image pleine page,
avec un saut de page entre les pages. Le XHTML est ouvert par crengine (fournisseur par défaut
des .html, frontend/document/credocument.lua:1624), qui dessine les SVG avec LunaSVG.
Vérifié dans l'émulateur (docs/emulateur/) : une image par page, réduite pour tenir dans la page,
sans découpage.

Pour brancher plus tard un post-traitement (SVG aplati, PDF...), modifier seulement ce module
et incrémenter FORMAT_VERSION (fait partie de la clé de cache).

Module pur (io standard seulement), testé par spec/vrv_render_spec.lua.
--]]
local M = {}

M.FORMAT_VERSION = "xhtml-svg-1"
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

--- Construit le document affichable dans `dir` à partir des pages SVG produites par Verovio.
-- @treturn string|nil chemin du document, ou nil + message d'erreur
function M.build(dir, pages, title)
    if not pages or #pages == 0 then return nil, "aucune page SVG" end
    local path = dir .. "/" .. M.DOC_NAME
    local f, err = io.open(path, "w")
    if not f then return nil, err end
    f:write(M.xhtml(M.sortPages(pages), title))
    f:close()
    return path
end

return M

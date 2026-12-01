-- SPDX-License-Identifier: AGPL-3.0-or-later
--[[--
Construction de la ligne de commande Verovio. Module pur, testé par spec/vrv_cmdline_spec.lua.

Options vérifiées dans Verovio 6.4.1 (tools/main.cpp, src/options.cpp) :
 - -r <dir>                 dossier des ressources (data/)
 - -a / --all-pages         une page SVG par fichier. Nommage : <out>_001.svg, <out>_002.svg...
                            ou <out>.svg s'il n'y a qu'une page (tools/main.cpp:352-358)
 - -o <fichier>             l'extension est retirée puis ".svg" ajouté (tools/main.cpp:309)
 - --page-width/--page-height + --scale-to-page-size : SVG de exactement W x H px (RAPPORT.md, question 4)
 - --transpose <s>          demi-tons sous forme "-3", "+2" (Transposer::IsValidSemitones,
                            src/transposition.cpp:2080 ; utilisé par TransposeFunctor, src/transposefunctor.cpp:203)
 - --footer none            pas de logo Verovio en pied de page
 - --page-margin-*          marges, en unités Verovio
 - -l warning               niveau de log (défaut "warning", src/options.cpp:937) : les avertissements
                            "[Warning] ..." et erreurs "[Error] ..." vont sur stderr (src/vrv.cpp:110,134)
Le format d'entrée est détecté par Verovio (contenu, ou zip pour .mxl : src/toolkit.cpp:172,307).
--]]
local M = {}

--- Échappement POSIX sh : entoure de quotes simples.
function M.shellQuote(s)
    s = tostring(s)
    if s:match("^[%w%._/%-=+,:]+$") then return s end
    return "'" .. s:gsub("'", "'\\''") .. "'"
end

--- Liste d'arguments (sans le shell) pour graver `input` dans `out_prefix`(.svg / _NNN.svg).
-- p = { bin, data, input, out_prefix, width, height, scale, transpose, margin }
function M.build(p)
    assert(p.bin and p.data and p.input and p.out_prefix, "bin, data, input et out_prefix sont requis")
    assert(tonumber(p.width) and tonumber(p.height), "width et height sont requis")
    local w, h = math.floor(tonumber(p.width)), math.floor(tonumber(p.height))
    local m = tostring(math.floor(tonumber(p.margin) or 60))
    local argv = {
        p.bin,
        "-r", p.data,
        "-l", "warning",
        "--all-pages",
        "--page-width", tostring(w),
        "--page-height", tostring(h),
        "--scale-to-page-size",
        "--scale", tostring(math.floor(tonumber(p.scale) or 100)),
        "--footer", "none",
        "--page-margin-left", m,
        "--page-margin-right", m,
        "--page-margin-top", m,
        "--page-margin-bottom", m,
    }
    local t = math.floor(tonumber(p.transpose) or 0)
    if t ~= 0 then
        -- forme "--opt=val" : getopt_long ne prend pas "-3" pour une nouvelle option
        argv[#argv + 1] = "--transpose=" .. (t > 0 and "+" .. t or tostring(t))
    end
    argv[#argv + 1] = "-o"
    argv[#argv + 1] = p.out_prefix .. ".svg"
    argv[#argv + 1] = p.input
    return argv
end

--- Chaîne shell complète, stderr redirigé vers `stderr_file`, stdout jeté.
function M.toShell(argv, stderr_file)
    local parts = {}
    for i, a in ipairs(argv) do parts[i] = M.shellQuote(a) end
    local cmd = table.concat(parts, " ")
    if stderr_file then
        cmd = cmd .. " >/dev/null 2>" .. M.shellQuote(stderr_file)
    end
    return cmd
end

return M

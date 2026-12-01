-- SPDX-License-Identifier: AGPL-3.0-or-later
--[[--
Réglages globaux du plugin Verovio : valeurs par défaut, préréglages et validation.
Module pur (aucune dépendance KOReader) : testé par spec/vrv_settings_spec.lua.

Les réglages sont enregistrés dans G_reader_settings sous la clé "verovio" (voir main.lua).
--]]
local M = {}

M.SETTINGS_KEY = "verovio"

-- Échelle utile au pupitre : 100 à 130 (RAPPORT.md, question 4). 150 pour les mauvaises vues.
M.SCALE_PRESETS = { 100, 115, 130, 150 }
M.SCALE_MIN, M.SCALE_MAX = 20, 300          -- bornes de l'option --scale de Verovio : 1..1000, on reste raisonnable
M.TRANSPOSE_MIN, M.TRANSPOSE_MAX = -12, 12   -- demi-tons
M.MARGIN_MIN, M.MARGIN_MAX = 0, 300          -- unités Verovio (px SVG avant mise à l'échelle)
M.CACHE_MAX_MIN, M.CACHE_MAX_MAX = 10, 2000  -- taille maximale du cache, en Mo

M.DEFAULTS = {
    scale = 100,
    transpose = 0,
    margin = 60, -- valeur du spike (--page-margin-* 60)
    cache_max_mb = 100, -- FINITION.md, section 3
}

local function clampInt(v, lo, hi, default)
    v = tonumber(v)
    if not v or v ~= v then return default end -- nil ou NaN
    v = math.floor(v + 0.5)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

--- Retourne une copie validée des réglages (valeurs manquantes = défauts, hors bornes = bornées).
function M.normalize(t)
    t = type(t) == "table" and t or {}
    return {
        scale = clampInt(t.scale, M.SCALE_MIN, M.SCALE_MAX, M.DEFAULTS.scale),
        transpose = clampInt(t.transpose, M.TRANSPOSE_MIN, M.TRANSPOSE_MAX, M.DEFAULTS.transpose),
        margin = clampInt(t.margin, M.MARGIN_MIN, M.MARGIN_MAX, M.DEFAULTS.margin),
        cache_max_mb = clampInt(t.cache_max_mb, M.CACHE_MAX_MIN, M.CACHE_MAX_MAX, M.DEFAULTS.cache_max_mb),
    }
end

--- Texte court pour le menu, ex. "+2", "0", "-5".
function M.formatTranspose(n)
    n = tonumber(n) or 0
    if n > 0 then return "+" .. n end
    return tostring(n)
end

return M

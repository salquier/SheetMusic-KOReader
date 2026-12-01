-- SPDX-License-Identifier: AGPL-3.0-or-later
--[[--
Dernière page lue, par fichier source (FINITION.md, section 1, bonus).

La position est rattachée au fichier source (.abc, .musicxml…), pas à l'entrée de cache : elle
survit à une regravure (autre échelle, autre transposition) et au vidage du cache.
Si le nombre de pages a changé (autre échelle), la page est ramenée proportionnellement.

Table de positions : { [chemin source] = { page = n, pages = total, time = os.time() } }.
Module pur, testé par spec/vrv_position_spec.lua. main.lua la stocke dans un LuaSettings.
--]]
local M = {}

M.MAX_ENTRIES = 300 -- au-delà, les positions les plus anciennes sont oubliées

--- Page à afficher dans un document de `new_pages` pages, pour une position {page, pages}.
-- Même nombre de pages : même page. Sinon, position relative conservée. Toujours dans [1, new_pages].
function M.mapPage(page, pages, new_pages)
    page = tonumber(page) or 1
    new_pages = tonumber(new_pages)
    if not new_pages or new_pages < 1 then return page end
    pages = tonumber(pages)
    local n = page
    if pages and pages > 1 and new_pages ~= pages then
        n = math.floor((page - 1) * (new_pages - 1) / (pages - 1) + 0.5) + 1
    end
    if n < 1 then n = 1 end
    if n > new_pages then n = new_pages end
    return n
end

--- Enregistre une position (modifie et retourne `tbl`). Garde au plus MAX_ENTRIES entrées.
function M.remember(tbl, source, page, pages, now)
    tbl = tbl or {}
    if not source or not tonumber(page) then return tbl end
    tbl[source] = { page = tonumber(page), pages = tonumber(pages), time = now or os.time() }
    local n, oldest_key, oldest_time = 0, nil, nil
    for k, v in pairs(tbl) do
        n = n + 1
        local t = type(v) == "table" and tonumber(v.time) or 0
        if not oldest_time or t < oldest_time then oldest_key, oldest_time = k, t end
    end
    if n > M.MAX_ENTRIES and oldest_key then tbl[oldest_key] = nil end
    return tbl
end

--- Page à restaurer pour `source` dans un document de `new_pages` pages, ou nil (rien de mémorisé,
-- ou page 1 : inutile de naviguer).
function M.restore(tbl, source, new_pages)
    local p = tbl and source and tbl[source]
    if type(p) ~= "table" or not tonumber(p.page) then return nil end
    local n = M.mapPage(p.page, p.pages, new_pages)
    if n <= 1 then return nil end
    return n
end

return M

-- SPDX-License-Identifier: AGPL-3.0-or-later
--[[--
Purge du cache des partitions (FINITION.md, section 3).

 - Taille maximale réglable (vrv_settings, cache_max_mb, 100 Mo par défaut).
 - Au-delà, on supprime les entrées les moins récemment ouvertes. La date d'ouverture est écrite
   dans <entrée>/atime.txt à chaque ouverture (gravure ou cache, voir main.lua). À défaut, la date
   de modification de key.txt sert (entrées créées avant cette version).
 - L'entrée ouverte (et toute entrée passée dans `protected`) n'est jamais supprimée.
 - Les dossiers <entrée>.tmp sont ignorés par la purge par taille ; ceux de plus d'une heure sont
   des restes d'une gravure annulée ou interrompue : supprimés au démarrage du plugin.

La sélection (selectLRU, orphanTmp) est pure. scan et les suppressions prennent le module lfs en
paramètre : celui de KOReader (libs/libkoreader-lfs) dans le plugin, LuaFileSystem dans les tests
(spec/vrv_purge_spec.lua). Même API.
--]]
local M = {}

M.ATIME_FILE = "atime.txt"
M.TMP_MAX_AGE = 3600 -- secondes
M.MB = 1024 * 1024

local function readNumber(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    return tonumber(s and s:match("%d+"))
end

--- Note l'ouverture d'une entrée de cache (date d'accès utilisée par la purge).
function M.touch(entry_dir, now)
    local f = io.open(entry_dir .. "/" .. M.ATIME_FILE, "w")
    if not f then return false end
    f:write(tostring(now or os.time()), "\n")
    f:close()
    return true
end

--- Octets occupés par un fichier : blocs alloués si connus (FAT : un cluster minimum), sinon taille.
local function fileBytes(attr)
    if attr.blocks and attr.blocks > 0 then return attr.blocks * 512 end
    return attr.size or 0
end

local function dirBytes(lfs, dir)
    local total = 0
    for name in lfs.dir(dir) do
        if name ~= "." and name ~= ".." then
            local p = dir .. "/" .. name
            local attr = lfs.attributes(p)
            if attr then
                if attr.mode == "directory" then
                    total = total + dirBytes(lfs, p)
                else
                    total = total + fileBytes(attr)
                end
            end
        end
    end
    return total
end

--- Liste les entrées du cache : { name, path, size (octets), atime, mtime, tmp (bool) }.
-- Les fichiers à la racine (last-error.log…) sont ignorés.
function M.scan(lfs, cache_dir)
    local entries = {}
    if lfs.attributes(cache_dir, "mode") ~= "directory" then return entries end
    for name in lfs.dir(cache_dir) do
        local path = cache_dir .. "/" .. name
        if name ~= "." and name ~= ".." and lfs.attributes(path, "mode") == "directory" then
            local mtime = lfs.attributes(path, "modification") or 0
            local e = { name = name, path = path, mtime = mtime, tmp = name:match("%.tmp$") ~= nil }
            e.size = dirBytes(lfs, path)
            e.atime = readNumber(path .. "/" .. M.ATIME_FILE)
                or lfs.attributes(path .. "/key.txt", "modification") or mtime
            table.insert(entries, e)
        end
    end
    return entries
end

--- Entrées à supprimer pour revenir sous max_bytes : les moins récemment ouvertes d'abord.
-- `protected` : ensemble { [path] = true } jamais supprimé (entrée ouverte). Les .tmp ne sont
-- ni comptés ni supprimés ici (voir orphanTmp).
-- @treturn table liste d'entrées à supprimer, number taille totale après suppression
function M.selectLRU(entries, max_bytes, protected)
    protected = protected or {}
    local total = 0
    local candidates = {}
    for _, e in ipairs(entries) do
        if not e.tmp then
            total = total + (e.size or 0)
            if not protected[e.path] then table.insert(candidates, e) end
        end
    end
    table.sort(candidates, function(a, b)
        if a.atime ~= b.atime then return (a.atime or 0) < (b.atime or 0) end
        return a.name < b.name -- ordre stable
    end)
    local victims = {}
    for _, e in ipairs(candidates) do
        if total <= max_bytes then break end
        table.insert(victims, e)
        total = total - (e.size or 0)
    end
    return victims, total
end

--- Dossiers .tmp orphelins : modifiés il y a plus de max_age secondes.
function M.orphanTmp(entries, now, max_age)
    max_age = max_age or M.TMP_MAX_AGE
    local out = {}
    for _, e in ipairs(entries) do
        if e.tmp and (now - (e.mtime or 0)) > max_age then table.insert(out, e) end
    end
    return out
end

local function removeTree(lfs, path)
    local attr = lfs.attributes(path)
    if not attr then return end
    if attr.mode == "directory" then
        for name in lfs.dir(path) do
            if name ~= "." and name ~= ".." then removeTree(lfs, path .. "/" .. name) end
        end
        lfs.rmdir(path)
    else
        os.remove(path)
    end
end
M.removeTree = removeTree

--- Purge par taille. Retourne le nombre d'entrées supprimées et la taille restante (octets).
function M.purge(lfs, cache_dir, max_bytes, protected)
    local victims, total = M.selectLRU(M.scan(lfs, cache_dir), max_bytes, protected)
    for _, e in ipairs(victims) do removeTree(lfs, e.path) end
    return #victims, total
end

--- Supprime les .tmp orphelins. Retourne leur nombre.
function M.cleanTmp(lfs, cache_dir, now, max_age)
    local orphans = M.orphanTmp(M.scan(lfs, cache_dir), now or os.time(), max_age)
    for _, e in ipairs(orphans) do removeTree(lfs, e.path) end
    return #orphans
end

return M

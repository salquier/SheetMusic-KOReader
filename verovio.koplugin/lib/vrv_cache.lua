-- SPDX-License-Identifier: AGPL-3.0-or-later
--[[--
Clé de cache des partitions gravées. Module pur, testé par spec/vrv_cache_spec.lua.

Clé = chemin + taille + mtime du fichier source + toutes les options de rendu
(largeur, hauteur, échelle, transposition, marge, version de Verovio, version du format de rendu).
Le nom du dossier de cache = nom du fichier assaini + 16 hexa (deux FNV-1a 32 bits).
La clé complète est aussi écrite dans le dossier (key.txt) et relue pour écarter toute collision.
--]]
local M = {}

-- Champs d'options inclus dans la clé, dans cet ordre (ordre stable = clé stable).
M.OPTION_FIELDS = { "width", "height", "scale", "transpose", "margin", "verovio_version", "render_version" }

-- FNV-1a 32 bits en arithmétique pure (pas de module bit : marche en Lua 5.1 à 5.4 et LuaJIT).
-- Multiplication modulo 2^32 découpée en 16 bits pour rester exacte en double précision.
local TWO32 = 4294967296
local function mul32(a, b)
    local a_lo, a_hi = a % 65536, math.floor(a / 65536)
    local lo = a_lo * b
    local hi = (a_hi * b) % 65536
    return (lo + hi * 65536) % TWO32
end
local function xor8(a, byte) -- xor sur l'octet de poids faible
    local low = a % 256
    local r, bitv = 0, 1
    local x, y = low, byte
    for _ = 1, 8 do
        if (x % 2) ~= (y % 2) then r = r + bitv end
        x, y, bitv = math.floor(x / 2), math.floor(y / 2), bitv * 2
    end
    return a - low + r
end

function M.fnv1a32(s, seed)
    local h = seed or 2166136261
    for i = 1, #s do
        h = mul32(xor8(h, s:byte(i)), 16777619)
    end
    return h
end

--- Chaîne de clé complète (lisible, écrite dans key.txt).
-- src = { path, size, mtime }, opts = table avec M.OPTION_FIELDS
function M.keyString(src, opts)
    assert(src and src.path, "src.path requis")
    local parts = {
        "path=" .. src.path,
        "size=" .. tostring(src.size),
        "mtime=" .. tostring(src.mtime),
    }
    for _, k in ipairs(M.OPTION_FIELDS) do
        parts[#parts + 1] = k .. "=" .. tostring(opts[k])
    end
    return table.concat(parts, "\n") .. "\n"
end

function M.hash(s)
    return string.format("%08x%08x", M.fnv1a32(s), M.fnv1a32(s, 0x811c9dc5 + 0x1000193 + 7))
end

--- Nom de dossier : "<nom assaini>-<hash>". Le nom aide au débogage, le hash fait la clé.
function M.dirName(src, opts)
    local base = src.path:match("([^/]+)$") or "score"
    base = base:gsub("%.[^.]*$", ""):gsub("[^%w%-_]", "_"):sub(1, 40)
    if base == "" then base = "score" end
    return base .. "-" .. M.hash(M.keyString(src, opts))
end

--- Dossier d'entrée de cache qui contient `path` ("<cache_dir>/<entrée>"), ou nil si `path` n'est
-- pas dans le cache. `path` peut être l'entrée elle-même ou un fichier de l'entrée.
-- Sert à retrouver le fichier source (source.txt) depuis un chemin du cache (main.lua).
function M.entryDir(path, cache_dir)
    if not path or not cache_dir or cache_dir == "" then return nil end
    cache_dir = cache_dir:gsub("/+$", "")
    path = path:gsub("/+$", "")
    if path:sub(1, #cache_dir + 1) ~= cache_dir .. "/" then return nil end
    local entry = path:sub(#cache_dir + 2):match("^([^/]+)")
    if not entry then return nil end
    return cache_dir .. "/" .. entry
end

--- `path` est-il le dossier de cache ou un chemin dedans ?
function M.isInside(path, cache_dir)
    if not path or not cache_dir or cache_dir == "" then return false end
    cache_dir = cache_dir:gsub("/+$", "")
    path = path:gsub("/+$", "")
    return path == cache_dir or path:sub(1, #cache_dir + 1) == cache_dir .. "/"
end

return M

-- SPDX-License-Identifier: AGPL-3.0-or-later
--[[--
Une gravure : lance Verovio, analyse stderr, construit le document via vrv_render, remplit le cache.
N'utilise que io/os (pas d'API KOReader) : s'exécute tel quel dans le sous-processus de
Trapper:dismissableRunInSubprocess (main.lua) et dans les tests (spec/vrv_job_spec.lua).

Disposition d'une entrée de cache <cache>/<dirName>/ :
  page.svg | page_001.svg ...   pages SVG de Verovio
  score.html                    document affichable (vrv_render)
  verovio.log                   stderr complet de Verovio
  key.txt                       clé complète (vrv_cache.keyString), écrite en dernier = marqueur "complet"
  source.txt                    chemin du fichier source (pour regraver depuis le lecteur)
La gravure se fait dans <dir>.tmp, renommé en <dir> à la fin : une gravure annulée (SIGKILL)
ne laisse jamais une entrée incomplète, seulement un .tmp nettoyé à la gravure suivante.
--]]
local Cmdline = require("lib/vrv_cmdline")
local Render = require("lib/vrv_render")
local Stderr = require("lib/vrv_stderr")

local M = {}

local q = Cmdline.shellQuote

local function readFile(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    return s
end
M.readFile = readFile

local function writeFile(path, s)
    local f, err = io.open(path, "w")
    if not f then return nil, err end
    f:write(s)
    f:close()
    return true
end

local function exists(path)
    local f = io.open(path, "r")
    if f then f:close() return true end
    return false
end

--- Entrée de cache valide ? Retourne le chemin du document ou nil.
function M.lookup(dir, key_string)
    local doc = dir .. "/" .. Render.DOC_NAME
    if readFile(dir .. "/key.txt") == key_string and exists(doc) then
        return doc
    end
end

--- Grave. job = { bin, data, input, dir, key_string, title, width, height, scale, transpose, margin }
-- Retourne une table sérialisable :
--   { ok = true, doc = <chemin>, pages = n, log = <stderr>, summary = <texte|nil> }
--   { ok = false, reason = <texte>, log = <stderr> }
function M.run(job)
    local tmp = job.dir .. ".tmp"
    os.execute("rm -rf " .. q(tmp) .. " && mkdir -p " .. q(tmp))
    local logfile = tmp .. "/verovio.log"
    local argv = Cmdline.build{
        bin = job.bin, data = job.data, input = job.input, out_prefix = tmp .. "/page",
        width = job.width, height = job.height, scale = job.scale,
        transpose = job.transpose, margin = job.margin,
    }
    os.execute(Cmdline.toShell(argv, logfile))
    local log = readFile(logfile) or ""
    local parsed = Stderr.parse(log)
    -- Les pages sont celles annoncées par Verovio ("Output written to ...") et présentes sur disque.
    local pages = {}
    for _, p in ipairs(parsed.outputs) do
        if exists(p) then pages[#pages + 1] = p end
    end
    if #pages == 0 then
        os.execute("rm -rf " .. q(tmp))
        return { ok = false, reason = Stderr.failureReason(parsed) or "Verovio n'a produit aucune page.", log = log }
    end
    local doc, err = Render.build(tmp, pages, job.title)
    if not doc then
        os.execute("rm -rf " .. q(tmp))
        return { ok = false, reason = "rendu: " .. tostring(err), log = log }
    end
    writeFile(tmp .. "/source.txt", job.input)
    writeFile(tmp .. "/key.txt", job.key_string)
    os.execute("rm -rf " .. q(job.dir) .. " && mv " .. q(tmp) .. " " .. q(job.dir))
    local final_doc = job.dir .. "/" .. Render.DOC_NAME
    if not exists(final_doc) then
        return { ok = false, reason = "impossible de remplir le cache " .. job.dir, log = log }
    end
    return { ok = true, doc = final_doc, pages = #pages, log = log, summary = Stderr.summary(parsed) }
end

return M

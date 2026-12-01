-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Test d'intégration : gravure réelle avec un binaire Verovio de l'hôte.
-- VEROVIO_BIN et VEROVIO_DATA (défauts : build/native/verovio et .ext/verovio/data, voir scripts/build-native.sh).
-- Ignoré si le binaire est absent.
local Job = require("lib/vrv_job")
local Cache = require("lib/vrv_cache")

local bin = os.getenv("VEROVIO_BIN") or "build/native/verovio"
local data = os.getenv("VEROVIO_DATA") or ".ext/verovio/data"
local have_bin = io.open(bin, "r")
if have_bin then have_bin:close() end

local function tmpdir()
    local d = os.tmpname(); os.remove(d); os.execute("mkdir -p " .. d)
    return d
end
local function job(input, dir, over)
    local j = { bin = bin, data = data, input = input, dir = dir, key_string = "k:" .. input .. "\n",
                title = "t", width = 930, height = 1240, scale = 100, transpose = 0, margin = 60 }
    for k, v in pairs(over or {}) do j[k] = v end
    return j
end

local d = have_bin and describe or pending
d("vrv_job.run (Verovio réel)", function()
    local root
    before_each(function() root = tmpdir() end)
    after_each(function() os.execute("rm -rf " .. root) end)

    it("grave une page, remplit le cache, et lookup le retrouve", function()
        local dir = root .. "/air"
        local r = Job.run(job("corpus/abc/01_air_simple.abc", dir, { width = 1860, height = 2480 }))
        assert.is_true(r.ok, r.reason)
        assert.equal(1, r.pages)
        assert.equal(dir .. "/score.html", r.doc)
        assert.equal(dir .. "/score.html", Job.lookup(dir, "k:corpus/abc/01_air_simple.abc\n"))
        assert.is_nil(Job.lookup(dir, "autre clé\n"))
        assert.is_nil(io.open(dir .. ".tmp")) -- dossier temporaire renommé
        assert.equal("corpus/abc/01_air_simple.abc", Job.readFile(dir .. "/source.txt"))
    end)

    it("grave plusieurs pages, dans l'ordre", function()
        local dir = root .. "/long"
        local r = Job.run(job("corpus/abc/04_long.abc", dir, { scale = 150 }))
        assert.is_true(r.ok, r.reason)
        assert.is_true(r.pages > 1)
        local html = Job.readFile(r.doc)
        local _, n = html:gsub("<img ", "")
        assert.equal(r.pages, n)
        assert.truthy(html:find('src="page_001.svg".-src="page_002.svg"'))
    end)

    it("remonte l'avertissement ABC multi-voix", function()
        local r = Job.run(job("corpus/abc/02_deux_voix.abc", root .. "/2v"))
        assert.is_true(r.ok, r.reason)
        assert.truthy(r.summary and r.summary:find("multi%-voix"))
    end)

    it("grave MusicXML, MXL et transpose", function()
        for _, f in ipairs({ "corpus/musicxml/01_ode_joie.musicxml", "corpus/musicxml/03_ode_joie_duo.mxl" }) do
            local r = Job.run(job(f, root .. "/x" .. #f, { transpose = -3 }))
            assert.is_true(r.ok, f .. ": " .. tostring(r.reason))
        end
    end)

    it("échoue proprement sur un fichier invalide, sans laisser d'entrée", function()
        local bad = root .. "/bad.mei"
        local f = io.open(bad, "w"); f:write("ceci n'est pas une partition"); f:close()
        local dir = root .. "/bad"
        local r = Job.run(job(bad, dir))
        assert.is_false(r.ok)
        assert.is_string(r.reason)
        assert.is_nil(Job.lookup(dir, "k:" .. bad .. "\n"))
        assert.is_nil(io.open(dir .. ".tmp/score.html"))
    end)

    it("la clé de cache du plugin est cohérente avec lookup", function()
        local src = { path = "corpus/abc/01_air_simple.abc", size = 1, mtime = 2 }
        local opts = { width = 930, height = 1240, scale = 100, transpose = 0, margin = 60,
                       verovio_version = "v", render_version = "r" }
        local dir = root .. "/" .. Cache.dirName(src, opts)
        local r = Job.run(job(src.path, dir, { key_string = Cache.keyString(src, opts) }))
        assert.is_true(r.ok)
        assert.equal(r.doc, Job.lookup(dir, Cache.keyString(src, opts)))
    end)
end)

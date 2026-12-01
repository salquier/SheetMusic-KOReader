-- SPDX-License-Identifier: AGPL-3.0-or-later
local Purge = require("lib/vrv_purge")
local lfs = require("lfs")

local MB = Purge.MB

local function e(name, size, atime, extra)
    local t = { name = name, path = "/c/" .. name, size = size, atime = atime, mtime = atime,
                tmp = name:match("%.tmp$") ~= nil }
    for k, v in pairs(extra or {}) do t[k] = v end
    return t
end
local function names(list)
    local t = {}
    for i, x in ipairs(list) do t[i] = x.name end
    return t
end

describe("vrv_purge.selectLRU", function()
    it("ne supprime rien sous la limite", function()
        local v, total = Purge.selectLRU({ e("a", 30 * MB, 1), e("b", 30 * MB, 2) }, 100 * MB)
        assert.same({}, v)
        assert.equal(60 * MB, total)
    end)
    it("supprime les moins récemment ouvertes jusqu'à repasser sous la limite", function()
        local entries = { e("recent", 40 * MB, 30), e("vieux", 40 * MB, 10), e("moyen", 40 * MB, 20),
                          e("tres_vieux", 10 * MB, 5) }
        local v, total = Purge.selectLRU(entries, 100 * MB)
        assert.same({ "tres_vieux", "vieux" }, names(v))
        assert.equal(80 * MB, total)
    end)
    it("ne supprime jamais l'entrée protégée (ouverte), même la plus ancienne", function()
        local entries = { e("ouverte", 60 * MB, 1), e("b", 30 * MB, 2), e("c", 30 * MB, 3) }
        local v, total = Purge.selectLRU(entries, 70 * MB, { ["/c/ouverte"] = true })
        assert.same({ "b", "c" }, names(v)) -- 120 -> 90 -> 60 Mo, "ouverte" gardée
        assert.equal(60 * MB, total)
        -- l'entrée protégée seule dépasse la limite : on s'arrête sans la toucher
        v = Purge.selectLRU({ e("ouverte", 200 * MB, 1), e("b", 1 * MB, 2) }, 100 * MB, { ["/c/ouverte"] = true })
        assert.same({ "b" }, names(v))
    end)
    it("ignore les dossiers .tmp (ni comptés ni supprimés)", function()
        local v, total = Purge.selectLRU({ e("x.tmp", 500 * MB, 1), e("a", 10 * MB, 2) }, 100 * MB)
        assert.same({}, v)
        assert.equal(10 * MB, total)
    end)
end)

describe("vrv_purge.orphanTmp", function()
    it("ne retient que les .tmp de plus d'une heure", function()
        local now = 100000
        local entries = { e("a.tmp", 1, now - 7200), e("b.tmp", 1, now - 60), e("c", 1, now - 99999) }
        assert.same({ "a.tmp" }, names(Purge.orphanTmp(entries, now)))
    end)
end)

describe("vrv_purge sur disque", function()
    local root
    local function mkentry(name, bytes, atime)
        local d = root .. "/" .. name
        lfs.mkdir(d)
        local f = io.open(d .. "/page.svg", "w"); f:write(string.rep("x", bytes)); f:close()
        if atime then Purge.touch(d, atime) end
        return d
    end
    before_each(function()
        root = os.tmpname(); os.remove(root); lfs.mkdir(root)
    end)
    after_each(function() os.execute("rm -rf '" .. root .. "'") end)

    it("scan mesure les entrées et lit atime.txt", function()
        mkentry("a", 10000, 111)
        local f = io.open(root .. "/last-error.log", "w"); f:write("x"); f:close() -- ignoré
        local list = Purge.scan(lfs, root)
        assert.equal(1, #list)
        assert.equal("a", list[1].name)
        assert.equal(111, list[1].atime)
        assert.is_true(list[1].size >= 10000)
    end)
    it("purge supprime la plus ancienne, garde l'entrée ouverte", function()
        local open_dir = mkentry("ouverte", 50000, 1)
        mkentry("vieille", 50000, 2)
        mkentry("recente", 50000, 3)
        local n = Purge.purge(lfs, root, 120000, { [open_dir] = true })
        assert.equal(1, n)
        assert.is_nil(lfs.attributes(root .. "/vieille"))
        assert.truthy(lfs.attributes(open_dir))
        assert.truthy(lfs.attributes(root .. "/recente"))
    end)
    it("cleanTmp supprime les .tmp anciens et garde les récents", function()
        mkentry("x.tmp", 10)
        mkentry("y.tmp", 10)
        mkentry("z", 10)
        lfs.touch(root .. "/x.tmp", 1000, 1000) -- très ancien
        assert.equal(1, Purge.cleanTmp(lfs, root, os.time()))
        assert.is_nil(lfs.attributes(root .. "/x.tmp"))
        assert.truthy(lfs.attributes(root .. "/y.tmp"))
        assert.truthy(lfs.attributes(root .. "/z"))
    end)
end)

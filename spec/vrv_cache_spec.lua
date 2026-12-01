local Cache = require("lib/vrv_cache")

local src = { path = "/mnt/us/Partitions/Au clair.abc", size = 340, mtime = 1764600000 }
local opts = { width = 1860, height = 2480, scale = 100, transpose = 0, margin = 60,
               verovio_version = "Verovio 6.4.1-fbe8f46", render_version = "xhtml-svg-1" }
local function with(t, k, v)
    local r = {}
    for kk, vv in pairs(t) do r[kk] = vv end
    r[k] = v
    return r
end

describe("vrv_cache", function()
    it("FNV-1a 32 bits : vecteurs de référence", function()
        -- valeurs de référence FNV-1a 32 (http://www.isthe.com/chongo/tech/comp/fnv/)
        assert.equal(0x811c9dc5, Cache.fnv1a32(""))
        assert.equal(0xe40c292c, Cache.fnv1a32("a"))
        assert.equal(0xbf9cf968, Cache.fnv1a32("foobar"))
    end)
    it("est stable", function()
        assert.equal(Cache.dirName(src, opts), Cache.dirName(src, opts))
        assert.matches("^Au_clair%-%x+$", Cache.dirName(src, opts))
        assert.equal(16, #Cache.hash("x"))
    end)
    it("change si le fichier source change (chemin, taille, mtime)", function()
        local d = Cache.dirName(src, opts)
        assert.not_equal(d, Cache.dirName(with(src, "path", "/mnt/us/autre.abc"), opts))
        assert.not_equal(d, Cache.dirName(with(src, "size", 341), opts))
        assert.not_equal(d, Cache.dirName(with(src, "mtime", 1764600001), opts))
    end)
    it("change pour chaque option de rendu", function()
        local d = Cache.dirName(src, opts)
        local changes = { width = 2480, height = 1860, scale = 115, transpose = -2, margin = 40,
                          verovio_version = "Verovio 6.5.0", render_version = "xhtml-svg-2" }
        for k, v in pairs(changes) do
            assert.not_equal(d, Cache.dirName(src, with(opts, k, v)), "option " .. k)
        end
    end)
    it("la clé lisible contient tous les champs", function()
        local k = Cache.keyString(src, opts)
        for _, f in ipairs(Cache.OPTION_FIELDS) do assert.truthy(k:find(f .. "=", 1, true), f) end
        assert.truthy(k:find("path=/mnt/us/Partitions/Au clair.abc", 1, true))
    end)
end)

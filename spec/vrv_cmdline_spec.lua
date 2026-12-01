-- SPDX-License-Identifier: AGPL-3.0-or-later
local Cmdline = require("lib/vrv_cmdline")

local base = {
    bin = "/p/bin/verovio", data = "/p/data", input = "/mnt/us/Partitions/air.abc",
    out_prefix = "/c/air-1234.tmp/page", width = 1860, height = 2480, scale = 115, transpose = 0, margin = 60,
}
local function copy(t, over)
    local r = {}
    for k, v in pairs(t) do r[k] = v end
    for k, v in pairs(over or {}) do r[k] = v end
    return r
end
local function index(argv, x)
    for i, a in ipairs(argv) do if a == x then return i end end
end

describe("vrv_cmdline.build", function()
    it("produit la mise en page du spike, toutes les pages", function()
        local a = Cmdline.build(base)
        assert.equal("/p/bin/verovio", a[1])
        assert.equal("/p/data", a[index(a, "-r") + 1])
        assert.truthy(index(a, "--all-pages"))
        assert.truthy(index(a, "--scale-to-page-size"))
        assert.equal("1860", a[index(a, "--page-width") + 1])
        assert.equal("2480", a[index(a, "--page-height") + 1])
        assert.equal("115", a[index(a, "--scale") + 1])
        assert.equal("none", a[index(a, "--footer") + 1])
        for _, side in ipairs({ "left", "right", "top", "bottom" }) do
            assert.equal("60", a[index(a, "--page-margin-" .. side) + 1])
        end
        assert.equal("/c/air-1234.tmp/page.svg", a[index(a, "-o") + 1])
        assert.equal("/mnt/us/Partitions/air.abc", a[#a]) -- fichier d'entrée en dernier
    end)
    it("n'ajoute --transpose que si non nul, au format demi-tons signé", function()
        local function tr(n)
            for _, x in ipairs(Cmdline.build(copy(base, { transpose = n }))) do
                local v = x:match("^%-%-transpose=(.*)$")
                if v then return v end
            end
        end
        assert.is_nil(tr(0))
        assert.equal("+2", tr(2))
        assert.equal("-3", tr(-3))
        assert.equal("+12", tr(12))
    end)
    it("arrondit les dimensions d'écran", function()
        local a = Cmdline.build(copy(base, { width = 1859.7, height = 2480.2 }))
        assert.equal("1859", a[index(a, "--page-width") + 1])
    end)
    it("exige les paramètres obligatoires", function()
        assert.has_error(function() Cmdline.build(copy(base, { input = false })) end)
        assert.has_error(function() Cmdline.build(copy(base, { width = "x" })) end)
    end)
end)

describe("vrv_cmdline.shellQuote / toShell", function()
    it("laisse les chemins simples tels quels", function()
        assert.equal("/mnt/us/a_b-c.abc", Cmdline.shellQuote("/mnt/us/a_b-c.abc"))
    end)
    it("protège espaces, quotes et métacaractères", function()
        assert.equal("'/mnt/us/Mes partitions/l'\\''air.abc'", Cmdline.shellQuote("/mnt/us/Mes partitions/l'air.abc"))
        assert.equal("'$(rm -rf /)'", Cmdline.shellQuote("$(rm -rf /)"))
    end)
    it("redirige stderr vers le journal et jette stdout", function()
        local s = Cmdline.toShell({ "/b/verovio", "a b" }, "/c/x.log")
        assert.equal("/b/verovio 'a b' >/dev/null 2>/c/x.log", s)
    end)
    it("la commande produite passe réellement par sh sans être cassée", function()
        local p = io.popen(Cmdline.toShell({ "printf", "%s|", "Mes partitions/l'air.abc", "$HOME" }))
        local out = p:read("*a"); p:close()
        assert.equal("Mes partitions/l'air.abc|$HOME|", out)
    end)
end)

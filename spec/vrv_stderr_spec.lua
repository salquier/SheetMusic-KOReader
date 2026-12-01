-- SPDX-License-Identifier: AGPL-3.0-or-later
local Stderr = require("lib/vrv_stderr")

-- Sortie réelle de Verovio 6.4.1 sur corpus/abc/02_deux_voix.abc (forme), plus une ligne "Output".
local sample = table.concat({
    "[Warning] ABC import: Multi-voice music is not supported",
    "[Warning] ABC import: Multi-voice music is not supported",
    "[Warning] ABC import: Tempo definitions are only partially supported",
    "Output written to /c/x.tmp/page_001.svg.",
    "Output written to /c/x.tmp/page_002.svg.",
}, "\n") .. "\n"

describe("vrv_stderr.parse", function()
    it("classe avertissements, erreurs et pages", function()
        local r = Stderr.parse(sample)
        assert.equal(3, #r.warnings)
        assert.equal(0, #r.errors)
        assert.same({ "/c/x.tmp/page_001.svg", "/c/x.tmp/page_002.svg" }, r.outputs)
    end)
    it("gère erreurs, lignes inconnues, CRLF et nil", function()
        local r = Stderr.parse("[Error] Unable to load\r\nThe file 'x' could not be opened.\n\n")
        assert.same({ "Unable to load" }, r.errors)
        assert.same({ "The file 'x' could not be opened." }, r.other)
        assert.equal("Unable to load", Stderr.failureReason(r))
        assert.same({ warnings = {}, errors = {}, outputs = {}, other = {} }, Stderr.parse(nil))
    end)
    it("garde un point dans le nom de fichier", function()
        local r = Stderr.parse("Output written to /c/a.b/page.svg.\n")
        assert.same({ "/c/a.b/page.svg" }, r.outputs)
    end)
end)

describe("vrv_stderr.summary", function()
    it("traduit le multi-voix ABC une seule fois et compte le reste", function()
        local s = Stderr.summary(Stderr.parse(sample))
        assert.truthy(s:find("multi%-voix"))
        local _, n = s:gsub("multi%-voix", "")
        assert.equal(1, n)
        assert.truthy(s:find("1 autre%(s%) avertissement"))
    end)
    it("ne dérange pas l'utilisateur pour des avertissements bénins", function()
        assert.is_nil(Stderr.summary(Stderr.parse("[Warning] ABC import: Information field R is ignored\n")))
    end)
    it("conseille une échelle plus petite si la justification est compressée", function()
        local s = Stderr.summary(Stderr.parse("[Warning] Justification is highly compressed (ratio 0.7)\n"))
        assert.truthy(s:find("échelle plus petite"))
    end)
    it("ne dit rien si tout va bien", function()
        assert.is_nil(Stderr.summary(Stderr.parse("Output written to /c/p.svg.\n")))
    end)
    it("signale les erreurs", function()
        assert.truthy(Stderr.summary(Stderr.parse("[Error] boom\n")):find("1 erreur"))
    end)
end)

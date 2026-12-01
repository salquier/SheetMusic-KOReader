-- SPDX-License-Identifier: AGPL-3.0-or-later
local Position = require("lib/vrv_position")

describe("vrv_position", function()
    it("même nombre de pages : même page", function()
        assert.equal(3, Position.mapPage(3, 6, 6))
    end)
    it("nombre de pages changé : position relative, bornée", function()
        assert.equal(1, Position.mapPage(1, 6, 3))
        assert.equal(3, Position.mapPage(6, 6, 3))   -- dernière page reste la dernière
        assert.equal(2, Position.mapPage(3, 5, 3))   -- milieu reste au milieu
        assert.equal(4, Position.mapPage(4, nil, 4)) -- total inconnu : même page
        assert.equal(2, Position.mapPage(9, 9, 2))
        assert.equal(1, Position.mapPage(0, 1, 5))
    end)
    it("remember puis restore, par fichier source", function()
        local t = Position.remember(nil, "/p/a.abc", 4, 6, 10)
        Position.remember(t, "/p/b.abc", 2, 2, 11)
        assert.equal(4, Position.restore(t, "/p/a.abc", 6))
        assert.equal(2, Position.restore(t, "/p/a.abc", 3))
        assert.equal(2, Position.restore(t, "/p/b.abc", 2))
        assert.is_nil(Position.restore(t, "/p/c.abc", 3))   -- inconnu
        assert.is_nil(Position.restore(t, "/p/a.abc", 1))   -- page 1 : rien à faire
        assert.is_nil(Position.restore(nil, "/p/a.abc", 3))
    end)
    it("oublie les positions les plus anciennes au-delà de MAX_ENTRIES", function()
        local saved = Position.MAX_ENTRIES
        Position.MAX_ENTRIES = 2
        local t = Position.remember(nil, "a", 2, 3, 1)
        Position.remember(t, "b", 2, 3, 2)
        Position.remember(t, "c", 2, 3, 3)
        Position.MAX_ENTRIES = saved
        assert.is_nil(t.a)
        assert.truthy(t.b and t.c)
    end)
end)

-- SPDX-License-Identifier: AGPL-3.0-or-later
--[[--
Analyse de la sortie d'erreur (stderr) de Verovio. Module pur, testé par spec/vrv_stderr_spec.lua.

Formats produits par Verovio 6.4.1 :
 - "[Warning] <message>"            src/vrv.cpp:134 (LogWarning)
 - "[Error] <message>"              src/vrv.cpp:110 (LogError)
 - "Output written to <fichier>."   tools/main.cpp:368, une ligne par page SVG
 - autres messages fatals de tools/main.cpp, ex. "The file '...' could not be opened."
--]]
local M = {}

-- Avertissements connus, traduits en message court pour l'utilisateur.
M.KNOWN = {
    { pattern = "Multi%-voice music is not supported",
      text = "ABC multi-voix non supporté par Verovio : les voix sont mises bout à bout sur une portée." },
    { pattern = "No key signature in data",
      text = "Pas d'armure dans le fichier : la transposition suppose do majeur." },
    { pattern = "Justification is highly compressed",
      text = "Mise en page très serrée : essayez une échelle plus petite." },
}

--- Retourne { warnings = {...}, errors = {...}, outputs = {...}, other = {...} }.
function M.parse(text)
    local r = { warnings = {}, errors = {}, outputs = {}, other = {} }
    if not text then return r end
    for line in (text .. "\n"):gmatch("([^\n]*)\n") do
        line = line:gsub("\r$", "")
        local w = line:match("^%[Warning%]%s*(.-)%s*$")
        local e = line:match("^%[Error%]%s*(.-)%s*$")
        local o = line:match("^Output written to (.-)%.%s*$")
        if w then
            table.insert(r.warnings, w)
        elseif e then
            table.insert(r.errors, e)
        elseif o then
            table.insert(r.outputs, o)
        elseif line:match("%S") then
            table.insert(r.other, line)
        end
    end
    return r
end

--- Message court pour l'utilisateur (nil si rien à signaler).
-- Seuls les avertissements connus (M.KNOWN) et les erreurs déclenchent un message : les autres
-- (champ ABC ignoré, détails de justification...) restent dans le journal, sinon l'utilisateur
-- verrait une notice à chaque ouverture.
function M.summary(r)
    local lines, seen, n_other = {}, {}, 0
    for _, w in ipairs(r.warnings) do
        local known
        for _, k in ipairs(M.KNOWN) do
            if w:find(k.pattern) then
                known = true
                if not seen[k] then
                    seen[k] = true
                    table.insert(lines, k.text)
                end
            end
        end
        if not known then n_other = n_other + 1 end
    end
    if #r.errors > 0 then
        table.insert(lines, string.format("%d erreur(s) de Verovio.", #r.errors))
    end
    if #lines == 0 then return nil end
    if n_other > 0 then
        table.insert(lines, string.format("(+ %d autre(s) avertissement(s) dans le journal)", n_other))
    end
    return table.concat(lines, "\n")
end

--- Première raison d'échec lisible (erreur Verovio, ou ligne inconnue).
function M.failureReason(r)
    return r.errors[1] or r.other[1] or r.warnings[1]
end

return M

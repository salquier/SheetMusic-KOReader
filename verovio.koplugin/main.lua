--[[--
Squelette de plugin (bonus du spike, NON fonctionnel en l'état sur appareil réel tant que
RAPPORT.md "à tester à la main" n'est pas validé).

Flux: Gestionnaire de fichiers > appui long sur un .abc > "Ouvrir avec…" > Verovio.
Le binaire est appelé via io.popen, le SVG est écrit dans un cache, puis ouvert par
ReaderUI:showReader() (fournisseur par défaut des .svg: crengine/LunaSVG).

API vérifiées dans koreader/koreader (fea6c1f, 2026-12-01):
 - DocumentRegistry:addAuxProvider{provider_name, provider, order}   frontend/document/documentregistry.lua:55
 - FileManager appelle self[provider.provider]:isFileTypeSupported(file) et :openFile(file)
                                                                      frontend/apps/filemanager/filemanager.lua:1504,1630
 - ReaderUI:showReader(file)                                         frontend/apps/reader/readerui.lua:616
 - util.shell_escape, util.makePath, util.splitFilePathName           frontend/util.lua
 - DataStorage:getDataDir()                                          datastorage.lua:16
 - self.path (dossier du plugin) fourni par PluginLoader             frontend/pluginloader.lua:107
--]]
local DataStorage = require("datastorage")
local DocumentRegistry = require("document/documentregistry")
local InfoMessage = require("ui/widget/infomessage")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local Screen = require("device").screen
local logger = require("logger")
local util = require("util")
local _ = require("gettext")

local SUPPORTED = { abc = true, musicxml = true, mxl = true, xml = false, mei = true, krn = true }

local Verovio = WidgetContainer:extend{
    name = "verovio",
    fullname = _("Verovio (partitions)"),
    scale = 100, -- voir RAPPORT.md, question 4
}

function Verovio:init()
    -- Le binaire et data/ minimal sont attendus dans le dossier du plugin.
    self.bin = self.path .. "/bin/verovio"
    self.data = self.path .. "/data"
    self.cache_dir = DataStorage:getDataDir() .. "/cache/verovio"
    DocumentRegistry:addAuxProvider({
        provider_name = self.fullname,
        provider = self.name,
        order = 50, -- rang dans le dialogue "Ouvrir avec…"
        disable_file = false,
        disable_type = false,
    })
end

function Verovio:isFileTypeSupported(file)
    return SUPPORTED[util.getFileNameSuffix(file):lower()] == true
end

function Verovio:engrave(file)
    util.makePath(self.cache_dir)
    local __, name = util.splitFilePathName(file)
    local out = string.format("%s/%s_%d.svg", self.cache_dir, name, self.scale)
    local cmd = util.shell_escape({
        self.bin, "-r", self.data,
        "--page-width", tostring(Screen:getWidth()), "--page-height", tostring(Screen:getHeight()),
        "--scale-to-page-size", "--scale", tostring(self.scale),
        "--footer", "none", "-o", out, file,
    }) .. " 2>&1"
    logger.dbg("Verovio:", cmd)
    -- io.popen est bloquant: acceptable pour un spike. Pour le plugin, utiliser
    -- Trapper:dismissablePopen (frontend/ui/trapper.lua) ou un sous-processus.
    local p = io.popen(cmd, "r")
    if not p then return nil, "io.popen a échoué" end
    local log = p:read("*a")
    p:close()
    if util.fileExists(out) then return out end
    return nil, log
end

function Verovio:openFile(file)
    local msg = InfoMessage:new{ text = _("Gravure en cours…") }
    UIManager:show(msg)
    UIManager:forceRePaint()
    local out, err = self:engrave(file)
    UIManager:close(msg)
    if not out then
        UIManager:show(InfoMessage:new{ text = _("Échec Verovio:\n") .. tostring(err) })
        return
    end
    -- Limites connues (RAPPORT.md): première page seulement (pas de --all-pages ici),
    -- et le SVG brut s'affiche mal avec MuPDF: on laisse le fournisseur par défaut (crengine).
    local ReaderUI = require("apps/reader/readerui")
    ReaderUI:showReader(out)
end

return Verovio

--[[--
Plugin Verovio : grave les partitions (ABC, MusicXML, MXL, MEI, Humdrum) avec Verovio
et les ouvre comme un document multi-pages dans le lecteur.

Toute la logique testable est dans lib/ (modules purs, voir spec/). Ce fichier ne fait que la colle
avec KOReader. API vérifiées dans koreader/koreader fea6c1f (lignes de ce commit) :

Ouverture par appui simple (PLUGIN-MVP.md, section 1)
 - DocumentRegistry:addProvider(ext, mimetype, provider, weight)  frontend/document/documentregistry.lua:31
   => filetype_provider[ext] = true : hasProvider(file) est vrai, le gestionnaire de fichiers affiche
      le fichier (file_filter, frontend/apps/filemanager/filemanager.lua:143).
 - Un fournisseur qui a un champ `order` est traité comme "auxiliaire" (documentregistry.lua:91-104) :
   FileManager:openFile appelle alors self[provider.provider]:openFile(file)  filemanager.lua:1616-1631
   (de même depuis le lecteur : frontend/apps/filemanager/filemanagerutil.lua:507-514).
   Notre fournisseur a donc `order` et `provider = "verovio"` = nom du module plugin
   (FileManager:registerModule, filemanager.lua:379).
 - Ceux qui appellent openDocument() sur notre fournisseur (CoverBrowser, BookInfo) passent par un
   pcall(provider.new, ...) (documentregistry.lua:239) : notre `new` lève une erreur, sans effet.
 - "Ouvrir avec…" : les fournisseurs auxiliaires sont proposés si isFileTypeSupported(file)
   (filemanager.lua:1499-1508). On ne répond vrai que pour .xml (MusicXML non compressé souvent nommé
   .xml) : pour nos extensions enregistrées, le dialogue nous liste déjà (sinon doublon).

Sous-processus (section 3)
 - Trapper:wrap(func)                                   frontend/ui/trapper.lua:42
 - Trapper:dismissableRunInSubprocess(task, widget)     trapper.lua:500 : fork, annulation par appui
   sur le message (kill(-pid) du groupe de processus, base/ffi/util.lua:484, setpgid ligne 404).

Lecteur
 - ReaderUI:showReader(file, provider, seamless, forced, after_open_callback)  readerui.lua:616
 - ReaderUI:switchDocument(new_file, seamless, after_open_callback)           readerui.lua:969
 - after_open_callback appelé avec l'instance ReaderUI après ReaderReady      readerui.lua:525
 - ReaderUI:getCurrentPage()                                                  readerui.lua:1009
 - DataStorage:getDataDir()                                                   datastorage.lua
 - self.path (dossier du plugin) fourni par PluginLoader                      frontend/pluginloader.lua:248
--]]
local DataStorage = require("datastorage")
local DocumentRegistry = require("document/documentregistry")
local Event = require("ui/event")
local InfoMessage = require("ui/widget/infomessage")
local Trapper = require("ui/trapper")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local util = require("util")
local _ = require("gettext")
local T = require("ffi/util").template

local Cache = require("lib/vrv_cache")
local Cmdline = require("lib/vrv_cmdline")
local Job = require("lib/vrv_job")
local Render = require("lib/vrv_render")
local Settings = require("lib/vrv_settings")
local Stderr = require("lib/vrv_stderr")

local PROVIDER_KEY = "verovio"
local PROVIDER_NAME = _("Verovio (partitions)")

-- Extensions ouvertes par appui simple, avec un type MIME (utilisé pour OPDS, documentregistry.lua:43).
local EXTENSIONS = {
    { "abc", "text/vnd.abc" },
    { "musicxml", "application/vnd.recordare.musicxml+xml" },
    { "mxl", "application/vnd.recordare.musicxml" },
    { "mei", "application/mei+xml" },
    { "krn", "text/x-humdrum" },
}
-- Extensions proposées seulement dans "Ouvrir avec…".
local OPEN_WITH_ONLY = { xml = true }

-- Fournisseur enregistré une seule fois (le module est chargé une fois, init() à chaque FM/lecteur).
local provider = {
    provider = PROVIDER_KEY,
    provider_name = PROVIDER_NAME,
    order = 50, -- rang parmi les fournisseurs auxiliaires dans "Ouvrir avec…"
    new = function() error("verovio: pas un document, ouvert par le plugin") end,
}
if not DocumentRegistry.known_providers[PROVIDER_KEY] then
    for __, e in ipairs(EXTENSIONS) do
        DocumentRegistry:addProvider(e[1], e[2], provider, 100)
    end
end

local verovio_version_cache -- mémoïsé pour la session

local Verovio = WidgetContainer:extend{
    name = PROVIDER_KEY,
    fullname = PROVIDER_NAME,
}

function Verovio:init()
    self.bin = self.path .. "/bin/verovio"
    self.data = self.path .. "/data"
    self.cache_dir = DataStorage:getDataDir() .. "/cache/verovio"
    self.bin_error = self:checkBinary()
    if self.bin_error then
        logger.warn("Verovio:", self.bin_error)
    end
    if self.ui and self.ui.menu then
        self.ui.menu:registerToMainMenu(self)
    end
end

--- nil si tout va bien, sinon un message clair (affiché à l'ouverture d'une partition).
function Verovio:checkBinary()
    if lfs.attributes(self.bin, "mode") ~= "file" then
        return T(_("Binaire Verovio introuvable :\n%1"), self.bin)
    end
    local perms = lfs.attributes(self.bin, "permissions") or ""
    if perms:sub(3, 3) ~= "x" then
        -- Le zip ou la copie a pu perdre le bit exécutable : on tente une fois de le remettre.
        os.execute("chmod +x " .. Cmdline.shellQuote(self.bin))
        perms = lfs.attributes(self.bin, "permissions") or ""
        if perms:sub(3, 3) ~= "x" then
            return T(_("Le binaire Verovio n'est pas exécutable :\n%1\n(chmod +x a échoué)"), self.bin)
        end
    end
    if lfs.attributes(self.data .. "/Bravura.xml", "mode") ~= "file" then
        return T(_("Ressources Verovio incomplètes :\n%1"), self.data)
    end
end

--- Version de Verovio (fait partie de la clé de cache). Lue dans bin/verovio.version (écrit par
-- scripts/package-plugin.sh), sinon demandée au binaire une fois par session.
function Verovio:getVersion()
    if verovio_version_cache then return verovio_version_cache end
    local v = Job.readFile(self.path .. "/bin/verovio.version")
    if not v then
        local p = io.popen(Cmdline.shellQuote(self.bin) .. " --version 2>/dev/null")
        if p then v = p:read("*a"); p:close() end
    end
    v = v and v:match("[^\n]*%d[^\n]*") or "inconnue"
    verovio_version_cache = v
    return v
end

function Verovio:readSettings()
    return Settings.normalize(G_reader_settings:readSetting(Settings.SETTINGS_KEY))
end

function Verovio:saveSettings(t)
    G_reader_settings:saveSetting(Settings.SETTINGS_KEY, Settings.normalize(t))
end

-- Appelé par "Ouvrir avec…" (filemanager.lua:1504).
function Verovio:isFileTypeSupported(file)
    return OPEN_WITH_ONLY[util.getFileNameSuffix(file):lower()] == true
end

-- Appelé par le gestionnaire de fichiers / l'historique (filemanager.lua:1630, filemanagerutil.lua:513).
function Verovio:openFile(file)
    Trapper:wrap(function() self:openScore(file) end)
end

--- Le document ouvert dans le lecteur est-il une de nos partitions gravées ? Retourne sa source.
function Verovio:currentScoreSource()
    local doc = self.ui and self.ui.document
    if not doc or not doc.file then return end
    if doc.file:sub(1, #self.cache_dir + 1) ~= self.cache_dir .. "/" then return end
    local dir = doc.file:match("^(.*)/[^/]+$")
    local src = dir and Job.readFile(dir .. "/source.txt")
    return src
end

local function showMessage(text, timeout)
    UIManager:show(InfoMessage:new{ text = text, timeout = timeout })
end

--- Grave (ou reprend du cache) puis ouvre. Doit tourner dans Trapper:wrap.
-- goto_page : page à rouvrir (changement de réglage pendant la lecture).
function Verovio:openScore(file, goto_page)
    if self.bin_error then
        showMessage(self.bin_error)
        return
    end
    local attr = lfs.attributes(file)
    if not attr or attr.mode ~= "file" then
        showMessage(T(_("Fichier introuvable :\n%1"), file))
        return
    end
    local Screen = require("device").screen
    local s = self:readSettings()
    -- Taille de page = taille d'écran au moment de l'ouverture (getWidth/getHeight tiennent compte
    -- de la rotation courante).
    local opts = {
        width = Screen:getWidth(), height = Screen:getHeight(),
        scale = s.scale, transpose = s.transpose, margin = s.margin,
        verovio_version = self:getVersion(), render_version = Render.FORMAT_VERSION,
    }
    local src = { path = file, size = attr.size, mtime = attr.modification }
    local key_string = Cache.keyString(src, opts)
    local dir = self.cache_dir .. "/" .. Cache.dirName(src, opts)
    local doc = Job.lookup(dir, key_string)
    local summary
    if doc then
        logger.info("Verovio: cache", dir)
        summary = Stderr.summary(Stderr.parse(Job.readFile(dir .. "/verovio.log")))
    else
        util.makePath(self.cache_dir)
        local name = select(2, util.splitFilePathName(file))
        local job = {
            bin = self.bin, data = self.data, input = file, dir = dir, key_string = key_string,
            title = name, width = opts.width, height = opts.height,
            scale = opts.scale, transpose = opts.transpose, margin = opts.margin,
        }
        logger.info("Verovio:", Cmdline.toShell(Cmdline.build{
            bin = job.bin, data = job.data, input = file, out_prefix = dir .. ".tmp/page",
            width = job.width, height = job.height, scale = job.scale,
            transpose = job.transpose, margin = job.margin }))
        local completed, res = Trapper:dismissableRunInSubprocess(function()
            return Job.run(job)
        end, T(_("Gravure en cours…\n%1\n\n(toucher pour annuler)"), name))
        if not completed then
            showMessage(_("Gravure annulée."), 3)
            return
        end
        if type(res) ~= "table" then
            showMessage(_("Échec de la gravure (sous-processus)."))
            return
        end
        if res.log and res.log ~= "" then
            logger.info("Verovio stderr:\n" .. res.log)
        end
        if not res.ok then
            local f = io.open(self.cache_dir .. "/last-error.log", "w")
            if f then f:write(res.log or ""); f:close() end
            showMessage(T(_("Échec de Verovio :\n%1\n\nJournal : %2"),
                tostring(res.reason), self.cache_dir .. "/last-error.log"))
            return
        end
        doc, summary = res.doc, res.summary
    end
    self:showDocument(doc, goto_page, summary and (summary .. "\n" .. T(_("Journal : %1"), dir .. "/verovio.log")))
end

function Verovio:showDocument(doc, goto_page, notice)
    local function after_open(ui)
        if goto_page and ui and ui.document then
            local n = math.min(goto_page, ui.document:getPageCount() or goto_page)
            if n > 1 then ui:handleEvent(Event:new("GotoPage", n)) end
        end
        if notice then showMessage(notice, 6) end
    end
    if self.ui and self.ui.document then
        self.ui:switchDocument(doc, nil, after_open)
    else
        local ReaderUI = require("apps/reader/readerui")
        ReaderUI:showReader(doc, nil, nil, nil, after_open)
    end
end

--- Après un changement de réglage : regraver la partition ouverte et revenir à la même page.
function Verovio:onSettingsChanged()
    local src = self:currentScoreSource()
    if not src then return end
    local page = self.ui:getCurrentPage()
    Trapper:wrap(function() self:openScore(src, page) end)
end

function Verovio:clearCache()
    if self:currentScoreSource() then
        showMessage(_("Fermez d'abord la partition ouverte : elle est dans le cache."))
        return
    end
    os.execute("rm -rf " .. Cmdline.shellQuote(self.cache_dir))
    showMessage(_("Cache des partitions vidé."), 3)
end

function Verovio:spin(title, value, vmin, vmax, step, apply)
    local SpinWidget = require("ui/widget/spinwidget")
    UIManager:show(SpinWidget:new{
        title_text = title,
        value = value, value_min = vmin, value_max = vmax,
        value_step = step, value_hold_step = step * 5,
        precision = "%d",
        callback = function(spin) apply(spin.value) end,
    })
end

function Verovio:updateSetting(field, value, touchmenu_instance)
    local s = self:readSettings()
    if s[field] == value then return end
    s[field] = value
    self:saveSettings(s)
    if touchmenu_instance then touchmenu_instance:updateItems() end
    self:onSettingsChanged()
end

function Verovio:addToMainMenu(menu_items)
    local scale_items = {}
    for __, v in ipairs(Settings.SCALE_PRESETS) do
        table.insert(scale_items, {
            text = tostring(v),
            radio = true,
            checked_func = function() return self:readSettings().scale == v end,
            callback = function(tmi) self:updateSetting("scale", v, tmi) end,
        })
    end
    table.insert(scale_items, {
        text_func = function()
            local cur = self:readSettings().scale
            for __, v in ipairs(Settings.SCALE_PRESETS) do
                if v == cur then return _("Autre…") end
            end
            return T(_("Autre… (%1)"), cur)
        end,
        checked_func = function()
            local cur = self:readSettings().scale
            for __, v in ipairs(Settings.SCALE_PRESETS) do if v == cur then return false end end
            return true
        end,
        keep_menu_open = true,
        callback = function(tmi)
            self:spin(_("Échelle Verovio"), self:readSettings().scale, Settings.SCALE_MIN, Settings.SCALE_MAX, 5,
                function(v) self:updateSetting("scale", v, tmi) end)
        end,
    })
    menu_items.verovio = {
        text = PROVIDER_NAME,
        sorting_hint = "more_tools",
        sub_item_table = {
            {
                text_func = function() return T(_("Échelle : %1"), self:readSettings().scale) end,
                sub_item_table = scale_items,
            },
            {
                text_func = function()
                    local t = Settings.formatTranspose(self:readSettings().transpose)
                    return T(_("Transposition : %1 demi-ton(s)"), t)
                end,
                keep_menu_open = true,
                callback = function(tmi)
                    self:spin(_("Transposition (demi-tons)"), self:readSettings().transpose,
                        Settings.TRANSPOSE_MIN, Settings.TRANSPOSE_MAX, 1,
                        function(v) self:updateSetting("transpose", v, tmi) end)
                end,
            },
            {
                text_func = function() return T(_("Marges : %1"), self:readSettings().margin) end,
                keep_menu_open = true,
                callback = function(tmi)
                    self:spin(_("Marges (unités Verovio, 4 côtés)"), self:readSettings().margin,
                        Settings.MARGIN_MIN, Settings.MARGIN_MAX, 10,
                        function(v) self:updateSetting("margin", v, tmi) end)
                end,
                separator = true,
            },
            {
                text = _("Vider le cache des partitions"),
                keep_menu_open = true,
                callback = function() self:clearCache() end,
            },
            {
                text = _("À propos / état"),
                keep_menu_open = true,
                callback = function()
                    showMessage(T(_("Verovio %1\nBinaire : %2\nÉtat : %3\nCache : %4"),
                        self.bin_error and "?" or self:getVersion(), self.bin,
                        self.bin_error or _("OK"), self.cache_dir))
                end,
            },
        },
    }
end

return Verovio

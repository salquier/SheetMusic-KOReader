# Question for the KOReader maintainers (draft, not posted)

Target: GitHub Discussions of koreader/koreader, category "Q&A" or "Development".
Code references below are to koreader `fea6c1f`.

---

**Title:** Plugin that converts a file type, then opens the result: is using `order` on an `addProvider()` provider OK?

Hi,

I'm writing a plugin that opens sheet music files (`.abc`, `.musicxml`, `.mxl`, `.mei`, `.krn`). On tap, it runs an external converter (Verovio) in a subprocess (`Trapper:dismissableRunInSubprocess`), writes the pages as SVG plus an XHTML wrapper in a cache folder, and opens that wrapper with `ReaderUI:showReader()` (crengine). So the plugin is not a document engine: it converts, then hands over to an existing engine.

What I need:
1. the files are listed in the file browser without "Show unsupported files";
2. a single tap opens them through the plugin (no "Open with…" dialog);
3. the same from History and "Open last document".

What I currently do: I register one provider table for each extension with `DocumentRegistry:addProvider(ext, mimetype, provider, 100)` (`frontend/document/documentregistry.lua:31`), and that table has an `order` field:

```lua
local provider = {
    provider = "verovio",          -- plugin module name
    provider_name = "Verovio",
    order = 50,
    new = function() error("not a document") end,
}
DocumentRegistry:addProvider("abc", "text/vnd.abc", provider, 100)
```

- `addProvider()` sets `filetype_provider[ext]`, so `hasProvider()` is true and the file browser shows the files (`filemanager.lua:143`).
- Because the provider has `order`, `FileManager:openFile()` treats it as auxiliary and calls `self[provider.provider]:openFile(file)` (`filemanager.lua:1616-1638`), and so does `filemanagerutil.openFile()` from the reader (`filemanagerutil.lua:499-522`).
- Callers that really want a document (CoverBrowser, Book information) go through `openDocument()`, which wraps `provider.new` in a `pcall` (`documentregistry.lua:239`), so they just get "not readable by engine".

It works, but it relies on `order` meaning "auxiliary" for a provider registered with `addProvider()`, while `addAuxProvider()` (`documentregistry.lua:55`, used by ArchiveViewer with `order = 40`) is the documented way to register an auxiliary provider. With `addAuxProvider()` alone, the files stay hidden unless the user enables "Show unsupported files" (`hasProvider()` excludes auxiliary providers by default, `documentregistry.lua:63-85`), and a tap only reaches the plugin after the user has picked it once in "Open with…" with "Always use this engine for this file type".

Questions:
1. Is this use of `order` on an `addProvider()` provider acceptable, or likely to break? Is there an intended API for "plugin that handles a file type by converting it" (listed + single tap), or would you accept a small change for it (for example an option of `addAuxProvider()` that also sets `filetype_provider` for given extensions)?
2. Related: with "Start with: last file", `reader.lua:282-285` calls `ReaderUI:showReader(last_file)` before plugins are loaded, so for such a file the user gets "File … is not supported." Is there a recommended way for a plugin to handle this case, or should a converter plugin avoid having its source file as `lastfile`?

Thanks!

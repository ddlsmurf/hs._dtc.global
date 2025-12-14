--- === hs._dtc.global ===
---
--- Store values across lua configuration reloads, but not persisted
--- to disk. Restarting hammerspoon will lose those values.
---
--- Unswappable values must be strings, and some effort is made to
--- keep them out of swap files, and to zero agressively collected
--- values

local USERDATA_TAG = "hs._dtc.global"
local module = require(USERDATA_TAG .. ".internal")

-- Register documentation if available
local basePath = package.searchpath(USERDATA_TAG, package.path)
if basePath then
    basePath = basePath:match("^(.+)/init.lua$")
    if basePath and require("hs.fs").attributes(basePath .. "/docs.json") then
        require("hs.doc").registerJSONFile(basePath .. "/docs.json")
    end
end

return module;

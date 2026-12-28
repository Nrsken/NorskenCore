---@meta

---@class NorskenCore
---@field L table<string, string> the strings in the picked language
---@field GUIFrame KajiGUIWindow? set by each addon
---@field MyGUID string the player's, never secret
---@field OPTIONS_IN_COMBAT boolean? set by an addon whose window opens in combat

-- What NorskenCore_Icons lists and finds
---@class NorskenCore.IconEntry
---@field texture number|string
---@field name string
---@field search string? lowercase text a search matches

-- Every spell icon with its names, saved for the build and language it was made on
---@class NorskenCore.SpellIcons
---@field build string
---@field locale string
---@field icons number[]
---@field names string[] the first spell's name, shown in the tooltip
---@field texts string[] every spell's lowercase name, which a search matches

---@class NorskenCore.IconCache
---@field spellBook NorskenCore.IconEntry[]
---@field files string[]
---@field fileIDs (number|string)[] each file's ID, its path when the game doesn't know it
---@field spells NorskenCore.SpellIcons

---@class NorskenCore.ModuleBase
---@field SetEnabledState fun(self: NorskenCore.ModuleBase, state: boolean)
---@field db table
---@field Defaults table? profile defaults; ModulePrototype:OnInitialize registers a namespace for them
---@field dbKey string? the profile key the settings used to sit under, when it isn't the module name
---@field namespace AceDBObject-3.0? the module's own namespace inside NorskenUIDB
---@field IsEnabled fun(self: NorskenCore.ModuleBase): boolean
---@field SetEnabledState fun(self: NorskenCore.ModuleBase, state: boolean)

---What Core:EmbedEvents gives a table that isn't a module
---@class NorskenCore.EventOwner : AceEvent-3.0, NorskenUnitEvents

---@class AceModule : NorskenCore.ModuleBase
---@field ApplySettings fun(self: AceModule, part: NorskenCore.Apply, ...: any)
---@field UpdateDB? fun(self: AceModule) points db at the active profile, on a module with saved settings

---@class RestrictedModule : NorskenCore.ModuleBase, AceEvent-3.0

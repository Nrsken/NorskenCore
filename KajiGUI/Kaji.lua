---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji

--[[
# KajiGUI

NorskenCore's GUI, windows, sidebars, pages, cards and widgets on one theme. Each addon gets its own
instance from NewAddon as addon.GUI, so no two share a theme or state

## Example

addon.GUI:RegisterPage('general', {
    build = function(page)
        page:Card(L['Options'], 'all'):Row(40):Checkbox(L['Enable'], { value = db.Enabled })
    end,
})
]]

local CreateFrame = CreateFrame
local UIParent = UIParent
local Mixin = Mixin

-- Shared by every instance, each file adding methods re-declares this class on its own local
-- The fields below are the instance's own data, which the methods read through self
---@class KajiGUIInstanceMixin
Kaji.InstanceMixin = {}
local InstanceMixin = Kaji.InstanceMixin

-- Every premade card registers itself here, Page.lua builds them by name
Kaji.premadeCards = {}

---Creates an addon's own GUI instance, its theme saved in what store returns
---@param store (fun(): table?)? nil keeps the default theme
---@param classColorProvider fun(): ColorMixin? the class color for class mode
---@param defaultPreset (string|number[])? a preset or an accent the baseline takes on
---@return KajiGUIInstance
function Kaji:New(store, classColorProvider, defaultPreset)
    ---@type KajiGUIInstance
    local instance = Mixin({}, InstanceMixin)
    instance._storeAccessor = store
    instance.classColorProvider = classColorProvider

    -- Open dropdowns move here, made now as anchors use them without the window ever opening
    local overlay = CreateFrame('Frame', nil, UIParent)
    overlay:SetAllPoints(UIParent)
    overlay:SetFrameStrata('FULLSCREEN_DIALOG') -- Below TOOLTIP so item tooltips draw over the list
    overlay:SetFrameLevel(200) -- Above prompts at level 100
    overlay:EnableMouse(false)
    instance.overlay = overlay

    instance:_InitTheme(defaultPreset)
    instance:_InitPool()

    return instance
end

---@class NorskenCore
local Core = select(2, ...)

--[[
What an icon style and its sub elements start from, and a saved look seeded and read through them
]]

local setmetatable = setmetatable
local CopyTable = CopyTable
local select = select
local pairs = pairs
local type = type

-- Every new icon starts from this, then owns its full style
---@type NorskenCore.IconStyle
Core.ICON_STYLE_TEMPLATE = {
    Width = 40,
    Height = 40,
    KeepAspectRatio = false,
    Color = { 1, 1, 1, 1 },
    Desaturate = false,
    IconSource = 'auto',
    IconShow = true,
    Tooltip = false,
    Alpha = 1,
    DrawSwipe = true,
    Reverse = false,
    DrawEdge = false,
    SwipeColor = { 0, 0, 0, 0.7 },
    ShowGCD = false,
    HideCountdown = true,
    DispelIcon = false,
    DispelIconSize = 10,
    -- Nil is the top right corner, { AnchorFrom, AnchorTo, XOffset, YOffset } moves it
    DispelIconPosition = nil,
    -- The cooldown's own number follows recovery-rate buffs like the action bar, %p doesn't
    TimerText = {
        UseGlobalFont = true,
        FontFace = 'Expressway',
        FontSize = 15,
        FontOutline = 'OUTLINE',
        Color = { 1, 1, 1, 1 },
        AnchorTo = 'CENTER',
        XOffset = 0,
        YOffset = 0,
    },
}

Core.SUBREGION_TEMPLATES = {
    text = {
        type = 'text',
        Enabled = true,
        Text = '%p',
        UseGlobalFont = true,
        FontFace = 'Expressway',
        FontOutline = 'OUTLINE',
        FontShadow = {
            Enabled = false,
            Color = { 0, 0, 0, 1 },
            OffsetX = 1,
            OffsetY = -1
        },
        FontSize = 15,
        Color = { 1, 1, 1, 1 },
        -- %p/%t take the shared Duration Text colors over Color
        GlobalTimeColor = false,
        TimeFormat = 'global',
        PrecisionBelow = 3,
        Precision = 1,
        -- Power and stats as auto, decimals, abbreviate, large, breakup or percent (power only)
        NumberFormat = 'auto',
        Decimals = 1,
        HideZero = true,     -- %s
        NameFormat = 'full', -- %n as full, initial or upper
        -- %n in custom (the text's Color), class or theme
        NameColor = 'custom',
        Rotation = 'NONE',
        Justify = 'AUTO',
        WidthMode = 'auto',
        FixedWidth = 64,
        WordWrap = true,
        Position = {
            AnchorFrom = 'AUTO',
            AnchorTo = 'CENTER',
            XOffset = 0,
            YOffset = 0
        },
    },
    border = {
        type = 'border',
        Enabled = true,
        Color = { 0, 0, 0, 1 },
        Size = 1,
        Offset = 0,
    },
    -- The aura border art in the aura's dispel type color, a weapon enchant's in its Color
    auratype = {
        type = 'auratype',
        Enabled = true,
        ShowHelpful = true,
        ShowHarmful = true,
        DispelUntyped = false,
        Alpha = 1,
    },
    tick = {
        type = 'tick',
        Enabled = true,
        Color = { 0, 0, 0, 1 },
        Placement = 'auto',
        Placements = '50',
        Thickness = 1,
        AutoLength = true,
        Length = 10,
    },
    tint = {
        type = 'tint',
        Enabled = true,
        -- A statusbar texture, empty is a flat color
        Texture = '',
        -- Covers what's under it instead of adding to it
        Solid = false,
        -- Custom, indicator (the caller's color) or dispel (the aura's type)
        ColorMode = 'custom',
        Color = { 1, 1, 1, 0.4 },
        DispelUntyped = false,
    },
    glow = {
        type = 'glow',
        Enabled = false,
        Type = 'modern',
        ColorMode = 'default',
        Color = { 0.95, 0.95, 0.32, 1 },
        Lines = 8,
        Frequency = 0.25,
        Length = 10,
        Thickness = 2,
        Border = true,
        StartAnim = true,
    },
}

---A new sub element of a type, changed by each overrides table in turn
---@param kind 'text'|'border'|'auratype'|'tick'|'tint'|'glow'
---@param ... table<string, any>? overrides, later ones win
---@return NorskenCore.SubElement
function Core:NewSubRegion(kind, ...)
    local element = CopyTable(Core.SUBREGION_TEMPLATES[kind])
    for i = 1, select('#', ...) do
        local overrides = select(i, ...)
        if overrides then
            for key, value in pairs(overrides) do
                element[key] = type(value) == 'table' and CopyTable(value) or value
            end
        end
    end

    return element
end

---@class AuraGroupSeed
---@field timer table<string, any>? overrides for the time text
---@field stacks table<string, any>? overrides for the stacks text
---@field font table<string, any>? overrides for both texts
---@field auraType table<string, any>? an aura type texture with these overrides
---@field caster number? the trigger a caster name text reads

---A new aura group's 1px border, time in the middle and stacks in the corner
---@param look AuraGroupSeed
---@return NorskenCore.SubElement[]
function Core:DefaultAuraGroupSubRegions(look)
    local list = { Core:NewSubRegion('border') }
    if look.auraType then
        list[2] = Core:NewSubRegion('auratype', look.auraType)
    end
    list[#list + 1] = Core:NewSubRegion('text', {
            FontSize = 18,
        },
        look.font,
        look.timer)
    list[#list + 1] = Core:NewSubRegion('text', {
            Text = '%s',
            FontSize = 14,
            Position = {
                AnchorFrom = 'AUTO',
                AnchorTo = 'BOTTOMRIGHT',
                XOffset = 0,
                YOffset = 2
            },
        },
        look.font,
        look.stacks)
    if look.caster then
        list[#list + 1] = Core:NewSubRegion('text', {
            Text = '%' .. look.caster .. '.casterName',
            FontSize = 10,
            CasterClassColor = true,
            -- A long name is cut at the icon's edge
            WidthMode = 'fixed',
            FixedWidth = 48,
            WordWrap = false,
            Position = {
                AnchorFrom = 'AUTO',
                AnchorTo = 'TOP',
                XOffset = 0,
                YOffset = -2
            },
        })
    end
    return list
end

---A saved style read through its template, so keys added since it was saved have a value
---@generic T : table
---@param saved table<string, any>
---@param template T
---@return T
function Core:ReadStyle(saved, template)
    return setmetatable({}, {
        ---@param key string
        __index = function(_, key)
            local value = saved[key]
            if value == nil then
                return template[key]
            end
            return value
        end,
    })
end

---An aura group's settings ready to draw or edit, its elements seeded and style read
---Seeded rather than a default, since AceDB would put a deleted element back
---@param db NorskenCore.AuraGroupLook
---@param seed fun(): AuraGroupSeed for a group with no elements yet
---@return NorskenCore.IconStyle style
function Core:PrepareAuraGroup(db, seed)
    if not db.SubRegions then
        db.SubRegions = Core:DefaultAuraGroupSubRegions(seed())
    end
    return Core:ReadStyle(db.Style, Core.ICON_STYLE_TEMPLATE)
end

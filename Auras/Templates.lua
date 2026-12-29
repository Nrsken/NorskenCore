---@class NorskenCore
local Core = select(2, ...)
local GLOBAL_MEDIA = Core.GLOBAL_MEDIA

--[[
What an icon style and its sub elements start from, and a saved look seeded and read through them
]]

local setmetatable = setmetatable
local tremove = table.remove
local CopyTable = CopyTable
local tonumber = tonumber
local ipairs = ipairs
local select = select
local abs = math.abs
local pairs = pairs
local type = type

-- Every new icon starts from this, then owns its full style
---@type NorskenCore.IconStyle
Core.ICON_STYLE_TEMPLATE = {
    Width = 40,
    Height = 40,
    KeepAspectRatio = false,
    UseGlobalZoom = true,
    Zoom = Core:GetSharedDefaults().globalMedia.IconZoom,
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
        FontFace = GLOBAL_MEDIA,
        FontSize = 15,
        FontOutline = GLOBAL_MEDIA,
        Color = { 1, 1, 1, 1 },
        AnchorTo = 'CENTER',
        XOffset = 0,
        YOffset = 0,
    },
}

-- The glow's is built by a call, which the checker can't follow into a type
---@class NorskenCore.SubRegionTemplates
---@field glow NorskenCore.GlowSettings
Core.SUBREGION_TEMPLATES = {
    text = {
        type = 'text',
        Enabled = true,
        Text = '%p',
        FontFace = GLOBAL_MEDIA,
        FontOutline = GLOBAL_MEDIA,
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
        -- %dotted and %enemies turn this color once every enemy has the debuff
        UseAllDottedColor = true,
        AllDottedColor = { 0.16, 1, 0.24, 1 },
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
        BoundTo = 'none', -- 'frame' or another text's place in the list as a string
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
    glow = Core:NewGlowSettings({ type = 'glow' }),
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

-- The one zoom there was before it became a setting
local OLD_GLOBAL_ZOOM = 0.3

---Give styles saved before Use Global Zoom the toggle, on for one still at the old zoom
---@param saved table any save, its styles are found at every depth
function Core:UpgradeIconZoom(saved)
    if type(saved.Zoom) == 'number' and saved.UseGlobalZoom == nil then
        -- A slider saves 0.3 as 0.29999998
        saved.UseGlobalZoom = abs(saved.Zoom - OLD_GLOBAL_ZOOM) < 0.001
    end
    for _, value in pairs(saved) do
        if type(value) == 'table' then
            Core:UpgradeIconZoom(value)
        end
    end
end

---A saved table given every key its template has, a wrongly typed one the template's too
---@param saved table<string, any>
---@param template table<string, any>
function Core:ConformTable(saved, template)
    for key, value in pairs(template) do
        local have = saved[key]
        if type(value) == 'table' then
            if type(have) ~= 'table' then
                saved[key] = CopyTable(value)
            else
                Core:ConformTable(have, value)
            end
        elseif type(have) ~= type(value) then
            saved[key] = value
        end
    end
end

---Complete each sub element from its kind's template, dropping one no template knows
---@param subRegions table[]
function Core:ConformSubRegions(subRegions)
    for i = #subRegions, 1, -1 do
        local element = subRegions[i]
        local template = type(element) == 'table' and Core.SUBREGION_TEMPLATES[element.type]
        if template then
            Core:ConformTable(element, template)
        else
            tremove(subRegions, i)
        end
    end
    for _, element in ipairs(subRegions) do
        local boundTo = element.BoundTo
        if element.type == 'text' and boundTo ~= 'none' and boundTo ~= 'frame' then
            local target = subRegions[tonumber(boundTo)]
            if not target or target == element or target.type ~= 'text' then
                element.BoundTo = 'frame'
            end
        end
    end
end

---An aura group's settings ready to draw or edit, elements seeded or filled, style read
---Seeded rather than a default, since AceDB would put a deleted element back
---@param db NorskenCore.AuraGroupLook
---@param seed fun(): AuraGroupSeed for a group with no elements yet
---@return NorskenCore.IconStyle style
function Core:PrepareAuraGroup(db, seed)
    if type(db.SubRegions) ~= 'table' then
        db.SubRegions = Core:DefaultAuraGroupSubRegions(seed())
    end
    -- An import can carry an element missing keys its template has
    Core:ConformSubRegions(db.SubRegions)
    return Core:ReadStyle(db.Style, Core.ICON_STYLE_TEMPLATE)
end

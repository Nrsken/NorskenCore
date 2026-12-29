---@class NorskenCore
local Core = select(2, ...)
local L = Core.L

local UnitClassFromGUID = UnitClassFromGUID
local UnitNameFromGUID = UnitNameFromGUID
local canaccessvalue = canaccessvalue
local issecretvalue = issecretvalue
local CreateColor = CreateColor
local format = string.format
local tonumber = tonumber
local floor = math.floor
local modf = math.modf
local select = select
local unpack = unpack
local next = next
local type = type

local GetClassColor = C_ClassColor.GetClassColor

local UNKNOWNOBJECT = UNKNOWNOBJECT

---An { r, g, b, a? } color array with 0-1 components
---@alias RGBA number[]

Core.Colors = {
    class = {},
    reaction = {},
    power = {},
    runes = {},
    stagger = {},
    status = {},
    dispel = {},
    dispelRGB = {},
    white = CreateColor(1, 1, 1, 1),
    warning = { 1, 0.55, 0.2, 1 },
    highlightColor = { 1, 1, 1, 0.25 },
    selectedColor = { 0.8, 0.8, 0.8, 0.25 },
    blackBgColor = { 0, 0, 0, 0.8 },
    enchantColor = { 0.6, 0, 1, 1 },
}

-- Class --

---The one class color source, the custom palette, nil without a known class or palette
---@param classToken? string
---@return ColorMixin?
function Core:GetClassColor(classToken)
    if issecretvalue(classToken) then
        return GetClassColor(classToken)
    end
    if not classToken then return nil end

    return Core.Colors.class[classToken]
end

---Wrap text in a class color, unchanged without a known class
---@param text string
---@param classToken? string
---@return string
function Core:ColorTextByClass(text, classToken)
    local color = Core:GetClassColor(classToken)
    if not color then
        return text
    end
    return color:WrapTextInColorCode(text)
end

---A unit's name the way an aura button writes a caster's, the player's when no GUID
---@param guid string? its name reads secret while its identity is restricted
---@param useClassColors boolean?
---@param showRealmName boolean?
---@param gameColors boolean? a caster preview, colored as the game colors the live caster text
---@return string
function Core:FormatUnit(guid, useClassColors, showRealmName, gameColors)
    guid = guid or Core.MyGUID
    -- Copied from CustomAuraButtonPrivateMixin:ApplyCasterName in Blizzard_CustomAuraButton.lua
    local name, realm = UnitNameFromGUID(guid)
    -- A secret name shows as it comes, without a realm that may be empty
    if canaccessvalue(name) then
        if name == UNKNOWNOBJECT then
            return ''
        end
        if showRealmName and canaccessvalue(realm) and realm ~= '' then
            name = name .. '-' .. realm
        end
    end

    if not useClassColors then
        return name
    end

    local _, classFilename = UnitClassFromGUID(guid)
    -- The game writes the live caster text in its own colors and we can't recolor it
    if gameColors then
        local color = classFilename and GetClassColor(classFilename)
        return color and color:WrapTextInColorCode(name) or name
    end
    return Core:ColorTextByClass(name, classFilename)
end

-- Convert --

---0-1 RGB components as an RRGGBB hex string
---@param r number
---@param g number
---@param b number
---@return string hex
function Core:RGBAToHex(r, g, b)
    return format('%02X%02X%02X', floor(r * 255 + 0.5), floor(g * 255 + 0.5), floor(b * 255 + 0.5))
end

---Accent color components for a color mode
---@param colorMode 'class'|'theme'|'custom'
---@param customColor RGBA the custom mode's color
---@return number r, number g, number b, number a
function Core:GetAccentColor(colorMode, customColor)
    if colorMode == 'class' then
        local classColor = Core:GetClassColor(Core.MyClass)
        if not classColor then
            return 1, 1, 1, 1
        end
        return classColor.r, classColor.g, classColor.b, 1
    elseif colorMode == 'theme' then
        return self.GUI:Color('accent')
    end
    return customColor[1], customColor[2], customColor[3], customColor[4]
end

---A color from 0-1 or 0-255 RGB, an { r, g, b, a } table or an RRGGBB or AARRGGBB hex
---@param r number|string|{ r: number, g: number, b: number, a: number? }
---@param g? number
---@param b? number
---@param a? number
---@return ColorMixin
function Core:CreateColor(r, g, b, a)
    if type(r) == 'table' then
        return Core:CreateColor(r.r, r.g, r.b, r.a)
    end
    if type(r) == 'string' then
        local hex = r:gsub('#', '')
        -- Eight digits lead with the alpha
        if #hex == 8 then
            a = tonumber(hex:sub(1, 2), 16) / 255
            hex = hex:sub(3)
        end
        return CreateColor(tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, a)
    end

    if r > 1 or g > 1 or b > 1 then
        r = r / 255
        g = g / 255
        b = b / 255
    end
    return CreateColor(r, g, b, a)
end

-- For the GUI dropdowns, filled in place as GUI files keep this table from load
---@type { key: 'class'|'custom'|'theme', text: string }[]
Core.ColorModeOptions = {}
Core:OnLanguageSet(function()
    local options = Core.ColorModeOptions
    options[1] = { key = 'class', text = L['Class Color'] }
    options[2] = { key = 'custom', text = L['Custom Color'] }
    options[3] = { key = 'theme', text = L['Theme Color'] }
end)

---Blend between RGB triplets by how far value is towards maximum
---@param value number
---@param maximum number
---@param ... number RGB triplets (r1, g1, b1, r2, g2, b2, ...)
---@return number r, number g, number b
---@return ...number
function Core:ColorGradient(value, maximum, ...)
    local percent = (maximum == 0) and 0 or (value / maximum)

    if percent >= 1 then
        return select(select('#', ...) - 2, ...)
    elseif percent <= 0 then
        return ...
    end

    local count = select('#', ...) / 3
    local segment, along = modf(percent * (count - 1))

    local r1, g1, b1, r2, g2, b2 = select((segment * 3) + 1, ...)
    return
        r1 + (r2 - r1) * along,
        g1 + (g2 - g1) * along,
        b1 + (b2 - b1) * along
end

---Wrap text in a color escape code built from an RGBA table
---@param text string
---@param color RGBA
---@return string
function Core:ColorText(text, color)
    local r, g, b, a = unpack(color)
    return format('|c%02X%02X%02X%02X%s|r', (a or 1) * 255, r * 255, g * 255, b * 255, text)
end

-- Palette --

-- What the game's power events call each power type
Core.POWER_TOKENS = {
    [0] = 'MANA',
    [1] = 'RAGE',
    [2] = 'FOCUS',
    [3] = 'ENERGY',
    [4] = 'COMBO_POINTS',
    [5] = 'RUNES',
    [6] = 'RUNIC_POWER',
    [7] = 'SOUL_SHARDS',
    [8] = 'LUNAR_POWER',
    [9] = 'HOLY_POWER',
    [11] = 'MAELSTROM',
    [12] = 'CHI',
    [13] = 'INSANITY',
    [16] = 'ARCANE_CHARGES',
    [17] = 'FURY',
    [18] = 'PAIN',
    [19] = 'ESSENCE',
}

---The shared color palette into Core.Colors
---Then NRSKNUI_COLORS_UPDATED tells whoever mirrors it, as the unit frames do oUF.colors
function Core:LoadCustomColors()
    local db = self:GetSharedSettings().Colors
    local palette = self.Colors

    for powerType, c in next, db.Power do
        local color = CreateColor(c[1], c[2], c[3])
        palette.power[powerType] = color
        -- Elements look power colors up by token too, the runes element reads RUNES
        local token = Core.POWER_TOKENS[powerType]
        if token then
            palette.power[token] = color
        end
    end

    for spec, c in next, db.Runes do
        palette.runes[spec] = CreateColor(c[1], c[2], c[3])
    end

    for level, c in next, db.Stagger do
        palette.stagger[level] = CreateColor(c[1], c[2], c[3])
    end

    for index, c in next, db.Reaction do
        palette.reaction[index] = CreateColor(c[1], c[2], c[3])
    end

    for token, c in next, db.Class do
        palette.class[token] = CreateColor(c[1], c[2], c[3])
    end

    -- Aura buttons hand the game plain ones, half the cost to copy
    -- A new table each load tells a button its copy went stale
    palette.dispelRGB = {}
    for index, c in next, db.Dispel do
        palette.dispel[index] = CreateColor(c[1], c[2], c[3])
        palette.dispelRGB[index] = { r = c[1], g = c[2], b = c[3] }
    end

    -- Status stays RGBA arrays, which the health handler reads
    palette.status = db.Status

    Core.Ace:SendMessage('NRSKNUI_COLORS_UPDATED')
end

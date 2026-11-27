---@class NorskenCore
local Core = select(2, ...)

--[[
# Glow

Glows drawn with animation groups only, so they run inside aura buttons where OnUpdate never does.
Parts go to alpha 0 when unused and are never hidden, as a pandemic region's shown state is the game's.
Each type is its own file, added to Glow.Builders.

The pixel, autocast and action button glows are based on LibCustomGlow by Benjamin Staneck (Stanzilla)
(https://github.com/Stanzilla/LibCustomGlow), MIT License, its notice is in NorskenCore's LICENSE.

## Example

local glow = addon:NewGlow(icon)
glow:Start(db.Glow, icon:GetWidth(), icon:GetHeight())
glow:Stop()
glow:Release()
]]

local setmetatable = setmetatable
local CreateFrame = CreateFrame
local debugstack = debugstack
local strmatch = string.match
local format = string.format
local gmatch = string.gmatch
local tconcat = table.concat
local tremove = table.remove
local CopyTable = CopyTable
local strfind = string.find
local tostring = tostring
local wipe = table.wipe
local select = select
local unpack = unpack
local error = error
local pairs = pairs
local type = type

-- Clear inside and white outside when clamped
local MASK_HOLE = 'Interface\\AdventureMap\\BrokenIsles\\AM_29'
local GOLD = { 0.95, 0.95, 0.32, 1 }
local HOST_LEVEL = 8 -- Above an icon's own borders and texts, where LibCustomGlow put its glows

---@class NorskenCore.GlowShared
local Glow = { Builders = {} }
Core.Glow = Glow

-- Settings --

---@type NorskenCore.GlowSettings
Core.GLOW_TEMPLATE = {
    Enabled = false,
    Type = 'modern',
    -- Default is the art's own color, gold where the art has none
    ColorMode = 'default',
    Color = { unpack(GOLD) },
    Lines = 8,
    -- Autocast sparkles per ring
    Particles = 4,
    -- How fast each type runs, see its builder
    Frequency = 0.25,
    -- Pixel lines and autocast sparkles run the other way
    Reverse = false,
    Length = 10,
    Thickness = 2,
    Border = true,
    Scale = 1,
    StartAnim = true,
    -- Seconds per loop of the modern glow
    Duration = 1,
    XOffset = 0,
    YOffset = 0,
}

-- The order the options list them in
Core.GLOW_TYPES = {
    'modern',
    'pixel',
    'button',
    'autocast',
    'gcd',
    'classic',
}
-- For the error a type no builder has gets
local TYPE_LIST = tconcat(Core.GLOW_TYPES, ', ')
Core.GLOW_COLOR_MODES = {
    'default',
    'class',
    'custom',
}

---Glow settings from the template, changed by each overrides table in turn
---@param ... table<string, any>? overrides, later ones win
---@return NorskenCore.GlowSettings
function Core:NewGlowSettings(...)
    local settings = CopyTable(Core.GLOW_TEMPLATE)
    for i = 1, select('#', ...) do
        local overrides = select(i, ...)
        if overrides then
            for key, value in pairs(overrides) do
                settings[key] = type(value) == 'table' and CopyTable(value) or value
            end
        end
    end

    return settings
end

-- Parts --

---@param settings NorskenCore.GlowSettings
---@param tintable boolean flipbooks keep their own art color unless a color is picked
---@return number[]? color nil for the art's own color
local function ResolveColor(settings, tintable)
    if settings.ColorMode == 'class' then
        return { Core:GetClassColor(Core.MyClass):GetRGBA() }
    end
    if settings.ColorMode == 'custom' then
        return settings.Color
    end
    return tintable and GOLD or nil
end

---@param texture Texture
---@param color number[]?
local function Tint(texture, color)
    texture:SetDesaturated(color ~= nil)
    if color then
        texture:SetVertexColor(unpack(color))
    else
        texture:SetVertexColor(1, 1, 1, 1)
    end
end

---@param texture Texture
---@param host Frame
---@param width number
---@param height number
---@param scale number
local function Centre(texture, host, width, height, scale)
    texture:ClearAllPoints()
    texture:NCSetPoint('CENTER', host, 'CENTER', 0, 0)
    texture:NCSetSize(width * scale, height * scale)
end

---@param group AnimationGroup
---@param rows number
---@param columns number
---@param frames number
---@param duration number
---@param frameWidth number?
---@param frameHeight number?
---@return FlipBook
local function FlipBook(group, rows, columns, frames, duration, frameWidth, frameHeight)
    local anim = group:CreateAnimation('FlipBook')
    anim:SetFlipBookRows(rows)
    anim:SetFlipBookColumns(columns)
    anim:SetFlipBookFrames(frames)
    anim:SetFlipBookFrameWidth(frameWidth or 0)
    anim:SetFlipBookFrameHeight(frameHeight or 0)
    anim:SetDuration(duration)
    return anim
end

-- A new speed restarts the loop, as a running flipbook keeps the duration it started with
-- The duration asked for is kept, as GetDuration can read back a float that never matches it
---@param group NorskenCore.GlowAnimationGroup
---@param duration number
local function SetFlipBookDuration(group, duration)
    if group.duration == duration then return end

    group.duration = duration
    group.loop:SetDuration(duration)
    if group:IsPlaying() then
        group:Stop()
        group:Play()
    end
end

---@class NorskenCore.Glow
local GlowMixin = {}
local GlowMeta = { __index = GlowMixin }

---A texture kept for the glow's lifetime, unused ones go to alpha 0 and never Hide
---@param key string
---@param layer DrawLayer?
---@param parent Frame? a frame of the glow's own, see Frame
---@return Texture
function GlowMixin:Part(key, layer, parent)
    local texture = self.parts[key]
    if not texture then
        texture = (parent or self.host):CreateTexture(nil, layer or 'OVERLAY')
        texture:SetAlpha(0)
        self.parts[key] = texture
        if self.onTexture then
            self.onTexture(texture)
        end
    end
    self.active[key] = true
    return texture
end

---A plain frame inside the glow, for parts that need one like a clipping strip
---@param key string
---@return Frame
function GlowMixin:Frame(key)
    local frame = self.frames[key]
    if not frame then
        frame = CreateFrame('Frame', nil, self.host)
        self.frames[key] = frame
    end
    return frame
end

---A mask hiding everything further than inset inside the glow's edge
---@param index number
---@param inset number
---@return MaskTexture
function GlowMixin:Mask(index, inset)
    local mask = self.masks[index]
    if not mask then
        mask = self.host:CreateMaskTexture()
        mask:SetTexture(MASK_HOLE, 'CLAMPTOWHITE', 'CLAMPTOWHITE')
        self.masks[index] = mask
    end
    local x, y = self.x, self.y
    mask:ClearAllPoints()
    mask:SetPoint('TOPLEFT', self.host, 'TOPLEFT', inset - x, y - inset)
    mask:SetPoint('BOTTOMRIGHT', self.host, 'BOTTOMRIGHT', x - inset, inset - y)
    return mask
end

---@param key string
---@param texture Texture
---@param build fun(group: NorskenCore.GlowAnimationGroup)
---@return NorskenCore.GlowAnimationGroup
function GlowMixin:Group(key, texture, build)
    local group = self.groups[key]
    if not group then
        self.groups[key] = texture:CreateAnimationGroup()
        group = self.groups[key]
        build(group)
    end
    return group
end

-- Subscribe --

---Draw the glow from its settings over width by height, restyling one already shown
---@param settings NorskenCore.GlowSettings|NorskenCore.SubElement
---@param width number
---@param height number
---@param starting boolean? play a start animation, when the type has one
function GlowMixin:Start(settings, width, height, starting)
    -- A glow sub element is made from GLOW_TEMPLATE, so it holds every glow key
    ---@cast settings NorskenCore.GlowSettings
    if self.released then
        error(format('Glow:Start on a glow released at %s', self.released), 2)
    end
    local build = Glow.Builders[settings.Type]
    if not build then
        error(format("Glow:Start got unknown Type '%s', expected one of %s", tostring(settings.Type), TYPE_LIST), 2)
    end

    local previous = self.active
    self.active = {}
    self.x, self.y = settings.XOffset, settings.YOffset
    width, height = width + 2 * self.x, height + 2 * self.y
    -- Offsets that take the whole area leave nothing to draw on
    if width > 0 and height > 0 then
        build(self, settings, width, height, starting)
    end
    for key in pairs(previous) do
        if not self.active[key] then
            self.parts[key]:SetAlpha(0)
            if self.groups[key] then
                self.groups[key]:Stop()
            end
        end
    end
    self.host:Show()
end

function GlowMixin:Stop()
    if self.released then
        error(format('Glow:Stop on a glow released at %s', self.released), 2)
    end

    for key in pairs(self.active) do
        self.parts[key]:SetAlpha(0)
        if self.groups[key] then
            self.groups[key]:Stop()
        end
    end
    wipe(self.active)
end

-- The first stack line outside this library, the subscriber's own call
---@return string
local function Caller()
    for line in gmatch(debugstack(2), '[^\n]+') do
        -- C calls and tail calls name no file
        local file, number = strmatch(line, '^%[?(.-)%]?:(%d+):')
        if file and not strfind(file, 'Core/Glow/', 1, true) then
            return file .. ':' .. number
        end
    end
    return 'an unknown caller'
end

-- Released glows by the frame they're on, as moving a frame into an aura button is denied
---@type table<Frame, NorskenCore.Glow[]>
local spare = setmetatable({}, { __mode = 'k' })

---Stop the glow and hand it back, a later NewGlow on the same parent takes it over
function GlowMixin:Release()
    if self.released then
        error(format('Glow:Release on a glow already released at %s', self.released), 2)
    end
    -- Its textures belong to whatever onTexture handed them to
    if self.onTexture then
        error('Glow:Release on a glow with onTexture, it lives as long as its parent', 2)
    end

    self:Stop()
    self.host:Hide()
    self.released = Caller()
    local parent = self.host:GetParent()
    spare[parent] = spare[parent] or {}
    spare[parent][#spare[parent] + 1] = self
end

---A glow on its own host over parent, which the subscriber may place and level again
---onTexture sees every texture it makes, an aura button's pandemic regions
---@param parent Frame
---@param onTexture fun(texture: Texture)?
---@return NorskenCore.Glow
function Core:NewGlow(parent, onTexture)
    if type(parent) ~= 'table' then
        local got = type(parent) == 'string' and format("string '%s'", parent) or type(parent)
        error(format('NewGlow needs the frame to glow on, got %s', got), 2)
    end

    local glow ---@type NorskenCore.Glow?
    if not onTexture and spare[parent] then
        glow = tremove(spare[parent])
    end
    if glow then
        glow.released = nil
        -- What the last subscriber set on the host
        glow.host:SetAlpha(1)
        glow.host:SetScale(1)
    else
        glow = setmetatable({
            host = CreateFrame('Frame', nil, parent),
            parts = {},
            groups = {},
            masks = {},
            frames = {},
            active = {},
            onTexture = onTexture,
            x = 0,
            y = 0,
        }, GlowMeta) ---@type NorskenCore.Glow
    end
    local host = glow.host
    host:ClearAllPoints()
    host:SetAllPoints(parent)
    host:SetFrameLevel(parent:GetFrameLevel() + HOST_LEVEL)
    host:Show()
    return glow
end

-- Exports --

Glow._ResolveColor = ResolveColor
Glow._Tint = Tint
Glow._Centre = Centre
Glow._FlipBook = FlipBook
Glow._SetFlipBookDuration = SetFlipBookDuration

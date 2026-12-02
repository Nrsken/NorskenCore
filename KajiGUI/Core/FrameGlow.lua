---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin

--[[
Glows around frames and behind icons, and the strengths fields glow at
]]

local UITextureSliceMode = Enum.UITextureSliceMode

-- Frame glow --

local SMALL_GLOW_MARGIN = 8 -- The slice margin and falloff of glow_small.png
local LARGE_GLOW_MARGIN = 16 -- Same for glow.png

---Hidden 9-slice glow fully outside the frame, so a translucent fill never shows it through
---@param frame Frame|Texture
---@param reach number desired reach in px, rounded to 8 or 16
---@param host? Frame draws the glow on this frame instead, which a Texture needs
---@return Texture
function InstanceMixin:CreateFrameGlow(frame, reach, host)
    local gui = self
    local small = reach <= SMALL_GLOW_MARGIN
    local margin = small and SMALL_GLOW_MARGIN or LARGE_GLOW_MARGIN

    local glow = (host or frame):CreateTexture(nil, 'BACKGROUND', nil, -8)
    glow:SetTexture(small and gui.theme.glowSmallTexture or gui.theme.glowTexture)
    glow:SetTextureSliceMargins(margin, margin, margin, margin)
    glow:SetTextureSliceMode(UITextureSliceMode.Stretched)
    glow:SetPoint('TOPLEFT', frame, 'TOPLEFT', -margin, margin)
    glow:SetPoint('BOTTOMRIGHT', frame, 'BOTTOMRIGHT', margin, -margin)
    glow:Hide()

    return glow
end

---Sets a frame glow's strength, 0 hides it, reading the accent live so a re-call repaints
---@param glow Texture from gui:CreateFrameGlow
---@param strength number 0..1
---@param color? number[] a widget's own accent, the theme's by default
function InstanceMixin:SetFrameGlow(glow, strength, color)
    local gui = self
    if strength <= 0 then
        glow:Hide()
        return
    end
    local a = color or gui.theme.accent
    glow:SetVertexColor(a[1], a[2], a[3], gui.theme.glowControlAlpha * strength)
    glow:Show()
end

-- Field glow --

---Hover and focus strengths for fields, so every input reacts the same way
Kaji.GLOW_HOVER = 0.5
Kaji.GLOW_ACTIVE = 1

-- Icon glow --

-- Baked glow files are the icon's blurred shape on a canvas this many times its size
local ICON_GLOW_CANVAS = 2

---Accent glow behind an icon, a painter taking the icon's alpha and a no-op without glowPath
---@param owner Frame
---@param icon Texture
---@param width number the icon's size
---@param height number
---@param glowPath? string|number
---@param rotation? number radians, matching the icon's
---@return fun(alpha: number, color?: number[]) the glow in the accent or the icon's own color
function InstanceMixin:AddIconGlow(owner, icon, width, height, glowPath, rotation)
    local gui = self
    if not glowPath then
        return function() end
    end

    local theme = gui.theme

    local glow = owner:CreateTexture(nil, 'BACKGROUND', nil, -1)
    glow:SetTexture(glowPath)

    local dx, dy = width * (ICON_GLOW_CANVAS - 1) / 2, height * (ICON_GLOW_CANVAS - 1) / 2
    glow:SetPoint('TOPLEFT', icon, 'TOPLEFT', -dx, dy)
    glow:SetPoint('BOTTOMRIGHT', icon, 'BOTTOMRIGHT', dx, -dy)

    if rotation then
        glow:SetRotation(rotation)
    end

    return function(alpha, color)
        local a = color or theme.accent
        glow:SetVertexColor(a[1], a[2], a[3], alpha * theme.iconGlowAlpha)
    end
end

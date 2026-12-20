---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local Smooth = Core.Animations.Smooth

--[[
# IconButton

A small icon-only button in one of two looks. A neutral one rests in textSecondary and turns accent
on hover, an accent one rests in the accent and lightens. Both fade and dim while disabled

## Example

local clear = gui:CreateIconButton(box, Core.Media.GUITextures .. 'cross-small.png', 10)
gui:SetTooltip(clear, L['Clear'])
clear:SetScript('OnClick', Clear)
clear:SetRestColor(theme.textMuted, 0.4) -- An owner with states of its own, nil back to the look's
]]

local CreateFrame = CreateFrame
local max = math.max
local min = math.min
local Mixin = Mixin

---@class KajiIconButtonMixin
local IconButtonMixin = {}

function IconButtonMixin:Repaint()
    local theme = self._gui.theme
    local rest = self._restColor or (self._accent and theme.accent or theme.textSecondary)
    local restAlpha = self._restAlpha or rest[4] or 1
    local p = Smooth(self._hover)
    local r, g, b
    if self._accent then
        r, g, b = self._gui:HoverColor(rest, p * Kaji.ACCENT_HOVER)
    else
        local a = theme.accent
        r, g, b = rest[1] + (a[1] - rest[1]) * p, rest[2] + (a[2] - rest[2]) * p, rest[3] + (a[3] - rest[3]) * p
    end
    local alpha = restAlpha + (1 - restAlpha) * p
    self.icon:SetVertexColor(r, g, b, self:IsEnabled() and alpha or alpha * theme.disabledAlpha)
end

---The color it rests in, for an owner whose icon shows a state, nil goes back to the look's
---@param color? number[]
---@param alpha? number
function IconButtonMixin:SetRestColor(color, alpha)
    self._restColor, self._restAlpha = color, alpha
    self:Repaint()
end

---@param hovered boolean
---@param instant? boolean
function IconButtonMixin:SetHovered(hovered, instant)
    self._hoverTo = (hovered or self._active) and self:IsEnabled() and 1 or 0
    if instant then
        self._hover = self._hoverTo
    end
    self:Repaint()
end

---A toggle that's on rests as if hovered, so its state reads without the mouse
---@param active boolean
function IconButtonMixin:SetActive(active)
    self._active = active
    self:SetHovered(self:IsMouseOver())
end

---@param parent Frame
---@param texture? string|number nil for an owner setting its own, as an atlas
---@param size number
---@param accent? boolean the accent look, for chrome like the window header
---@return KajiIconButton
function InstanceMixin:CreateIconButton(parent, texture, size, accent)
    local gui = self
    ---@type KajiIconButton
    local button = Mixin(CreateFrame('Button', nil, parent), IconButtonMixin)
    button:NCSetSize(size, size)
    button._gui, button._accent = gui, accent
    button._hover, button._hoverTo = 0, 0
    button._tooltipAnchor = 'above'

    local icon = button:CreateTexture(nil, 'ARTWORK')
    icon:SetAllPoints()
    icon:NCDisablePixelSnap()
    icon:SetTexture(texture)
    button.icon = icon

    button:SetScript('OnUpdate', function(self, elapsed)
        if self._hover == self._hoverTo then return end
        local step = elapsed / self._gui.theme.animDuration
        self._hover = self._hoverTo > self._hover and min(self._hover + step, 1) or max(self._hover - step, 0)
        self:Repaint()
    end)
    button:SetScript('OnEnter', function(self)
        self:SetHovered(true)
        Kaji.ShowTooltip(self)
        if self._onEnter then
            self._onEnter(self)
        end
    end)
    button:SetScript('OnLeave', function(self)
        self:SetHovered(false)
        Kaji.HideTooltip()
        if self._onLeave then
            self._onLeave(self)
        end
    end)
    button:SetScript('OnEnable', button.Repaint)
    button:SetScript('OnDisable', function(self)
        self:SetHovered(false, true)
    end)

    button:Repaint()
    -- A function handler gets the event first, so the method is called on the button
    gui.RegisterCallback(button, 'ThemeChanged', function() button:Repaint() end)
    return button
end

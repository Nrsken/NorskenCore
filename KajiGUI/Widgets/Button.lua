---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local CenterOffset = Core.Pixel.CenterOffset
local Animations = Core.Animations
local L = Core.L

--[[
# Button

A themed button with an optional icon, tooltip, latch and background art

## Example

row:Button(L['Apply'], {
    callback = Apply,
    tooltip = L['Apply the changes'],
    tooltipTitle = L['Apply'], -- Over the tooltip, the label when left out
    height = 24,
    image = iconPath,
    imageAtlas = 'common-icon-forwardarrow', -- In place of image
    imageSize = 16,
    imageRotation = 0,
    imageColor = { 1, 1, 1, 1 },
    bgColor = theme.bgMedium,
    bgAlpha = 0.9,
    accentColor = theme.accent,
    selected = false,
    selectionStyle = 'fill', -- 'fill', 'text' or 'both'
    bare = false, -- No fill or edge, the image and label alone
    neutral = false, -- The label rests plain and takes the accent on hover, for Cancel
    fontSize = 'normal', -- 'small', 'normal', 'medium', 'large' or a number
})

gui:CreateButton(parent, L['Apply'], { width = 120, callback = Apply }) -- Outside a row, in pixels
]]

local issecretvalue = issecretvalue
local CreateFrame = CreateFrame
local max = math.max
local Mixin = Mixin
local type = type

local WIDGET_TYPE = 'Button'
local ICON_TEXT_GAP = 6
local FIT_INSET = 8

---@class KajiGUIButtonMixin
local ButtonMixin = {}

-- Content --

---@param newLabel string
function ButtonMixin:SetLabel(newLabel)
    self.text:SetText(newLabel)
    self:LayoutContent()
end

---@param newImage string|number
function ButtonMixin:SetImage(newImage)
    self.icon:SetTexture(newImage)
end

---@param color number[] kept, so a live theme table follows the theme
function ButtonMixin:SetImageColor(color)
    self._imageColor = color
    self:UpdateColors()
end

---@param newImage? string|number nil clears the fill
---@param aspect? number source width/height (default 1)
function ButtonMixin:SetBackgroundImage(newImage, aspect)
    self._hasBackgroundImage = newImage ~= nil
    self._backgroundAspect = aspect or 1

    self.bgImage:SetShown(self._hasBackgroundImage)
    if not self._hasBackgroundImage then return end

    self.bgImage:SetTexture(newImage)
    self:UpdateBackgroundCrop()
end

---Scales the art until it covers the button and trims the axis that overflows, so the
---button masks the art rather than stretching it
function ButtonMixin:UpdateBackgroundCrop()
    if not self._hasBackgroundImage then return end

    local width, height = self:GetWidth(), self:GetHeight()
    if not width or width <= 0 or not height or height <= 0 then return end

    local aspect = self._backgroundAspect
    local buttonAspect = width / height
    local left, right, top, bottom = 0, 1, 0, 1

    if buttonAspect > aspect then
        local visible = aspect / buttonAspect
        top = (1 - visible) / 2
        bottom = 1 - top
    else
        local visible = buttonAspect / aspect
        left = (1 - visible) / 2
        right = 1 - left
    end

    self.bgImage:SetTexCoord(left, right, top, bottom)
end

-- State --

---@param enabled boolean
function ButtonMixin:SetEnabled(enabled)
    if not enabled then
        self._hovered = false
        self._glow:Hide()
    end
    if enabled then
        self:Enable()
    else
        self:Disable()
    end
    self:SetAlpha(enabled and 1 or self.gui.theme.disabledAlpha)
    self:EnableMouse(enabled)
end

---@param newCallback fun()
function ButtonMixin:SetCallback(newCallback)
    self._callback = newCallback
end

---Rests on the selection tint while latched and the caller's background otherwise, but the
---text style keeps the caller's, having handed the latch to the label
function ButtonMixin:ApplyRestingColor()
    local spec = self._kajiBackdrop
    if not spec then return end

    if self._selected and self._selectionStyle ~= 'text' then
        spec.bg, spec.bgAlpha = self._accentColor, 0.25
    else
        spec.bg, spec.bgAlpha = self._bgColor, self._bgAlpha
    end

    Kaji.RefreshBackdrop(self)

    -- RefreshBackdrop repaints the edge as well, which would drop the accent border on a
    -- click. The animator owns that edge, so hand it back and keep its tracked color in step
    if self._hovered then
        local accent = self._accentColor
        self._syncBorder(accent[1], accent[2], accent[3], accent[4] or 1)
        self:SetBackdropBorderColor(accent[1], accent[2], accent[3], accent[4] or 1)
    end
end

---The accent marks the latch, the fill style keeps it as its background carries the state
function ButtonMixin:ApplyLabelColor()
    local accented = self._selectionStyle == 'fill' or self._selected
    if self._neutral then
        accented = self._hovered or self._selected
    end

    local color = accented and self._accentColor or self.gui.theme.textPrimary
    self.text:SetTextColor(color[1], color[2], color[3], (color[4] or 1) * (self._labelAlpha or 1))
end

---Fades the label but not the fill, for a clickable button whose value is empty. It rides
---the label color as a plain SetAlpha would be dropped by the next SetTextColor
---@param alpha number
function ButtonMixin:SetLabelAlpha(alpha)
    self._labelAlpha = alpha
    self:ApplyLabelColor()
end

---@param selected boolean
function ButtonMixin:SetSelected(selected)
    self._selected = selected and true or false
    self:ApplyRestingColor()
    self:ApplyLabelColor()
end

---@return boolean
function ButtonMixin:IsSelected()
    return self._selected == true
end

-- Tooltip --

---@param newTooltip string
---@param text? string the body line under the title, left as is when omitted
function ButtonMixin:SetTooltip(newTooltip, text)
    self._tooltipTitle = newTooltip
    if text then
        self._tooltipText = text
    end
end

---A filler writes the whole tooltip itself, title included, for what a plain string
---can't carry like per-line colors
---@param filler? fun(tooltip: GameTooltip, frame: Frame) see gui:SetTooltip
function ButtonMixin:SetTooltipContent(filler)
    self._tooltipContent = filler
end

-- Layout --

---Centers the content once the row has resolved the button's width
function ButtonMixin:OnLayout()
    self:LayoutContent()
    self:UpdateBackgroundCrop()
end

---Centers the icon and text as one block, again on resize and whenever either changes
function ButtonMixin:LayoutContent()
    local text = self.text:GetText() or ''
    local hasText = text ~= ''

    if not self._hasIcon then
        self.text:ClearAllPoints()
        self.text:NCSetPoint('CENTER')
        return
    end

    local span = self.text:GetStringWidth() + self._iconSize
    if hasText then
        span = span + ICON_TEXT_GAP
    end
    self._iconSpan = hasText and span or self._iconSize

    local width = self:GetWidth()
    local secret = issecretvalue(width)
    if not secret and width <= 0 then return end

    self.icon:ClearAllPoints()
    self.text:ClearAllPoints()

    -- Anchors nudges use this button and secrets can taint it, so a secret width
    -- centers the icon instead of measuring from the left
    if secret then
        self.icon:NCSetPoint('CENTER', self, 'CENTER', (self._iconSize - self._iconSpan) / 2, self._iconYOffset)
        if hasText then
            self.text:NCSetPoint('LEFT', self.icon, 'RIGHT', ICON_TEXT_GAP, 0)
        end
    else
        -- From the corner, as centered on an odd leftover pixel it would sit on half of one
        local left = CenterOffset(width, self._iconSpan)
        local top = CenterOffset(self:GetHeight(), self._iconSize)
        self.icon:NCSetPoint('TOPLEFT', self, 'TOPLEFT', left, self._iconYOffset - top)
        if hasText then
            self.text:NCSetPoint('LEFT', self, 'LEFT', left + self._iconSize + ICON_TEXT_GAP, self._iconYOffset)
        end
    end
end

---As wide as its label and icon ask for, for one outside a row
function ButtonMixin:FitToLabel()
    local width = self.text:GetStringWidth() + FIT_INSET * 2
    if self._hasIcon then
        width = width + self._iconSize + ICON_TEXT_GAP
    end
    self:NCSetWidth(width)
    self:LayoutContent()
end

-- Colors --

function ButtonMixin:UpdateColors()
    local theme = self.gui.theme

    -- Read again each time, so a caller's own accent table can change under us as the theme's does
    local accent = self._accentColor
    local source = self._accentSource or theme.accent
    accent[1], accent[2], accent[3], accent[4] = source[1], source[2], source[3], source[4] or 1

    -- The hover animator rests on the border color, so reseat it after a palette change
    self._syncBorder(theme.widgetBorder[1], theme.widgetBorder[2], theme.widgetBorder[3], theme.widgetBorder[4] or 1)

    -- Both read the accent above and the fill has to land after the reseat, so a button
    -- repainted mid-hover keeps its accent edge
    self:ApplyRestingColor()
    self:ApplyLabelColor()

    -- Tinted here and not only on acquire, as a caller can hand us a live theme table
    -- like theme.accent, whose contents change under us
    if self._hasIcon then
        local color = self._imageColor
        if color then
            self.icon:SetVertexColor(color[1], color[2], color[3], color[4] or 1)
        else
            self.icon:SetVertexColor(1, 1, 1, 1)
        end
    end
end

-- Pool --

---@param parent Frame
---@param buttonText? string
---@param config table
function ButtonMixin:OnAcquire(parent, buttonText, config)
    local theme = self.gui.theme
    local text = buttonText or L['Button']
    local image = config.image
    local atlas = config.imageAtlas
    local imageSize = config.imageSize or 16

    self:SetParent(parent)
    self:ClearAllPoints()
    -- Reparenting resets the button's level, so keep the glow host one under it
    self._glowHost:SetFrameLevel(max(self:GetFrameLevel() - 1, 0))
    self:NCSetHeight(config.height or 24)
    self:NCSetWidth(config.width or 120)
    self.explicitHeight = config.height and true or nil

    self._bgColor = config.bgColor or theme.bgMedium
    self._bare = config.bare == true
    self._neutral = config.neutral == true
    self._bgAlpha = self._bare and 0 or (config.bgAlpha or 0.9)
    self._selectionStyle = config.selectionStyle or 'fill'

    self.gui:ApplyFont(self.text, config.fontSize or 'normal')

    local source = config.accentColor or theme.accent
    local accent = self._accentColor
    accent[1], accent[2], accent[3], accent[4] = source[1], source[2], source[3], source[4] or 1
    self._accentSource = config.accentColor

    self._selected = config.selected == true
    self._callback = config.callback
    self._hasIcon = image ~= nil or atlas ~= nil
    self._imageColor = config.imageColor
    self._iconSize = imageSize
    self._iconYOffset = config.yOffset or 0

    -- Only the body text, the default value line is for cvar checkboxes
    local spec = config.tooltip
    if type(spec) == 'table' then
        spec = { text = spec.text }
    end
    self.gui:SetTooltip(self, config.tooltipTitle or buttonText, spec)

    self._kajiBackdrop = { bg = self._bgColor, bgAlpha = self._bgAlpha, border = 'widgetBorder', borderAlpha = self._bare and 0 or 1 }

    -- The icon always exists, only its content and visibility change between uses
    self.icon:SetShown(self._hasIcon)
    if self._hasIcon then
        self.icon:NCSetSize(imageSize, imageSize)
        if atlas then
            self.icon:SetAtlas(atlas, false)
        else
            self.icon:SetTexture(image)
        end

        self.icon:SetRotation(config.imageRotation or 0)
    end

    self.text:SetText(text)

    self:Enable()
    self:EnableMouse(true)
    self:SetAlpha(1)
    self:UpdateColors()
    self:LayoutContent()
    self:Show()
end

function ButtonMixin:OnRelease()
    self._callback = nil
    self._labelAlpha = nil
    self._accentSource = nil
    self._selected = false
    self._selectionStyle = 'fill'
    self._bare = false
    self._neutral = false
    self._hovered = false
    self._glow:Hide()
    self._bgAlpha = 0.9
    self._hasIcon = false
    self._imageColor = nil
    self._hasBackgroundImage = false
    self.bgImage:Hide()
    self.bgImage:SetTexCoord(0, 1, 0, 1)
    self.bgImage:SetVertexColor(1, 1, 1, 1)
    self.bgImage:SetAlpha(1)
    self.bgImage:SetDesaturated(false)
    Kaji.ClearTooltip(self)
    self.text:SetText('')
    self.text:SetAlpha(1)
    self.icon:SetRotation(0)
    self.icon:SetVertexColor(1, 1, 1, 1)
    self.icon:SetDesaturated(false)
    self.icon:SetAlpha(1)
    -- SetAtlas writes texcoords that SetTexture would not clear for the next occupant
    self.icon:SetTexCoord(0, 1, 0, 1)
    self.icon:Hide()
    self.explicitHeight = nil
end

Kaji:RegisterWidgetType(WIDGET_TYPE, function(gui)
    local theme = gui.theme
    ---@type KajiGUIButton
    local button = CreateFrame('Button', nil, gui._poolHost, 'BackdropTemplate')
    button.gui = gui
    gui:SetBackdrop(button, { bg = 'bgMedium', bgAlpha = 0.9, border = 'widgetBorder', borderAlpha = 1 })

    -- Above the backdrop's fill (BACKGROUND, sublevel 0) but below its edge, which
    -- BackdropTemplate draws on BORDER, so the border survives an opaque fill
    local bgImage = button:CreateTexture(nil, 'BACKGROUND', nil, 1)
    bgImage:SetAllPoints(button)
    bgImage:NCDisablePixelSnap()
    bgImage:Hide()
    button.bgImage = bgImage

    local icon = button:CreateTexture(nil, 'ARTWORK')
    icon:NCDisablePixelSnap()
    icon:Hide()
    button.icon = icon

    local text = button:CreateFontString(nil, 'OVERLAY')
    gui:ApplyFont(text, 'normal')
    button.text = text

    Mixin(button, ButtonMixin)

    -- The hover animator holds this table, so OnAcquire writes into it
    button._accentColor = { theme.accent[1], theme.accent[2], theme.accent[3], theme.accent[4] or 1 }

    -- One level under the button so its fill covers the glow and packed neighbors stay clean
    local glowHost = CreateFrame('Frame', nil, button)
    glowHost:SetAllPoints()
    glowHost:EnableMouse(false)
    button._glowHost = glowHost
    button._glow = gui:CreateFrameGlow(button, gui.theme.glowReach, glowHost)

    button._animateBorder, button._syncBorder = Animations:CreateHoverColorAnimator(button,
        function(r, g, b, a) button:SetBackdropBorderColor(r, g, b, a) end,
        theme.widgetBorder, button._accentColor, theme.animDuration)

    -- Every script is set once here and reads state from fields, so a recycled button
    -- never carries a previous caller's callback or stacks a second handler
    button:SetScript('OnSizeChanged', function(self)
        self:LayoutContent()
        self:UpdateBackgroundCrop()
    end)
    button:SetScript('OnEnter', function(self)
        if self._bare then
            local accent = self._accentColor
            -- A label resting in the accent lights up instead
            local lit = self._neutral and accent or self.gui.theme.textPrimary
            self.icon:SetVertexColor(accent[1], accent[2], accent[3], 1)
            self.text:SetTextColor(lit[1], lit[2], lit[3], 1)
            Kaji.ShowTooltip(self)
            return
        end
        self._hovered = true
        self.gui:SetFrameGlow(self._glow, Kaji.GLOW_HOVER, self._accentColor)
        self._animateBorder(true)
        self:ApplyLabelColor()
        Kaji.ShowTooltip(self)
    end)
    button:SetScript('OnLeave', function(self)
        if self._bare then
            local color = self._imageColor or { 1, 1, 1, 1 }
            self.icon:SetVertexColor(color[1], color[2], color[3], color[4] or 1)
            self:ApplyLabelColor()
            Kaji.HideTooltip()
            return
        end
        self._hovered = false
        self.gui:SetFrameGlow(self._glow, 0)
        self._animateBorder(false)
        self:ApplyRestingColor()
        self:ApplyLabelColor()
        Kaji.HideTooltip()
    end)
    button:SetScript('OnMouseDown', function(self)
        if self._bare then return end
        local selected = self.gui.theme.selectedBg
        self:SetBackdropColor(selected[1], selected[2], selected[3], selected[4])
    end)
    button:SetScript('OnMouseUp', function(self)
        self:ApplyRestingColor()
    end)
    button:SetScript('OnClick', function(self)
        Core:SafeCall(self._callback)
    end)

    return button
end)

-- Create --

---@param parent Frame
---@param buttonText? string
---@param config? KajiGUIButtonConfig
---@return KajiGUIButton
function InstanceMixin:CreateButton(parent, buttonText, config)
    return self:BuildWidget(WIDGET_TYPE, parent, buttonText, config)
end

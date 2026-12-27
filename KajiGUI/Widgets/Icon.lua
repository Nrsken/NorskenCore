---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local QUESTION_MARK = Core.QuestionMarkTexture
local CenterOffset = Core.Pixel.CenterOffset
local L = Core.L

--[[
# Icon

A square icon with an optional border, item quality, label and button frame

## Example

row:Icon({
    size = 24,
    align = 'LEFT', -- 'LEFT', 'CENTER', 'RIGHT' or 'FILL'
    texture = icon,
    draw = function(canvas, size, width) end, -- Its own picture, return false to show texture
    itemID = itemID, -- The item's icon and quality
    showBorder = true,
    tooltip = L['Shown on hover'], -- Or { text = ..., default = ... } or function(tooltip, frame)
    tooltipTitle = L['Title'],
    text = {
        text = L['Label'],
        enabled = true,
        position = 'RIGHT', -- 'LEFT', 'RIGHT', 'TOP' or 'BOTTOM'
        size = 'normal',
        justify = 'LEFT', -- Reads away from the icon by default
        color = theme.textSecondary,
        spacing = 6,
        description = L['A muted second line under a RIGHT label'],
    },
    linkTo = previous, -- The icon above, joined to this one by a guide line
    dimmed = false,
    dimmedAlpha = 0.4,
    mixed = { { name = 'Display 1', value = true }, { name = 'Display 2', value = false } },
    hover = false, -- Full color and an accent border under the mouse
    onClick = function(button) end,
    onDrag = function() end, -- A left drag off it, to put something on the cursor
    button = false, -- Framed as a button
    row = false, -- A full-width button row
    tile = false, -- An upright tile, icon on top and the label under it
    tileHeight = 80, -- Fits the picture and text by default
    previewWidth = 48, -- A tile's or row's picture wider than size
    disabled = false,
    rowHeight = 32, -- A row taller than its icon, its own size by default
})
]]

local CreateFrame = CreateFrame
local floor = math.floor
local ipairs = ipairs
local Mixin = Mixin

local GetItemIconByID = C_Item.GetItemIconByID
local GetItemInfo = C_Item.GetItemInfo

local WIDGET_TYPE = 'Icon'
local QUALITY_ATLAS_PATTERN = '|A:(Professions%-ChatIcon%-Quality%-Tier%d):%d+:%d+'
local TEXT_SPACING = 6
local DIMMED_ALPHA = 0.4
local BLACK = { 0, 0, 0 }
-- The frame around a button icon, outside its share so the icon keeps its place
local BUTTON_PAD = 4
local TILE_PAD = 10

-- Which side of the icon the label sits on and how it reads there by default
local TEXT_POSITIONS = {
    RIGHT = { justify = 'LEFT' },
    LEFT = { justify = 'RIGHT' },
    TOP = { justify = 'CENTER', stacked = true },
    BOTTOM = { justify = 'CENTER', stacked = true },
}

-- A toggled icon's value, for the mixed tooltip
---@param value any
---@return string
local function DescribeValue(value)
    return value and L['On'] or L['Off']
end

---@class KajiGUIIconMixin
local IconMixin = {}

-- Content --

---Shows the crafting-quality pip an item link carries, if any
---@param itemID? number
function IconMixin:UpdateQuality(itemID)
    self.qualityTexture:Hide()
    if not itemID or not self.qualityFrame:IsShown() then return end

    local _, itemLink = GetItemInfo(itemID)
    if not itemLink then return end
    local atlas = itemLink:match(QUALITY_ATLAS_PATTERN)
    if atlas then
        self.qualityTexture:SetAtlas(atlas, false)
        self.qualityTexture:Show()
    end
end

---@param tex string|number a file or an atlas name
function IconMixin:SetTexture(tex)
    if Core:SetIconArt(self.icon, tex) then
        self.icon:NCSetZoom()
    end
end

---Replaces the caption's text, for a caption set up through the text config
---@param text string
function IconMixin:SetLabel(text)
    self.label:SetText(text)
end

---@param id number
function IconMixin:SetItemID(id)
    self._itemID = id
    self:SetTexture(GetItemIconByID(id) or QUESTION_MARK)
    self:UpdateQuality(id)
end

---The icon square drawn by a callback in place of the texture, the last drawing hidden
---@param draw? fun(canvas: Frame, size: number, width: number): boolean? false keeps the texture
---@param size number
function IconMixin:DrawCanvas(draw, size)
    local canvas = self.canvas
    if canvas then
        for _, region in ipairs({ canvas:GetRegions() }) do
            region:Hide()
        end
        for _, child in ipairs({ canvas:GetChildren() }) do
            child:Hide()
        end
        canvas:Hide()
    end
    local drawn = false
    if draw then
        if not canvas then
            -- Inside and under the border like the icon texture, so pictures line up with plain icons
            canvas = CreateFrame('Frame', nil, self.iconFrame)
            canvas:NCSetPoint('TOPLEFT', self.iconFrame, 'TOPLEFT', 1, -1)
            canvas:NCSetPoint('BOTTOMRIGHT', self.iconFrame, 'BOTTOMRIGHT', -1, 1)
            self.canvas = canvas
        end
        -- On every draw, as reparenting the pooled widget resets child levels
        canvas:SetFrameLevel(self.iconFrame:GetFrameLevel())
        self.border:SetFrameLevel(self.iconFrame:GetFrameLevel() + 1)
        canvas:Show()
        drawn = draw(canvas, size - 2, (self._previewWidth or size) - 2) ~= false
        canvas:SetShown(drawn)
    end
    self.icon:SetShown(not drawn)
end

-- Layout --

---Centers a tile's picture from its left edge, as anchoring on TOP lands it on a half
---pixel when the widths differ by an odd count. The row calls this with each new width
---@param width number
function IconMixin:OnLayout(width)
    if not self._tile or not width or width <= 0 then return end

    local frame = self.iconFrame
    frame:ClearAllPoints()
    frame:NCSetPoint('TOPLEFT', self, 'TOPLEFT', CenterOffset(width, self._previewWidth or self._size), -TILE_PAD)
end

---Places the icon square inside the widget and the label beside or above it
function IconMixin:LayoutIcon()
    local frame, label = self.iconFrame, self.label

    frame:ClearAllPoints()
    label:ClearAllPoints()
    self.description:ClearAllPoints()

    if self._align == 'FILL' then
        frame:NCSetInside(self, 0, 0)
        return
    end

    frame:NCSetSize(self._size, self._size)

    local align = self._align
    local position = self._textPosition
    local spec = position and TEXT_POSITIONS[position]

    -- A stacked label owns the full width, so the icon gives up its own side for a corner anchor
    if spec and spec.stacked then
        local edge = position == 'TOP' and 'BOTTOM' or 'TOP'
        local corner = align == 'CENTER' and edge or edge .. align
        local labelEdge = position == 'TOP' and 'TOP' or 'BOTTOM'

        frame:NCSetPoint(corner, self, corner, 0, 0)
        label:NCSetPoint(labelEdge .. 'LEFT', self, labelEdge .. 'LEFT', 0, 0)
        label:NCSetPoint(labelEdge .. 'RIGHT', self, labelEdge .. 'RIGHT', 0, 0)

        return
    end

    if self._tile then
        frame:NCSetSize(self._previewWidth or self._size, self._size)
        self:OnLayout(self:GetWidth())
        label:NCSetPoint('TOP', frame, 'BOTTOM', 0, -self._textSpacing)
        label:NCSetPoint('LEFT', self, 'LEFT', 2, 0)
        label:NCSetPoint('RIGHT', self, 'RIGHT', -2, 0)
        self.description:NCSetPoint('TOP', label, 'BOTTOM', 0, -2)
        self.description:NCSetPoint('LEFT', self, 'LEFT', 2, 0)
        self.description:NCSetPoint('RIGHT', self, 'RIGHT', -2, 0)
        return
    elseif self._row then
        -- The icon keeps the same margin on its left as above it, the texts center on it together
        local margin = CenterOffset(self:GetHeight(), self._size)
        frame:NCSetSize(self._previewWidth or self._size, self._size)
        frame:NCSetPoint('TOPLEFT', self, 'TOPLEFT', margin, -margin)
        if self.description:IsShown() then
            label:NCSetPoint('BOTTOMLEFT', frame, 'RIGHT', self._textSpacing, 1)
            self.description:NCSetPoint('TOPLEFT', frame, 'RIGHT', self._textSpacing, -2)
            self.description:NCSetPoint('RIGHT', self, 'RIGHT', 0, 0)
        else
            label:NCSetPoint('LEFT', frame, 'RIGHT', self._textSpacing, 0)
        end
        label:NCSetPoint('RIGHT', self, 'RIGHT', 0, 0)
        return
    elseif align == 'RIGHT' then
        frame:NCSetPoint('RIGHT', self, 'RIGHT', 0, 0)
    elseif align == 'CENTER' then
        frame:NCSetPoint('CENTER', self, 'CENTER', 0, 0)
    else
        frame:NCSetPoint('LEFT', self, 'LEFT', 0, 0)
    end

    if position == 'RIGHT' and self.description:IsShown() then
        -- Split around the icon's middle, so the two lines sit centered on it together
        label:NCSetPoint('BOTTOMLEFT', frame, 'RIGHT', self._textSpacing, 1)
        label:NCSetPoint('RIGHT', self, 'RIGHT', 0, 0)
        self.description:NCSetPoint('TOPLEFT', frame, 'RIGHT', self._textSpacing, -1)
        self.description:NCSetPoint('RIGHT', self, 'RIGHT', 0, 0)
    elseif position == 'RIGHT' then
        label:NCSetPoint('LEFT', frame, 'RIGHT', self._textSpacing, 0)
        label:NCSetPoint('RIGHT', self, 'RIGHT', 0, 0)
    elseif position == 'LEFT' then
        label:NCSetPoint('RIGHT', frame, 'LEFT', -self._textSpacing, 0)
        label:NCSetPoint('LEFT', self, 'LEFT', 0, 0)
    end
end

-- Look --

---@param enabled boolean
function IconMixin:SetEnabled(enabled)
    self._disabled = not enabled or self._locked
    self:SetAlpha(enabled and 1 or self.gui.theme.disabledAlpha)
end

function IconMixin:UpdateColors()
    Kaji.RefreshBackdrop(self.border)
    self:PaintChrome(false)
    local edge = self.gui.theme.widgetBorder
    -- The hover animator only paints while it runs, so the resting border is painted here too
    self._syncBorder(edge[1], edge[2], edge[3], edge[4] or 1)
    for _, chrome in ipairs(self.chromeEdges) do
        chrome:SetColorTexture(edge[1], edge[2], edge[3], edge[4] or 1)
    end
    local border = self._borderColor
    if border then
        self.border:SetBackdropBorderColor(border[1], border[2], border[3], border[4] or 1)
    end

    local theme = self.gui.theme
    local color = self._textColor or theme.textSecondary
    local alpha = self._dimmed and (self._dimmedAlpha or DIMMED_ALPHA) or 1

    self.label:SetTextColor(color[1], color[2], color[3], (color[4] or 1) * alpha)
    self.description:SetTextColor(theme.textMuted[1], theme.textMuted[2], theme.textMuted[3], alpha)
    self.guide:SetColorTexture(theme.widgetBorder[1], theme.widgetBorder[2], theme.widgetBorder[3], 1)
    self.icon:SetDesaturated(self._dimmed)
    self.icon:SetAlpha(alpha)
    if self.canvas then
        self.canvas:SetAlpha(alpha)
    end
    Kaji.PaintMixed(self, self.label)
    if self._hover then
        self:PaintHover()
    end
end

---Eases a hover icon from how it rests to full color on an accent border
function IconMixin:PaintHover()
    local p = self._hoverProgress
    local rest = self._borderColor or BLACK
    local accent = self.gui.theme.accent
    self.border:SetBackdropBorderColor(
        rest[1] + (accent[1] - rest[1]) * p,
        rest[2] + (accent[2] - rest[2]) * p,
        rest[3] + (accent[3] - rest[3]) * p,
        1)

    local alpha = self._dimmed and (self._dimmedAlpha or DIMMED_ALPHA) or 1
    self.icon:SetAlpha(alpha + (1 - alpha) * p)
    self.icon:SetDesaturation(self._dimmed and 1 - p or 0)
end

---Repaints an icon used as a toggle in place, so a click needn't rebuild its row
---@param dimmed boolean
---@param borderColor? number[]
function IconMixin:SetToggleState(dimmed, borderColor)
    self._dimmed = dimmed
    self._borderColor = borderColor
    self:UpdateColors()
end

---The button frame's fill, Button's resting and pressed colors
---@param pressed boolean
function IconMixin:PaintChrome(pressed)
    local theme = self.gui.theme
    local color = pressed and theme.selectedBg or theme.bgMedium
    self.chromeFill:SetColorTexture(color[1], color[2], color[3], pressed and (color[4] or 1) or 0.9)
end

-- Pool --

---@param parent Frame
---@param _ any unused; Icon takes (parent, config)
---@param config table
function IconMixin:OnAcquire(parent, _, config)
    local size = config.size or 24
    local itemID = config.itemID
    local text = config.text
    local spec = text and text.enabled ~= false and TEXT_POSITIONS[text.position or 'RIGHT']

    self:SetParent(parent)
    self:ClearAllPoints()

    self._size = size
    self._align = config.align or 'LEFT'
    self._textPosition = spec and (text.position or 'RIGHT') or nil
    self._textSpacing = (text and text.spacing) or TEXT_SPACING
    self._textColor = text and text.color or nil

    local height = size
    self._tile = config.tile == true
    self._row = config.row == true
    self._previewWidth = (self._tile or self._row) and config.previewWidth or nil

    local description = spec and (self._tile or not spec.stacked) and text.description or nil
    self.gui:ApplyFont(self.description, 'small')
    self.description:SetText(description or '')
    self.description:SetJustifyH(self._tile and 'CENTER' or 'LEFT')
    self.description:SetShown(description ~= nil and description ~= '')

    if spec then
        self.gui:ApplyFont(self.label, text.size or 'normal')
        self.label:SetText(text.text or '')
        self.label:SetJustifyH(self._tile and 'CENTER' or text.justify or spec.justify)
        self.label:SetWordWrap(false)
        self.label:Show()

        if spec.stacked then
            height = size + self._textSpacing + self.label:GetStringHeight()
        end
    else
        self.label:SetText('')
        self.label:Hide()
    end

    if self._row then
        height = config.rowHeight or height
    end
    if self._tile then
        height = config.tileHeight or height
    end
    self:NCSetSize(size, height)
    self.explicitHeight = self._align ~= 'FILL' or nil
    self:LayoutIcon()
    -- A row's or tile's chrome is the widget's own edge
    -- but an icon button's frame sits outside its share
    local pad = (self._row or self._tile) and 0 or BUTTON_PAD
    self.chromeFill:ClearAllPoints()
    self.chromeFill:NCSetPoint('TOPLEFT', self, 'TOPLEFT', -pad, pad)
    self.chromeFill:NCSetPoint('BOTTOMRIGHT', self, 'BOTTOMRIGHT', pad, -pad)

    self.gui:SetTooltip(self, config.tooltipTitle, config.tooltip)
    Kaji.SetMixed(self, config.mixed, DescribeValue)
    self._onClick = config.onClick
    self._onDrag = config.onDrag
    if config.onDrag then
        self:RegisterForDrag('LeftButton')
        self.iconFrame:RegisterForDrag('LeftButton')
    end
    self._button = config.button == true or self._row or self._tile
    self.chromeFill:SetShown(self._button)
    for _, edge in ipairs(self.chromeEdges) do
        edge:SetShown(self._button)
    end
    self.gui:SetFrameGlow(self._glow, 0)
    local interactive = config.tooltip ~= nil or config.onClick ~= nil or config.onDrag ~= nil
    -- A button is one target, as the icon taking the hover from its frame would flicker it
    self.iconFrame:EnableMouse(interactive and not self._button)

    -- With a label the icon is only part of what's seen, so the whole widget is the target
    self:EnableMouse((spec ~= nil or self._button) and interactive)

    -- Floored left of center, a 1px line on an even icon's middle would straddle two
    local linked = config.linkTo
    self.guide:ClearAllPoints()
    if linked then
        self.guide:NCSetPoint('TOPLEFT', linked.iconFrame, 'BOTTOMLEFT', floor(linked._size / 2), 0)
        self.guide:NCSetPoint('BOTTOMLEFT', self.iconFrame, 'TOPLEFT', floor(size / 2), 0)
    end
    self.guide:SetShown(linked ~= nil)
    self._locked = config.disabled == true or nil
    self._disabled = self._locked
    self._dimmed = config.dimmed == true or config.disabled == true
    self._dimmedAlpha = config.dimmedAlpha
    self._hover = config.hover == true
    self._hoverProgress = 0
    self._syncHover(0, 0, 0, 0)
    self._borderColor = config.borderColor

    self.border:SetShown(config.showBorder ~= false)
    self.qualityFrame:SetShown(itemID ~= nil)

    self._itemID = itemID
    if itemID then
        self:SetTexture(GetItemIconByID(itemID) or QUESTION_MARK)
    else
        self:SetTexture(config.texture or QUESTION_MARK)
    end
    self:DrawCanvas(config.draw, size)
    self:UpdateQuality(itemID)

    self:SetAlpha(1)
    self:UpdateColors()
    self:Show()
end

function IconMixin:OnRelease()
    self:DrawCanvas(nil, 0)
    self._row = false
    self._tile = false
    self._previewWidth = nil
    self._locked = nil
    self._onClick = nil
    if self._onDrag then
        self:RegisterForDrag()
        self.iconFrame:RegisterForDrag()
        self._onDrag = nil
    end
    self._disabled = nil
    self._dimmed = false
    self._dimmedAlpha = nil
    self._hover = false
    self._borderColor = nil
    self.guide:Hide()
    -- Never left anchored to an icon that is reused elsewhere
    self.guide:ClearAllPoints()
    self.description:SetText('')
    self.description:Hide()
    self.icon:SetDesaturated(false)
    self.icon:SetAlpha(1)
    self._itemID = nil
    self._textPosition = nil
    self._textColor = nil
    self.explicitHeight = nil
    self:SetTexture(QUESTION_MARK)
    self.qualityTexture:Hide()
    self.label:SetText('')
    self.label:Hide()
    self.iconFrame:EnableMouse(false)
    self:EnableMouse(false)
    Kaji.ClearTooltip(self)
end

Kaji:RegisterWidgetType(WIDGET_TYPE, function(gui)
    ---@type KajiGUIIcon
    local container = CreateFrame('Frame', nil, gui._poolHost)
    container.gui = gui

    local iconFrame = CreateFrame('Frame', nil, container)
    container.iconFrame = iconFrame

    local iconTexture = iconFrame:CreateTexture(nil, 'ARTWORK')
    iconTexture:NCSetPoint('TOPLEFT', 1, -1)
    iconTexture:NCSetPoint('BOTTOMRIGHT', -1, 1)
    iconTexture:NCDisablePixelSnap()
    iconTexture:NCSetZoom()
    container.icon = iconTexture

    -- The border and quality pip are always built and simply hidden when unwanted, so a
    -- recycled icon can never come back missing one
    local border = CreateFrame('Frame', nil, iconFrame, 'BackdropTemplate')
    border:NCSetInside(iconFrame, 0, 0)
    gui:SetBackdrop(border, { border = { 0, 0, 0 }, borderAlpha = 1 })
    container.border = border

    local qualityFrame = CreateFrame('Frame', nil, iconFrame)
    qualityFrame:SetFrameLevel(iconFrame:GetFrameLevel() + 10)
    qualityFrame:NCSetSize(14, 14)
    qualityFrame:NCSetPoint('TOPLEFT', iconFrame, 'TOPLEFT', -4, 4)
    container.qualityFrame = qualityFrame

    local qualityTexture = qualityFrame:CreateTexture(nil, 'OVERLAY')
    qualityTexture:NCSetInside(qualityFrame, 0, 0)
    container.qualityTexture = qualityTexture

    -- Given the theme font up front, as an icon without a label still gets SetText
    local label = container:CreateFontString(nil, 'OVERLAY')
    gui:ApplyFont(label, 'normal')
    label:Hide()
    container.label = label

    local description = container:CreateFontString(nil, 'OVERLAY')
    description:SetJustifyH('LEFT')
    description:SetWordWrap(false)
    gui:ApplyFont(description, 'small')
    description:Hide()
    container.description = description

    -- Behind the icons, so it runs from one icon's bottom edge to the next one's top
    local guide = container:CreateTexture(nil, 'BACKGROUND')
    guide:NCSetWidth(gui.theme.borderSize)
    guide:NCDisablePixelSnap()
    guide:Hide()
    container.guide = guide

    -- Textures on the container itself, so the label always draws over the fill
    -- and the glow under it
    local fill = container:CreateTexture(nil, 'BACKGROUND')
    fill:NCSetPoint('TOPLEFT', container, 'TOPLEFT', -BUTTON_PAD, BUTTON_PAD)
    fill:NCSetPoint('BOTTOMRIGHT', container, 'BOTTOMRIGHT', BUTTON_PAD, -BUTTON_PAD)
    fill:NCDisablePixelSnap()
    fill:Hide()
    container.chromeFill = fill
    local edges = {}
    for i, sides in ipairs({ { 'TOPLEFT', 'TOPRIGHT' }, { 'BOTTOMLEFT', 'BOTTOMRIGHT' }, { 'TOPLEFT', 'BOTTOMLEFT' }, { 'TOPRIGHT', 'BOTTOMRIGHT' } }) do
        local edge = container:CreateTexture(nil, 'BORDER')
        edge:NCSetPoint(sides[1], fill, sides[1], 0, 0)
        edge:NCSetPoint(sides[2], fill, sides[2], 0, 0)
        if i <= 2 then
            edge:NCSetHeight(1)
        else
            edge:NCSetWidth(1)
        end
        edge:NCDisablePixelSnap()
        edge:Hide()
        edges[i] = edge
    end
    container.chromeEdges = edges
    container._glow = gui:CreateFrameGlow(fill, gui.theme.glowReach, container)
    container._animateBorder, container._syncBorder = Core.Animations:CreateHoverColorAnimator(container,
        function(r, g, b, a)
            for _, edge in ipairs(edges) do
                edge:SetColorTexture(r, g, b, a or 1)
            end
        end,
        gui.theme.widgetBorder, gui.theme.accent, gui.theme.animDuration)

    -- One tween drives border, alpha and color together, using only its alpha channel
    container._animateHover, container._syncHover = Core.Animations:CreateColorAnimator(container, function(_, _, _, progress)
        container._hoverProgress = progress
        if container._hover then
            container:PaintHover()
        end
    end, { 0, 0, 0, 0 }, gui.theme.animDuration)

    -- Set once, reading the tooltip off the container, so a recycled icon can never show the
    -- previous occupant's content (see gui:SetTooltip)
    iconFrame:SetScript('OnEnter', function()
        if container._hover then
            container._animateHover(0, 0, 0, 1)
        end
        Kaji.ShowTooltip(container)
    end)
    iconFrame:SetScript('OnLeave', function()
        if container._hover then
            container._animateHover(0, 0, 0, 0)
        end
        Kaji.HideTooltip()
    end)
    container:SetScript('OnEnter', function(self)
        if self._button and not self._disabled then
            self.gui:SetFrameGlow(self._glow, Kaji.GLOW_HOVER)
            self._animateBorder(true)
        end
        Kaji.ShowTooltip(self)
    end)
    container:SetScript('OnLeave', function(self)
        if self._button then
            self.gui:SetFrameGlow(self._glow, 0)
            self._animateBorder(false)
            self:PaintChrome(false)
        end
        Kaji.HideTooltip()
    end)
    container:SetScript('OnMouseDown', function(self)
        if self._button and not self._disabled then
            self:PaintChrome(true)
        end
    end)

    local function Click(self, button)
        if container._button then
            container:PaintChrome(false)
        end
        if container._onClick and not container._disabled and self:IsMouseOver() then
            Core:SafeCall(container._onClick, button)
        end
    end
    iconFrame:SetScript('OnMouseUp', Click)
    container:SetScript('OnMouseUp', Click)

    local function Drag()
        if container._onDrag and not container._disabled then
            Core:SafeCall(container._onDrag)
        end
    end
    iconFrame:SetScript('OnDragStart', Drag)
    container:SetScript('OnDragStart', Drag)

    return Mixin(container, IconMixin)
end)

-- Create --

---@param parent Frame
---@param label? string
---@param config? KajiGUIIconConfig
---@return KajiGUIIcon
function InstanceMixin:CreateIcon(parent, label, config)
    return self:BuildWidget(WIDGET_TYPE, parent, label, config)
end

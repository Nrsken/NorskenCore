---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local pixel = Core.Pixel

--[[
# Row

A card's row, sharing its width among its widgets by share, fixed width or column

## Example

card:Row(40, 8):Slider(L['Thickness'], { width = 0.5, value = db.Thickness })
]]

local CreateFrame = CreateFrame
local tinsert = table.insert
local ipairs = ipairs
local abs = math.abs
local Mixin = Mixin
local pairs = pairs

local ROW_TYPE = 'Row'
local STRIPE_ALPHA = 0.05

---@class KajiGUIRowMixin
local RowMixin = {}

-- Layout --

---Fits the row to a widget that measured its own content and reflows the card around it
---Everything above is anchored, so the row, card and stack all need to know
---@param height number
function RowMixin:SetContentHeight(height)
    height = pixel.ToPixelGrid(height)
    if abs(height - (self._rowHeight or 0)) < 0.5 then return end

    self._rowHeight = height
    self._layoutHeight = height
    self:NCSetHeight(height)

    local card = self._card
    if not card then return end

    card:Relayout()
    if card._onHeightChanged then
        card._onHeightChanged(card)
    end
end

---SetContentHeight for several self-sizing widgets side by side, the row takes the tallest
---@param widget Frame
---@param height number
function RowMixin:SetWidgetHeight(widget, height)
    self._widgetHeights = self._widgetHeights or {}
    self._widgetHeights[widget] = height

    local tallest = 0
    for _, h in pairs(self._widgetHeights) do
        if h > tallest then
            tallest = h
        end
    end
    self:SetContentHeight(tallest)
end

---Adds a widget at a share of the row, the shares summing to 1 unless one is 'fill'
---@param widget Frame
---@param widthPct? number|'fill' 'fill' takes what the other widgets leave, one per row
---@param spacing? number
---@param xOffset? number
---@param yOffset? number
---@param fixedWidth? number pixels, in place of a share of the row
---@param columnAt? number where in the row (0..1) it starts
function RowMixin:AddWidget(widget, widthPct, spacing, xOffset, yOffset, fixedWidth, columnAt)
    widthPct = widthPct or 0.5
    spacing = spacing or self.gui.theme.paddingSmall
    xOffset = xOffset or 0
    yOffset = yOffset or 0

    widget:SetParent(self)

    if not widget.explicitHeight then
        widget:NCSetHeight(self._rowHeight)
    end

    widget._widthPct = widthPct
    widget._spacing = spacing
    widget._xOffset = xOffset
    widget._yOffset = yOffset
    widget._fixedWidth = fixedWidth
    widget._columnAt = columnAt
    tinsert(self.widgets, widget)

    self:LayoutWidgets(self:GetWidth())
end

---Resolves every child's width from the row's own, left to right
---Runs on every insert, as a pooled row keeps its old width and never fires OnSizeChanged
---@param width number
function RowMixin:LayoutWidgets(width)
    if not width or width <= 0 then return end

    local pad = self.gui.theme.paddingSmall
    local indent = self._indent
    local x = indent
    width = width - x
    local count = #self.widgets
    -- An even row shares the width left after the gaps, so equal shares come out equally wide
    -- Otherwise each starts at its share of the full width, so columns line up across rows
    local gaps = 0
    if self._even then
        for i, widget in ipairs(self.widgets) do
            if i < count then
                gaps = gaps + (widget._spacing or pad)
            end
        end
    end

    local widths, spacings, fill, used = {}, {}, nil, 0
    for i, widget in ipairs(self.widgets) do
        local spacing = (i == count) and 0 or (widget._spacing or pad)
        spacings[i] = spacing
        if widget._widthPct == 'fill' then
            fill = i
        else
            widths[i] = widget._fixedWidth or (self._even and (width - gaps) * widget._widthPct or width * widget._widthPct - spacing)
        end
        used = used + (widths[i] or 0) + spacing
    end
    if fill then
        widths[fill] = width - used
    end

    for i, widget in ipairs(self.widgets) do
        local spacing = spacings[i]
        local widgetWidth = widths[i]
        if widget._columnAt then
            x = indent + width * widget._columnAt
        end
        widget:ClearAllPoints()
        widget:NCSetPoint('TOPLEFT', self, 'TOPLEFT', x + (widget._xOffset or 0), widget._yOffset or 0)
        widget:NCSetWidth(widgetWidth)
        -- Widgets laying out from their width are told directly, as an unchanged width
        -- raises no OnSizeChanged for them either
        if widget.OnLayout then
            widget:OnLayout(widgetWidth)
        end
        x = x + widgetWidth + spacing
    end
end

-- Look --

---A thin rule along the row's bottom edge, for table-like lists
---@param shown boolean
function RowMixin:SetDivider(shown)
    if shown and not self._divider then
        local line = self:CreateTexture(nil, 'BACKGROUND')
        line:NCSetHeight(self.gui.theme.borderSize)
        line:NCSetPoint('BOTTOMLEFT', self, 'BOTTOMLEFT', 0, 0)
        line:NCSetPoint('BOTTOMRIGHT', self, 'BOTTOMRIGHT', 0, 0)
        line:NCDisablePixelSnap()
        self._divider = line
    end
    if not self._divider then return end

    local color = self.gui.theme.border
    self._divider:SetColorTexture(color[1], color[2], color[3], 1)
    self._divider:SetShown(shown)
end

---A light band behind the row for striping long lists, reaching into the card's padding
---@param shown boolean
function RowMixin:SetStripe(shown)
    if shown and not self._stripe then
        local band = self:CreateTexture(nil, 'BACKGROUND', nil, -1)
        local inset = self.gui.theme.paddingSmall
        band:NCSetPoint('TOPLEFT', self, 'TOPLEFT', -inset, 0)
        band:NCSetPoint('BOTTOMRIGHT', self, 'BOTTOMRIGHT', inset, 0)
        self._stripe = band
    end
    if not self._stripe then return end

    -- A white wash, as the background shades sit too close together to read
    self._stripe:SetColorTexture(1, 1, 1, STRIPE_ALPHA)
    self._stripe:SetShown(shown)
end

-- Pool --

---@param parent Frame
---@param _ any unused, as Row takes (parent, config)
---@param config KajiGUIRowConfig
function RowMixin:OnAcquire(parent, _, config)
    local height = config.height or 24
    self._indent = config.indent or 0

    self:SetParent(parent)
    self:ClearAllPoints()
    self:NCSetHeight(height)
    self._rowHeight = height
    self:SetAlpha(1)
    self:Show()
end

function RowMixin:OnRelease()
    -- A row owns its widgets, so a card teardown reclaims the whole subtree
    self.gui:ReleaseAll(self.widgets)
    if self._divider then
        self._divider:Hide()
    end
    if self._stripe then
        self._stripe:Hide()
    end
    self._card = nil
    self._rowHeight = 24
    self._indent = 0
    self._even = nil
    self._flush = nil
    self._layoutHeight = nil
    self._layoutSpacing = nil
    self._layoutOffsetY = nil
    self._widgetHeights = nil
end

Kaji:RegisterWidgetType(ROW_TYPE, function(gui)
    ---@type KajiGUIRow
    local row = CreateFrame('Frame', nil, gui._poolHost)
    row.gui = gui
    row:EnableMouse(false)
    row.widgets = {}
    row._rowHeight = 24
    row._indent = 0

    Mixin(row, RowMixin)
    row:SetScript('OnSizeChanged', function(self, width) self:LayoutWidgets(width) end)

    return row
end)

-- Create --

---Horizontal layout container. Widget widths resolve on resize
---@param parent Frame
---@param height? number
---@param indent? number left inset before the first widget
---@return KajiGUIRow
function InstanceMixin:CreateRow(parent, height, indent)
    return self:BuildWidget(ROW_TYPE, parent, nil, { height = height, indent = indent })
end

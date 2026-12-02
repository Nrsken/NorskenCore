---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin

--[[
# Text

A titled block of body text, boxed if asked, that can size itself to its wrapped text and push that
height up through its row

## Example

row:Text(L['Note'], {
    width = 1,
    text = { L['First point'], L['Second point'] }, -- A string, a bulleted list or a function giving either
    height = 34, -- Without one the block sizes to its wrapped text
    autoHeight = true, -- Size to the text even with a height, which holds until measured
    minHeight = 20,
    bgMode = 'show', -- 'show', 'border' or 'hide'
    justify = 'LEFT',
    link = { onClick = OpenFonts, tooltip = L['Open Fonts'] },
})
]]

local CreateFrame = CreateFrame
local tconcat = table.concat
local ipairs = ipairs
local abs = math.abs
local max = math.max
local Mixin = Mixin
local type = type

local WIDGET_TYPE = 'Text'
local BLACK = { 0, 0, 0 }

-- Every bgMode builds the same frame, only what shows differs
local BG_MODES = {
    show   = { bg = 'bgDark', bgAlpha = 1, border = 'widgetBorder', borderAlpha = 1 },
    border = { bg = BLACK, bgAlpha = 0, border = BLACK, borderAlpha = 1 },
    hide   = { bg = BLACK, bgAlpha = 0, border = BLACK, borderAlpha = 0 },
}

---@class KajiGUITextMixin
local TextMixin = {}

-- Body --

---Flattens the body, which may be a string, a bulleted list or a provider for either
---@param input? KajiGUITextBody
---@return string
function TextMixin:ResolveBody(input)
    if type(input) == 'function' then
        input = input()
    end
    if type(input) == 'table' then
        local lines = {}
        for i, v in ipairs(input) do
            lines[i] = self.gui:AccentText('• ') .. v
        end
        return tconcat(lines, '\n')
    end
    return input or ''
end

---Sizes the block to its wrapped text at the given width and passes the height up
---@param width? number
function TextMixin:Measure(width)
    -- No width yet means the row has not been laid out, so OnSizeChanged brings us back
    if not self._autoHeight or not width or width <= 0 then return end

    self.label:NCSetWidth(width - self._linkReserve)
    local desired = max(self._titleSpacer + (self.label:GetStringHeight() or 0) + self.gui.theme.paddingSmall,
        self._minHeight)
    -- Bailing on an unchanged height stops a resize and OnSizeChanged loop
    if self._measured and abs(desired - self._measured) < 0.5 then return end

    self._measured = desired
    self.container:NCSetHeight(desired)
    self:NCSetHeight(desired)

    local owner = self:GetParent()
    if owner and owner.SetContentHeight then
        owner:SetContentHeight(desired)
    end
end

---Measures against the width the row just resolved, the only remeasure for an auto-height
---block re-acquired at the same width, which raises no OnSizeChanged
---@param width number
function TextMixin:OnLayout(width)
    self:Measure(width)
end

---Replaces the body text, remeasuring when the block sizes itself
---@param text KajiGUITextBody
function TextMixin:SetText(text)
    self.label:SetText(self:ResolveBody(text))
    self:Measure(self:GetWidth())
end

-- State --

---@param enabled boolean
function TextMixin:SetEnabled(enabled)
    self:SetAlpha(enabled and 1 or self.gui.theme.disabledAlpha)
end

function TextMixin:UpdateColors()
    local theme = self.gui.theme
    Kaji.RefreshBackdrop(self.container)
    self.title:SetTextColor(theme.textSecondary[1], theme.textSecondary[2], theme.textSecondary[3], 1)
    self.label:SetTextColor(theme.textSecondary[1], theme.textSecondary[2], theme.textSecondary[3], 1)
end

-- Pool --

---@param parent Frame
---@param titleText? string
---@param config table
function TextMixin:OnAcquire(parent, titleText, config)
    local rowHeight = config.height or 34

    -- A height means the caller sized the box, so keep it unless they opt back in
    local autoHeight = config.autoHeight
    if autoHeight == nil then
        autoHeight = config.height == nil
    end

    self._autoHeight = autoHeight and true or false
    self._minHeight = config.minHeight or 0
    self._measured = nil
    self._linkReserve = config.link and Kaji.LINK_WIDTH or 0

    self:SetParent(parent)
    self:ClearAllPoints()
    self:NCSetHeight(rowHeight)
    self.container:NCSetHeight(rowHeight)
    -- Keeps the row from stamping its own height back over the measured one
    self.explicitHeight = self._autoHeight or nil

    self.container._kajiBackdrop = BG_MODES[config.bgMode] or BG_MODES.hide
    Kaji.RefreshBackdrop(self.container)

    local hasTitle = titleText ~= nil and titleText ~= ''
    self.title:SetText(hasTitle and titleText or '')
    self._titleSpacer = hasTitle and (self.title:GetStringHeight() + 6) or 0

    -- Auto sizing anchors one corner and sets the width, so GetStringHeight is right away
    -- the wrapped height, as pinning both sides only resolves the width a layout pass later
    self.label:ClearAllPoints()
    self.label:NCSetPoint('TOPLEFT', self.container, 'TOPLEFT', 0, -self._titleSpacer)
    -- Set both ways as a pooled block that was auto-sized last time would keep TOP
    if self._autoHeight then
        self.label:SetJustifyV('TOP')
    else
        self.label:SetJustifyV('MIDDLE')
        self.label:NCSetPoint('BOTTOMRIGHT', self.container, 'BOTTOMRIGHT', -self._linkReserve, 0)
    end
    self.label:SetJustifyH(config.justify or 'LEFT')
    self.label:SetText(self:ResolveBody(config.text))
    self.gui:SetLink(self, nil, config.link, self.container)

    self:SetAlpha(1)
    self:UpdateColors()
    self:Show()
end

function TextMixin:OnRelease()
    self.title:SetText('')
    self.label:SetText('')
    self.label:SetJustifyH('LEFT')
    self.explicitHeight = nil
    self._measured = nil
end

Kaji:RegisterWidgetType(WIDGET_TYPE, function(gui)
    ---@type KajiGUIText
    local row = CreateFrame('Frame', nil, gui._poolHost)
    row.gui = gui
    row._linkReserve = 0

    local container = CreateFrame('Frame', nil, row, 'BackdropTemplate')
    container:NCSetPoint('TOPLEFT', row, 'TOPLEFT', 0, 0)
    container:NCSetPoint('TOPRIGHT', row, 'TOPRIGHT', 0, 0)
    gui:SetBackdrop(container, BG_MODES.hide)
    row.container = container

    local title = container:CreateFontString(nil, 'OVERLAY')
    title:NCSetPoint('TOPLEFT', container, 'TOPLEFT', 1, -1)
    title:NCSetPoint('TOPRIGHT', container, 'TOPRIGHT', -1, -1)
    title:NCSetHeight(18)
    title:SetJustifyH('LEFT')
    gui:ApplyFont(title, 'large')
    row.title = title

    local label = container:CreateFontString(nil, 'OVERLAY')
    label:SetJustifyH('LEFT')
    label:SetSpacing(4)
    label:SetWordWrap(true)
    label:SetNonSpaceWrap(true)
    gui:ApplyFont(label, 'small')
    row.label = label
    container.label = label

    Mixin(row, TextMixin)
    row:SetScript('OnSizeChanged', function(self, width) self:Measure(width) end)

    return row
end)

-- Create --

---@param parent Frame
---@param titleText? string
---@param config? KajiGUITextConfig
---@return KajiGUIText
function InstanceMixin:CreateText(parent, titleText, config)
    return self:BuildWidget(WIDGET_TYPE, parent, titleText, config)
end

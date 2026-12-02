---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin

--[[
# ListRow

A clickable list line, a short accent label left and its description right

## Example

card:Row(20, 0):Stripe(even):ListRow('%1.p', {
    width = 1,
    text = L['Time left'],
    labelWidth = 96,
    height = 20,
    tooltip = L['Inserts the time left'],
    callback = function()
        Insert('%1.p')
    end,
})
]]

local CreateFrame = CreateFrame
local Mixin = Mixin

local WIDGET_TYPE = 'ListRow'
local LABEL_WIDTH = 96
local GAP = 8

---@class KajiGUIListRowMixin
local ListRowMixin = {}

-- State --

---@param enabled boolean
function ListRowMixin:SetEnabled(enabled)
    self:SetAlpha(enabled and 1 or self.gui.theme.disabledAlpha)
    self:EnableMouse(enabled)
end

function ListRowMixin:UpdateColors()
    local theme = self.gui.theme
    local secondary, accent = theme.textSecondary, theme.accent
    self.label:SetTextColor(accent[1], accent[2], accent[3], 1)
    self.text:SetTextColor(secondary[1], secondary[2], secondary[3], 1)
    self.gui:SetRowSelection(self, 0, self.selection.hoverTo, true)
end

-- Pool --

---@param parent Frame
---@param labelText string
---@param config KajiGUIListRowConfig
function ListRowMixin:OnAcquire(parent, labelText, config)
    self:SetParent(parent)
    self:ClearAllPoints()
    self:NCSetHeight(config.height or 20)

    self.label:NCSetWidth(config.labelWidth or LABEL_WIDTH)
    self.label:SetText(labelText)
    self.text:SetText(config.text or '')
    self._callback = config.callback
    self.gui:SetTooltip(self, labelText, config.tooltip)

    self:EnableMouse(true)
    self:SetAlpha(1)
    self:UpdateColors()
    self:Show()
end

function ListRowMixin:OnRelease()
    self._callback = nil
    self.label:SetText('')
    self.text:SetText('')
    self.gui:SetRowSelection(self, 0, 0, true)
    Kaji.ClearTooltip(self)
end

Kaji:RegisterWidgetType(WIDGET_TYPE, function(gui)
    ---@type KajiGUIListRow
    local row = Mixin(CreateFrame('Button', nil, gui._poolHost), ListRowMixin)
    row.gui = gui
    gui:CreateRowSelection(row)

    local label = row:CreateFontString(nil, 'OVERLAY')
    label:NCSetPoint('LEFT', row, 'LEFT', GAP / 2, 0)
    label:SetJustifyH('LEFT')
    label:SetWordWrap(false)
    gui:ApplyFont(label, 'small')
    row.label = label

    local text = row:CreateFontString(nil, 'OVERLAY')
    text:NCSetPoint('LEFT', label, 'RIGHT', GAP, 0)
    text:NCSetPoint('RIGHT', row, 'RIGHT', -GAP / 2, 0)
    text:SetJustifyH('RIGHT')
    text:SetWordWrap(false)
    gui:ApplyFont(text, 'small')
    row.text = text

    row:SetScript('OnUpdate', function(self, elapsed)
        gui:StepRowSelection(self, elapsed)
    end)
    row:SetScript('OnEnter', function(self)
        gui:SetRowSelection(self, 0, 1)
        Kaji.ShowTooltip(self)
    end)
    row:SetScript('OnLeave', function(self)
        gui:SetRowSelection(self, 0, 0)
        Kaji.HideTooltip()
    end)
    row:SetScript('OnClick', function(self) Core:SafeCall(self._callback) end)

    return row
end)

-- Create --

---@param parent Frame
---@param labelText string
---@param config? KajiGUIListRowConfig
---@return KajiGUIListRow
function InstanceMixin:CreateListRow(parent, labelText, config)
    return self:BuildWidget(WIDGET_TYPE, parent, labelText, config)
end

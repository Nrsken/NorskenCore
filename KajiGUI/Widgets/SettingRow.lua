---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin

--[[
# SettingRow

A setting as a full width line, its label left and its switch, slider or dropdown right. A line
with a switch clicks anywhere. card:SettingRows builds a list of them

## Example

card:Row(40, 0):Divider():SettingRow(L['Chat Messages'], {
    width = 1,
    tooltip = L['Says in chat when a log starts or stops.'],
    value = db.ChatMessages,
    default = true, -- A tooltip line naming it, for a CVar
    slider = { min = 1, max = 10, step = 1 }, -- In place of the switch, for a number
    options = { { value = 'All', text = L['All'] } }, -- Or a dropdown's, for a pick
    media = 'sound', -- Or a searchable dropdown of LSM media
    link = { onClick = OpenFonts, tooltip = L['Open Fonts'] },
    callback = function(checked)
        db.ChatMessages = checked
    end,
})
]]

local CreateFrame = CreateFrame
local Mixin = Mixin

local WIDGET_TYPE = 'SettingRow'
local SWITCH_WIDTH = 48
local FIELD_SHARE = 0.45 -- A slider's or dropdown's part of the row's width

---@class KajiGUISettingRowMixin
local SettingRowMixin = {}

-- Layout --

---@param width number
function SettingRowMixin:OnLayout(width)
    local controlWidth = self.checkbox and SWITCH_WIDTH or width * FIELD_SHARE
    self.control:NCSetWidth(controlWidth)
    -- Up to the control, so a long label is cut off instead of running under it
    local labelWidth = width - controlWidth - self.gui.theme.paddingSmall * 3
    if self._link then
        labelWidth = labelWidth - Kaji.LINK_WIDTH
        -- Sized to its text when that fits, as the link follows the label's right edge
        if self.label:GetUnboundedStringWidth() <= labelWidth then
            self.label:SetWidth(0)
            return
        end
    end
    self.label:NCSetWidth(labelWidth)
end

-- State --

---@param enabled boolean
function SettingRowMixin:SetEnabled(enabled)
    self.label:SetAlpha(enabled and 1 or self.gui.theme.disabledAlpha)
    self.control:SetEnabled(enabled)
    self:EnableMouse(enabled)
end

---@return any
function SettingRowMixin:GetValue()
    return self.control:GetValue()
end

---@param value any a switch's boolean, a slider's number or a dropdown's pick
function SettingRowMixin:SetValue(value)
    self.control:SetValue(value)
end

function SettingRowMixin:UpdateColors()
    local secondary = self.gui.theme.textSecondary
    self.label:SetTextColor(secondary[1], secondary[2], secondary[3], 1)
    self.gui:SetRowSelection(self, 0, self.selection.hoverTo, true)
end

-- Pool --

---@param parent Frame
---@param labelText string
---@param config KajiGUISettingRowConfig
function SettingRowMixin:OnAcquire(parent, labelText, config)
    self:SetParent(parent)
    self:ClearAllPoints()
    self.label:SetText(labelText)

    self.checkbox = nil
    local range = config.slider
    if range then
        self.control = self.gui:CreateSlider(self, nil, {
            bare = true,
            min = range.min,
            max = range.max,
            step = range.step,
            value = config.value,
            callback = config.callback,
        })
    elseif config.options or config.media then
        self.control = self.gui:CreateDropdown(self, nil, {
            bare = true,
            options = config.options,
            media = config.media,
            searchable = config.media ~= nil,
            value = config.value,
            callback = config.callback,
        })
    else
        self.checkbox = self.gui:CreateCheckbox(self, nil, { bare = true, value = config.value, callback = config.callback })
        self.control = self.checkbox
    end
    self.control:NCSetPoint('RIGHT', self, 'RIGHT', -self.gui.theme.paddingSmall, 0)

    if config.tooltip or config.default ~= nil then
        local tooltip = { text = config.tooltip, default = config.default }
        self.gui:SetTooltip(self, labelText, tooltip)
        self.gui:SetTooltip(self.control, labelText, tooltip)
    end

    self.gui:SetLink(self, self.label, config.link)
    self:SetEnabled(true)
    self:UpdateColors()
    self:Show()
end

function SettingRowMixin:OnRelease()
    self.gui:ReleaseWidget(self.control)
    Kaji.ClearTooltip(self)
    self.label:SetText('')
    self.gui:SetRowSelection(self, 0, 0, true)
end

Kaji:RegisterWidgetType(WIDGET_TYPE, function(gui)
    ---@type KajiGUISettingRow
    local row = Mixin(CreateFrame('Button', nil, gui._poolHost), SettingRowMixin)
    row.gui = gui
    gui:CreateRowSelection(row, nil, 'center')

    local label = row:CreateFontString(nil, 'OVERLAY')
    label:NCSetPoint('LEFT', row, 'LEFT', gui.theme.paddingSmall, 0)
    label:SetJustifyH('LEFT')
    label:SetWordWrap(false)
    gui:ApplyFont(label, 'small')
    row.label = label

    row:SetScript('OnUpdate', function(self, elapsed)
        gui:StepRowSelection(self, elapsed)
    end)
    row:SetScript('OnEnter', function(self)
        Kaji.ShowTooltip(self)
        if self.checkbox then
            gui:SetRowSelection(self, 0, 1)
            self.checkbox:SetHovered(true)
        end
    end)
    row:SetScript('OnLeave', function(self)
        Kaji.HideTooltip()
        if self.checkbox then
            gui:SetRowSelection(self, 0, 0)
            self.checkbox:SetHovered(false)
        end
    end)
    row:SetScript('OnClick', function(self)
        if self.checkbox then
            self.checkbox:Toggle()
        end
    end)

    return row
end)

-- Create --

---@param parent Frame
---@param labelText string
---@param config? KajiGUISettingRowConfig
---@return KajiGUISettingRow
function InstanceMixin:CreateSettingRow(parent, labelText, config)
    return self:BuildWidget(WIDGET_TYPE, parent, labelText, config)
end

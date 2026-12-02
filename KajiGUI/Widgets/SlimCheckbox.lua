---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local pixel = Core.Pixel
local L = Core.L

--[[
# SlimCheckbox

A compact square tick for dense grids and lists, with an optional label to its right. With tristate
it steps off, must be and must not be (nil, true, false), left click forward and right click back

## Example

row:SlimCheckbox(L['Show on bars'], {
    value = db.Show,
    callback = function(checked)
        db.Show = checked
    end,
    tristate = false,
    align = 'LEFT', -- Or 'CENTER' in its share of the row
    height = 20, -- The box and 4px by default
    tooltip = L['Shows the icon on bars'],
    notice = { level = 'info', text = L['Only on bars'] },
    mixed = { { name = 'Display 1', value = true }, { name = 'Display 2', value = false } },
})
]]

local CreateFrame = CreateFrame
local format = string.format
local Mixin = Mixin

local WIDGET_TYPE = 'SlimCheckbox'
local BOX_SIZE = 16

---@param value boolean
---@return string
local function DescribeValue(value)
    return value and L['On'] or L['Off']
end

---@param value boolean?
---@return string
local function DescribeTriState(value)
    if value == nil then
        return L['Off']
    end
    return value and L['Must be'] or L['Must not be']
end

---@class KajiGUISlimCheckboxMixin
local SlimCheckboxMixin = {}

-- State --

---@param instant? boolean
function SlimCheckboxMixin:ApplyState(instant)
    local theme = self.gui.theme
    local state = self._state
    -- Kept through off, so a cross fades out as a cross
    if self._tristate and state ~= nil then
        self.box:SetTriState(state)
    end
    self.box:SetChecked(state ~= nil and (state or self._tristate), instant)
    self.box:SetHovered(self._hovered, instant)

    local text = state and theme.textPrimary or theme.textSecondary
    if self._tristate and state ~= nil then
        text = state and theme.success or theme.error
    end
    self:WriteLabel()
    self.label:SetTextColor(text[1], text[2], text[3], 1)
    Kaji.PaintMixed(self, self.label)
end

-- Must not be reads as Not and the label
function SlimCheckboxMixin:WriteLabel()
    if self._tristate and self._state == false then
        self.label:SetText(format(L['Not %s'], self._labelText))
    else
        self.label:SetText(self._labelText)
    end
end

---Left steps forward and right steps back through off, must be and must not be
---@param back boolean
function SlimCheckboxMixin:StepTriState(back)
    local state = self._state
    if back then
        if state == nil then
            self._state = false
        elseif state == false then
            self._state = true
        else
            self._state = nil
        end
    elseif state == nil then
        self._state = true
    elseif state == true then
        self._state = false
    else
        self._state = nil
    end
end

-- Layout --

---Places the box for the current alignment, only final once the row has resolved the width
---@param width? number
function SlimCheckboxMixin:LayoutContent(width)
    width = width or self:GetWidth()
    local size = BOX_SIZE
    local x = 0
    if self._align == 'CENTER' and width and width > size then
        x = pixel.CenterOffset(width, size)
    end
    local y = pixel.CenterOffset(self:GetHeight(), size)

    self.box:ClearAllPoints()
    self.box:NCSetPoint('TOPLEFT', self, 'TOPLEFT', x, -y)
end

---@param width number
function SlimCheckboxMixin:OnLayout(width)
    self:LayoutContent(width)
end

-- Value --

---@param enabled boolean
function SlimCheckboxMixin:SetEnabled(enabled)
    self.box:SetEnabled(enabled)
    self:SetAlpha(enabled and 1 or self.gui.theme.disabledAlpha)
    self.button:EnableMouse(enabled)
end

---@return boolean?
function SlimCheckboxMixin:GetValue()
    return self._state
end

---The box, the gap and the label, for placing it outside a row
---@return number
function SlimCheckboxMixin:GetFitWidth()
    return BOX_SIZE + self.gui.theme.toggleLabelGap + self.label:GetStringWidth()
end

---@param value boolean?
function SlimCheckboxMixin:SetValue(value)
    if self._tristate then
        self._state = value
    else
        self._state = value == true
    end
    self:ApplyState(true)
end

function SlimCheckboxMixin:UpdateColors()
    self.box:Repaint()
    self:ApplyState(true)
end

-- Pool --

---@param parent Frame
---@param labelText? string
---@param config table
function SlimCheckboxMixin:OnAcquire(parent, labelText, config)
    self:SetParent(parent)
    self:ClearAllPoints()
    self:NCSetHeight(config.height or BOX_SIZE + 4)
    self.explicitHeight = true

    -- Mixed shows unticked, so a click ticks them all
    self._tristate = config.tristate == true
    if self._tristate then
        self._state = config.value
        if config.mixed then
            self._state = nil
        end
    else
        self._state = not config.mixed and config.value == true
    end
    self._hovered = false
    self._align = config.align == 'CENTER' and 'CENTER' or 'LEFT'
    self._callback = config.callback

    -- Written before the notice, which measures it
    self._labelText = labelText or ''
    self:WriteLabel()
    self.label:SetShown(labelText ~= nil and labelText ~= '')
    self.gui:SetTooltip(self, labelText, config.tooltip)
    self.gui:SetNotice(self, self.label, config.notice)
    Kaji.SetMixed(self, config.mixed, self._tristate and DescribeTriState or DescribeValue)
    self.button:RegisterForClicks(self._tristate and 'AnyUp' or 'LeftButtonUp')

    self.button:EnableMouse(true)
    self.box:SetEnabled(true)
    self:SetAlpha(1)
    self:LayoutContent()
    self:UpdateColors()
    self:Show()

    if labelText then
    end
end

function SlimCheckboxMixin:OnRelease()
    self._callback = nil
    self._state = false
    self._tristate = false
    self._hovered = false
    self.box:SetTriState(nil)
    self._labelText = ''
    self.label:SetText('')
    Kaji.ClearTooltip(self)
end

Kaji:RegisterWidgetType(WIDGET_TYPE, function(gui)
    ---@type KajiGUISlimCheckbox
    local row = CreateFrame('Frame', nil, gui._poolHost)
    row.gui = gui

    local box = gui:CreateTickBox(row, BOX_SIZE)
    row.box = box

    local label = row:CreateFontString(nil, 'OVERLAY')
    label:NCSetPoint('LEFT', box, 'RIGHT', gui.theme.toggleLabelGap, 0)
    label:NCSetPoint('RIGHT', row, 'RIGHT', 0, 0)
    label:SetJustifyH('LEFT')
    label:SetWordWrap(false)
    gui:ApplyFont(label, 'normal')
    row.label = label

    -- The whole share clicks, box and label as one, so a matrix cell is an easy target
    local button = CreateFrame('Button', nil, row)
    button:SetAllPoints(row)
    button:RegisterForClicks('LeftButtonUp')
    row.button = button

    Mixin(row, SlimCheckboxMixin)

    button:SetScript('OnClick', function(_, mouse)
        row._mixed = nil -- ApplyState below repaints the label plain
        if row._tristate then
            row:StepTriState(mouse == 'RightButton')
        else
            row._state = not row._state
        end
        row:ApplyState()
        Core:SafeCall(row._callback, row._state)
    end)
    button:SetScript('OnEnter', function()
        row._hovered = true
        row:ApplyState()
        Kaji.ShowTooltip(row)
    end)
    button:SetScript('OnLeave', function()
        row._hovered = false
        row:ApplyState()
        Kaji.HideTooltip()
    end)

    return row
end)

-- Create --

---@param parent Frame
---@param labelText? string
---@param config? KajiGUISlimCheckboxConfig
---@return KajiGUISlimCheckbox
function InstanceMixin:CreateSlimCheckbox(parent, labelText, config)
    return self:BuildWidget(WIDGET_TYPE, parent, labelText, config)
end

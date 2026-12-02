---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin

--[[
# Radio

One option of a pick-one choice, rebuilt on its callback so the chosen one's rows sit under it

## Example

previous = card:Row(34):Radio(mode.text, {
    description = mode.description,
    selected = db.Mode == mode.id,
    tooltip = L['How the bar fills'],
    linkTo = previous, -- The option above, joined to this one by a guide line
    callback = function()
        db.Mode = mode.id
        card:Rebuild()
    end,
})
]]

local CreateFrame = CreateFrame
local Mixin = Mixin

local WIDGET_TYPE = 'Radio'
local DOT_SIZE = 14
local TITLE_HEIGHT = 16
local DESCRIPTION_HEIGHT = 16

---@class KajiGUIRadioMixin
local RadioMixin = {}

-- State --

---@param instant? boolean
function RadioMixin:ApplyState(instant)
    local theme = self.gui.theme
    self.dot:SetChecked(self._selected, instant)
    self.dot:SetHovered(self._hovered, instant)

    local title = self._selected and theme.accent or theme.textPrimary
    self.title:SetTextColor(title[1], title[2], title[3], 1)
    self.description:SetTextColor(theme.textMuted[1], theme.textMuted[2], theme.textMuted[3], 1)
    self.guide:SetColorTexture(theme.widgetBorder[1], theme.widgetBorder[2], theme.widgetBorder[3], 1)
end

---@param enabled boolean
function RadioMixin:SetEnabled(enabled)
    self.dot:SetEnabled(enabled)
    self:SetAlpha(enabled and 1 or self.gui.theme.disabledAlpha)
    self.button:EnableMouse(enabled)
end

---@return boolean
function RadioMixin:GetValue()
    return self._selected
end

---@param selected boolean
function RadioMixin:SetValue(selected)
    self._selected = selected == true
    self:ApplyState(true)
end

function RadioMixin:UpdateColors()
    self.dot:Repaint()
    self:ApplyState(true)
end

-- Pool --

---@param parent Frame
---@param titleText? string
---@param config table
function RadioMixin:OnAcquire(parent, titleText, config)
    local hasDescription = config.description ~= nil and config.description ~= ''

    self:SetParent(parent)
    self:ClearAllPoints()
    self:NCSetHeight(hasDescription and TITLE_HEIGHT + DESCRIPTION_HEIGHT or TITLE_HEIGHT)
    self.explicitHeight = true

    self._selected = config.selected == true
    self._hovered = false
    self._callback = config.callback

    self.title:SetText(titleText or '')
    self.description:SetText(config.description or '')
    self.description:SetShown(hasDescription)
    self.gui:SetTooltip(self, titleText, config.tooltip)

    local linked = config.linkTo
    self.guide:ClearAllPoints()
    if linked then
        self.guide:NCSetPoint('TOP', linked.dot, 'BOTTOM', 0, 0)
        self.guide:NCSetPoint('BOTTOM', self.dot, 'TOP', 0, 0)
    end
    self.guide:SetShown(linked ~= nil)

    self.button:EnableMouse(true)
    self.dot:SetEnabled(true)
    self:SetAlpha(1)
    self:UpdateColors()
    self:Show()

    if titleText then
    end
end

function RadioMixin:OnRelease()
    self._callback = nil
    self._selected = false
    self._hovered = false
    self.title:SetText('')
    self.description:SetText('')
    self.guide:Hide()
    self.guide:ClearAllPoints() -- Never left anchored to an option that is reused elsewhere
    Kaji.ClearTooltip(self)
end

Kaji:RegisterWidgetType(WIDGET_TYPE, function(gui)
    ---@type KajiGUIRadio
    local row = CreateFrame('Frame', nil, gui._poolHost)
    row.gui = gui

    local dot = gui:CreateTickBox(row, DOT_SIZE)
    dot:NCSetPoint('TOPLEFT', row, 'TOPLEFT', 0, -(TITLE_HEIGHT - DOT_SIZE) / 2)
    row.dot = dot

    local guide = row:CreateTexture(nil, 'BACKGROUND')
    guide:NCSetWidth(gui.theme.borderSize)
    guide:NCDisablePixelSnap()
    guide:Hide()
    row.guide = guide

    local title = row:CreateFontString(nil, 'OVERLAY')
    title:NCSetPoint('LEFT', dot, 'RIGHT', gui.theme.toggleLabelGap, 0)
    title:NCSetPoint('RIGHT', row, 'RIGHT', 0, 0)
    title:SetJustifyH('LEFT')
    title:SetWordWrap(false)
    gui:ApplyFont(title, 'medium')
    row.title = title

    local description = row:CreateFontString(nil, 'OVERLAY')
    description:NCSetPoint('TOPLEFT', row, 'TOPLEFT', DOT_SIZE + gui.theme.toggleLabelGap, -TITLE_HEIGHT - 1)
    description:NCSetPoint('RIGHT', row, 'RIGHT', 0, 0)
    description:SetJustifyH('LEFT')
    description:SetWordWrap(false)
    gui:ApplyFont(description, 'small')
    row.description = description

    local button = CreateFrame('Button', nil, row)
    button:SetAllPoints(row)
    button:RegisterForClicks('LeftButtonUp')
    row.button = button

    Mixin(row, RadioMixin)

    button:SetScript('OnClick', function()
        if row._selected then return end
        row._selected = true
        row:ApplyState()
        Core:SafeCall(row._callback)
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
---@param titleText? string
---@param config? KajiGUIRadioConfig
---@return KajiGUIRadio
function InstanceMixin:CreateRadio(parent, titleText, config)
    return self:BuildWidget(WIDGET_TYPE, parent, titleText, config)
end

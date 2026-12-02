---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin

--[[
# Separator

A thin rule, or with a label a heading inside a card with the rule running on from it. A centered
one is smaller with a rule each side, for rows ranking below the section's own header

## Example

card:Separator(L['Advanced'], {
    useLabel = true,
    centered = false,
    height = 6, -- A labelled one takes theme.rowHeightLabelSeparator
})
]]

local CreateFrame = CreateFrame
local Mixin = Mixin

local WIDGET_TYPE = 'Separator'
local LABEL_BOTTOM = 4
local RULE_GAP = 8 -- Between the label and its rule

---@class KajiGUISeparatorMixin
local SeparatorMixin = {}

-- State --

---@param enabled boolean
function SeparatorMixin:SetEnabled(enabled)
    self:SetAlpha(enabled and 1 or self.gui.theme.disabledAlpha)
end

function SeparatorMixin:UpdateColors()
    local theme = self.gui.theme
    local line = theme.widgetBorder
    self.texture:SetColorTexture(line[1], line[2], line[3], 1)
    self.rule:SetColorTexture(line[1], line[2], line[3], 1)
    self.ruleLeft:SetColorTexture(line[1], line[2], line[3], 1)
    self.label:SetTextColor(theme.accent[1], theme.accent[2], theme.accent[3], 1)
end

-- Pool --

---@param parent Frame
---@param labelText? string
---@param config KajiGUISeparatorConfig
function SeparatorMixin:OnAcquire(parent, labelText, config)
    local useLabel = config.useLabel or false
    -- A labelled one fills its taller row, so the label and the rule both sit inside it
    local height = config.height or (useLabel and self.gui.theme.rowHeightLabelSeparator or 6)

    self:SetParent(parent)
    self:ClearAllPoints()
    self:NCSetHeight(height)
    self:NCSetPoint('TOPLEFT', parent, 'TOPLEFT', 0, 0)
    self:NCSetPoint('TOPRIGHT', parent, 'TOPRIGHT', 0, 0)

    self._useLabel = useLabel
    local centered = useLabel and config.centered == true
    local label = self.label
    label:ClearAllPoints()
    if centered then
        self.gui:ApplyFont(label, 'small')
        label:NCSetPoint('CENTER', self, 'CENTER', 0, 0)
    else
        self.gui:ApplyFont(label, 'medium')
        label:NCSetPoint('BOTTOMLEFT', self, 'BOTTOMLEFT', 0, LABEL_BOTTOM)
    end
    label:SetText(useLabel and (labelText or '') or '')
    label:SetShown(useLabel)
    self.rule:SetShown(useLabel)
    self.ruleLeft:SetShown(centered)
    self.texture:SetShown(not useLabel)

    self:SetAlpha(1)
    self:UpdateColors()
    self:Show()
end

function SeparatorMixin:OnRelease()
    self.label:SetText('')
    self._useLabel = false
end

Kaji:RegisterWidgetType(WIDGET_TYPE, function(gui)
    ---@type KajiGUISeparator
    local separator = CreateFrame('Frame', nil, gui._poolHost, 'BackdropTemplate')
    separator.gui = gui

    local texture = separator:CreateTexture(nil, 'ARTWORK')
    texture:NCSetHeight(gui.theme.borderSize)
    texture:SetColorTexture(1, 1, 1, 1)
    texture:NCDisablePixelSnap()
    texture:NCSetPoint('LEFT', separator, 'LEFT', 0, 0)
    texture:NCSetPoint('RIGHT', separator, 'RIGHT', 0, 0)
    separator.texture = texture

    -- Always created as a recycled separator may later be the labelled variant
    local label = separator:CreateFontString(nil, 'OVERLAY')
    label:NCSetPoint('BOTTOMLEFT', separator, 'BOTTOMLEFT', 0, LABEL_BOTTOM)
    gui:ApplyFont(label, 'medium')
    label:Hide()
    separator.label = label

    -- Centered on the label, so the heading reads as one line
    local rule = separator:CreateTexture(nil, 'ARTWORK')
    rule:NCSetHeight(gui.theme.borderSize)
    rule:NCSetPoint('LEFT', label, 'RIGHT', RULE_GAP, 0)
    rule:NCSetPoint('RIGHT', separator, 'RIGHT', 0, 0)
    rule:NCDisablePixelSnap()
    rule:Hide()
    separator.rule = rule

    local ruleLeft = separator:CreateTexture(nil, 'ARTWORK')
    ruleLeft:NCSetHeight(gui.theme.borderSize)
    ruleLeft:NCSetPoint('LEFT', separator, 'LEFT', 0, 0)
    ruleLeft:NCSetPoint('RIGHT', label, 'LEFT', -RULE_GAP, 0)
    ruleLeft:NCDisablePixelSnap()
    ruleLeft:Hide()
    separator.ruleLeft = ruleLeft

    return Mixin(separator, SeparatorMixin)
end)

-- Create --

---@param parent Frame
---@param labelText? string
---@param config? KajiGUISeparatorConfig
---@return KajiGUISeparator
function InstanceMixin:CreateSeparator(parent, labelText, config)
    return self:BuildWidget(WIDGET_TYPE, parent, labelText, config)
end

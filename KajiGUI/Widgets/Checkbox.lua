---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local Animations = Core.Animations
local L = Core.L

--[[
# Checkbox

A toggle with a sliding knob and a label, with a tooltip and a flash message on change if asked for

## Example

row:Checkbox(L['Enable'], {
    value = db.Enabled,
    callback = function(checked, revert)
        db.Enabled = checked
    end,
    msgPopup = false, -- Flash a message on change
    msgText = L['Module'], -- Its prefix
    tooltip = L['Turns the module on'], -- Or { text = ..., default = ... } with cvartooltip
    cvartooltip = false, -- Show the default value line
    notice = { level = 'warning', title = L['Note'], text = L['Needs a reload'] },
    link = { onClick = OpenFonts, tooltip = L['Open Fonts'] },
    mixed = { { name = 'Display 1', value = true }, { name = 'Display 2', value = false } },
})
]]

local CreateFrame = CreateFrame
local UIParent = UIParent
local select = select
local abs = math.abs
local Mixin = Mixin
local type = type

local After = C_Timer.After

local UITextureSliceMode = Enum.UITextureSliceMode

local WIDGET_TYPE = 'Checkbox'
local TOGGLE_WIDTH = 48
local TOGGLE_HEIGHT = 24
local TOGGLE_OFFSET = -14 -- Under the label
local KNOB_SIZE = 22
local KNOB_CROSS = 22
local KNOB_PADDING = 1
local ANIMATION_DURATION = 0.18
local TOGGLE_GLOW = 10 -- Past the track
local OFF_POSITION = KNOB_PADDING
local ON_POSITION = TOGGLE_WIDTH - KNOB_SIZE - KNOB_PADDING
-- Neither on nor off, as the things it edits disagree
local MIXED_POSITION = (OFF_POSITION + ON_POSITION) / 2

---@param value boolean
---@return string
local function DescribeValue(value)
    return value and L['On'] or L['Off']
end

---@class KajiGUICheckboxMixin
local CheckboxMixin = {}

-- State --

function CheckboxMixin:UpdateIcons()
    self.dash:SetShown(self._mixed ~= nil)
    if self._mixed then
        self.checkmark:Hide()
        self.crossmark:Hide()
    elseif self._state then
        self.checkmark:Show()
        self.crossmark:Hide()
        self.checkmark:SetVertexColor(1, 1, 1, 1)
    else
        self.checkmark:Hide()
        self.crossmark:Show()
        self.crossmark:SetVertexColor(1, 1, 1, 0.8)
    end
end

---Paints the track and knob for a state, tweening unless instant
---@param toState boolean
---@param instant boolean
function CheckboxMixin:ApplyStateColors(toState, instant)
    local theme = self.gui.theme
    self:UpdateIcons()

    local bgR, bgG, bgB, knobA
    if toState then
        bgR, bgG, bgB, knobA = theme.accent[1] * 0.5, theme.accent[2] * 0.5, theme.accent[3] * 0.5, 1
    else
        bgR, bgG, bgB, knobA = theme.bgDark[1], theme.bgDark[2], theme.bgDark[3], 0.4
    end
    local kr, kg, kb = theme.accent[1], theme.accent[2], theme.accent[3]
    -- The usual indeterminate look, a knob in the middle in the mixed color carrying a dash
    if self._mixed then
        kr, kg, kb, knobA = theme.mixed[1], theme.mixed[2], theme.mixed[3], 1
    end

    if instant then
        self.toggle:SetBackdropColor(bgR, bgG, bgB, 1)
        self._syncBg(bgR, bgG, bgB)
        self.knobTexture:SetColorTexture(kr, kg, kb, knobA)
        self._syncKnob(kr, kg, kb, knobA)
    else
        self._animateBg(bgR, bgG, bgB)
        self._animateKnob(kr, kg, kb, knobA)
    end

    self.glow:SetVertexColor(kr, kg, kb, theme.glowControlAlpha)
    self.glow:SetShown(toState and self._enabled)
end

---@param toState boolean
---@param instant? boolean
function CheckboxMixin:AnimateToState(toState, instant)
    if self._animating and not instant then return end

    self._animating = true
    self._state = toState

    local targetX = toState and ON_POSITION or OFF_POSITION
    local currentX = select(4, self.knob:GetPoint())
    local deltaX = targetX - currentX
    self._targetX = targetX

    if instant or abs(deltaX) < 1 then
        self.knob:ClearAllPoints()
        self.knob:NCSetPoint('LEFT', self.toggle, 'LEFT', targetX, 0)
        self:ApplyStateColors(toState, true)
        self._animating = false
    else
        self:ApplyStateColors(toState, false)

        self.animGroup:Stop()
        self.knob:ClearAllPoints()
        self.knob:NCSetPoint('LEFT', self.toggle, 'LEFT', currentX, 0)
        self.slideAnim:SetOffset(deltaX, 0)
        self.animGroup:Play()
    end
end

---@param enabled boolean
function CheckboxMixin:SetEnabled(enabled)
    self._enabled = enabled
    self.glow:SetShown(enabled and self._state)
    self.toggle:SetAlpha(enabled and 1 or self.gui.theme.disabledAlpha)
    self.label:SetAlpha(enabled and 1 or self.gui.theme.disabledAlpha)
    self.button:EnableMouse(enabled and not self._bare)
end

---@return boolean
function CheckboxMixin:GetValue()
    return self._state
end

---A value set from code snaps, only a click slides the knob
---@param value boolean
function CheckboxMixin:SetValue(value)
    if value == self._state then return end
    self:AnimateToState(value, true)
end

---What a click does, a row holding a bare one calls it from its own
function CheckboxMixin:Toggle()
    if self.animGroup:IsPlaying() then return end

    Kaji.ClearMixed(self)
    local newState = not self._state
    self:AnimateToState(newState, false)

    if self._callback then
        -- The callback lands after the slide finishes, by which time a page change
        -- could have recycled this widget, the guard keeps it off the new owner
        local alive = Kaji.Generation(self)
        After(ANIMATION_DURATION, function()
            if not alive() then return end
            Core:SafeCall(self._callback, newState, function(revert)
                if revert then
                    self:AnimateToState(not newState, false)
                end
            end)
        end)
    end

    if self._msgPopup then
        -- At the top of the window holding the checkbox, mid screen outside one
        local theme = self.gui.theme
        local window = Kaji.WindowOf(self)
        local suffix = newState and Core:ColorText(L['Enabled'], theme.success) or Core:ColorText(L['Disabled'], theme.error)
        self.gui:FlashMessage((self._msgText or '') .. ': ' .. suffix, {
            parent = window and window.frame or UIParent,
            duration = 2,
            size = 14,
            y = window and -12 or 400,
            anchorFrom = window and 'TOP' or 'CENTER',
            anchorTo = window and 'TOP' or 'CENTER',
        })
    end
end

-- Colors --

---@param hovered boolean
function CheckboxMixin:SetHovered(hovered)
    local theme = self.gui.theme
    -- A mixed knob keeps its color, lightened
    local accent = self._mixed and theme.mixed or theme.accent
    local lit = self._state or self._mixed
    local r, g, b, a = accent[1], accent[2], accent[3], lit and 1 or 0.4
    if hovered then
        r, g, b = self.gui:HoverColor(accent, Kaji.ACCENT_HOVER)
        a = lit and 1 or 0.6
    end
    self.knobTexture:SetColorTexture(r, g, b, a)
    self._syncKnob(r, g, b, a)
    self._animateEdge(hovered)
end

function CheckboxMixin:UpdateColors()
    local theme = self.gui.theme
    Kaji.RefreshBackdrop(self.toggle)
    self._syncEdge(theme.widgetBorder[1], theme.widgetBorder[2], theme.widgetBorder[3], 1)
    Kaji.RefreshBackdrop(self.knob)
    self.label:SetTextColor(theme.textSecondary[1], theme.textSecondary[2], theme.textSecondary[3], 1)
    self.checkmark:SetTexture(theme.checkTexture)
    self.crossmark:SetTexture(theme.crossTexture)
    -- Repaint from the current state so the track and knob land on the new palette
    self:ApplyStateColors(self._state, true)
    Kaji.PaintMixed(self, self.label)
end

-- Pool --

---@param parent Frame
---@param labelText? string
---@param config table
function CheckboxMixin:OnAcquire(parent, labelText, config)
    self:SetParent(parent)
    self:ClearAllPoints()
    self._bare = config.bare or false
    self:NCSetHeight(config.bare and TOGGLE_HEIGHT or 36)
    self.toggle:ClearAllPoints()
    self.toggle:NCSetPoint('TOPLEFT', self, 'TOPLEFT', 0, config.bare and 0 or TOGGLE_OFFSET)

    self.label:SetText(labelText or '')
    self._callback = config.callback
    self._msgPopup = config.msgPopup
    self._msgText = config.msgText

    -- Only a cvar-backed checkbox shows the default value line
    local spec = config.tooltip
    if type(spec) == 'table' and not config.cvartooltip then
        spec = { text = spec.text }
    end
    self.gui:SetTooltip(self, labelText, spec)
    self.gui:SetNotice(self, self.label, config.notice)
    self.gui:SetLink(self, self.label, config.link)
    Kaji.SetMixed(self, config.mixed, DescribeValue)

    self._animating = false
    self._enabled = true
    -- Mixed reads as off underneath, so a click turns them all on as in WA
    local value = not config.mixed and config.value or false
    -- The opposite state makes AnimateToState settle the visuals
    self._state = not value
    self:AnimateToState(value, true)
    if config.mixed then
        self.knob:ClearAllPoints()
        self.knob:NCSetPoint('LEFT', self.toggle, 'LEFT', MIXED_POSITION, 0)
    end

    self.button:EnableMouse(not self._bare)
    self.toggle:SetAlpha(1)
    self.label:SetAlpha(1)
    self:SetAlpha(1)
    self:UpdateColors()
    self:Show()
end

function CheckboxMixin:OnRelease()
    -- A running slide would finish on top of whatever configures this widget next
    self.animGroup:Stop()
    self._animating = false
    self._callback = nil
    self._msgPopup = nil
    self._msgText = nil
    self.label:SetText('')
    Kaji.ClearTooltip(self)
end

Kaji:RegisterWidgetType(WIDGET_TYPE, function(gui)
    local theme = gui.theme

    ---@type KajiGUICheckbox
    local row = CreateFrame('Frame', nil, gui._poolHost)
    row.gui = gui

    local label = row:CreateFontString(nil, 'OVERLAY')
    label:NCSetPoint('TOPLEFT', row, 'TOPLEFT', 0, 1)
    label:SetJustifyH('LEFT')
    gui:ApplyFont(label, 'small')
    label:SetShadowColor(0, 0, 0, 0)
    row.label = label

    local toggle = CreateFrame('Frame', nil, row, 'BackdropTemplate')
    toggle:NCSetSize(TOGGLE_WIDTH, TOGGLE_HEIGHT)
    gui:SetBackdrop(toggle, { bg = 'bgMedium', bgAlpha = 0.9, border = 'widgetBorder', borderAlpha = 1 })
    row.toggle = toggle

    -- Under the track, so only the part spilling past its edge shows
    local glow = row:CreateTexture(nil, 'BACKGROUND')
    glow:SetTexture(theme.glowTexture)
    glow:SetTextureSliceMargins(16, 16, 16, 16)
    glow:SetTextureSliceMode(UITextureSliceMode.Stretched)
    glow:SetPoint('TOPLEFT', toggle, 'TOPLEFT', -TOGGLE_GLOW, TOGGLE_GLOW)
    glow:SetPoint('BOTTOMRIGHT', toggle, 'BOTTOMRIGHT', TOGGLE_GLOW, -TOGGLE_GLOW)
    glow:Hide()
    row.glow = glow

    local knob = CreateFrame('Frame', nil, toggle, 'BackdropTemplate')
    knob:NCSetSize(KNOB_SIZE, KNOB_SIZE)
    knob:NCSetPoint('LEFT', toggle, 'LEFT', OFF_POSITION, 0)
    gui:SetBackdrop(knob, {
        bg = { 0, 0, 0 },
        bgAlpha = 0.9,
        -- The knob's own edge inside the track, not the widget outline
        border = 'border',
        borderAlpha = 1,
    })
    row.knob = knob

    local knobTexture = knob:CreateTexture(nil, 'ARTWORK')
    knobTexture:SetAllPoints()
    knobTexture:NCDisablePixelSnap()
    row.knobTexture = knobTexture

    local checkmark = knob:CreateTexture(nil, 'OVERLAY')
    checkmark:NCSetSize(KNOB_SIZE, KNOB_SIZE)
    checkmark:NCSetPoint('CENTER', knob, 'CENTER', 0, 0)
    checkmark:SetTexture(theme.checkTexture)
    checkmark:NCDisablePixelSnap()
    checkmark:Hide()
    row.checkmark = checkmark

    local crossmark = knob:CreateTexture(nil, 'OVERLAY')
    crossmark:NCSetSize(KNOB_CROSS, KNOB_CROSS)
    crossmark:NCSetPoint('CENTER', knob, 'CENTER', 0, 0)
    crossmark:SetTexture(theme.crossTexture)
    crossmark:NCDisablePixelSnap()
    crossmark:Hide()
    row.crossmark = crossmark

    local dash = knob:CreateTexture(nil, 'OVERLAY')
    dash:NCSetSize(KNOB_SIZE / 2, 2)
    dash:NCSetPoint('CENTER', knob, 'CENTER', 0, 0)
    dash:SetColorTexture(0, 0, 0, 1)
    dash:NCDisablePixelSnap()
    dash:Hide()
    row.dash = dash

    local animGroup = knob:CreateAnimationGroup()
    -- CreateAnimation is typed as the base Animation whatever the kind
    local slideAnim = animGroup:CreateAnimation('Translation') --[[@as Translation]]
    slideAnim:SetDuration(ANIMATION_DURATION)
    slideAnim:SetSmoothing('OUT')
    row.animGroup = animGroup
    row.slideAnim = slideAnim

    -- Track and knob tween separately so each can animate on its own
    row._animateBg, row._syncBg = Animations:CreateColorAnimator(toggle,
        function(r, g, b) toggle:SetBackdropColor(r, g, b, 1) end,
        { theme.bgDark[1], theme.bgDark[2], theme.bgDark[3] }, ANIMATION_DURATION)
    row._animateKnob, row._syncKnob = Animations:CreateColorAnimator(knob,
        function(r, g, b, a) knobTexture:SetColorTexture(r, g, b, a) end,
        { theme.accent[1], theme.accent[2], theme.accent[3], 0.6 }, ANIMATION_DURATION)
    row._animateEdge, row._syncEdge = Animations:CreateHoverColorAnimator(toggle,
        function(r, g, b) toggle:SetBackdropBorderColor(r, g, b, 1) end,
        theme.widgetBorder, theme.accent, theme.animDuration)

    local button = CreateFrame('Button', nil, toggle)
    button:SetAllPoints(toggle)
    button:RegisterForClicks('LeftButtonUp')
    row.button = button

    Mixin(row, CheckboxMixin)

    animGroup:SetScript('OnFinished', function()
        knob:ClearAllPoints()
        knob:NCSetPoint('LEFT', toggle, 'LEFT', row._targetX, 0)
        row._animating = false
        row:UpdateIcons()
    end)

    button:SetScript('OnClick', function() row:Toggle() end)
    -- One handler per event for the knob highlight and the tooltip both, rather than
    -- gui:SetTooltip wrapping these scripts
    button:SetScript('OnEnter', function()
        row:SetHovered(true)
        Kaji.ShowTooltip(row)
    end)
    button:SetScript('OnLeave', function()
        row:SetHovered(false)
        Kaji.HideTooltip()
    end)

    return row
end)

-- Create --

---@param parent Frame
---@param labelText? string
---@param config? KajiGUICheckboxConfig
---@return KajiGUICheckbox
function InstanceMixin:CreateCheckbox(parent, labelText, config)
    return self:BuildWidget(WIDGET_TYPE, parent, labelText, config)
end

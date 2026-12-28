---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local Animations = Core.Animations

--[[
# MultiLineEditBox

A scrolling multi-line text input with a label above it, one hit area for hover and focus

## Example

row:MultiLineEditBox(L['Script'], {
    height = 80,
    value = db.Script,
    callback = Save, -- Once focus leaves
    onTextChanged = Preview, -- Every keystroke and paste
    tooltip = L['Runs on every update'],
    notice = { level = 'error', text = L['Script errors are printed to chat'] },
    mixed = { { name = 'Display 1', value = 'return true' }, { name = 'Display 2', value = '' } },
})
]]

local CreateFrame = CreateFrame
local tostring = tostring
local ipairs = ipairs
local Mixin = Mixin

local After = C_Timer.After

local WIDGET_TYPE = 'MultiLineEditBox'
local LABEL_HEIGHT = 14

-- An unset value lists as blank, not as nil
---@param value any
---@return string
local function DescribeValue(value)
    return (value == nil or value == false) and '' or tostring(value)
end

---@class KajiGUIMultiLineEditBoxMixin
local MultiLineEditBoxMixin = {}

-- State --

---@param val string
function MultiLineEditBoxMixin:SetValue(val)
    self.editBox:SetText(val or '')
    self.editBox:SetCursorPosition(0)
end

---@return string
function MultiLineEditBoxMixin:GetValue()
    return self.editBox:GetText()
end

---@param enabled boolean
function MultiLineEditBoxMixin:SetEnabled(enabled)
    self:SetAlpha(enabled and 1 or self.gui.theme.disabledAlpha)
    self.editBox:EnableMouse(enabled)
    self.editBox:EnableKeyboard(enabled)
    self.container:EnableMouse(enabled)
    if not enabled then
        self.editBox:ClearFocus()
        self._hovered = false
        self._paintGlow()
    end
end

function MultiLineEditBoxMixin:UpdateScrollbar()
    self.scrollbar:UpdateVisibility(self.editBox:GetHeight() or 0, self.scrollFrame:GetHeight() or 0)
end

function MultiLineEditBoxMixin:UpdateColors()
    local theme = self.gui.theme
    Kaji.RefreshBackdrop(self.container)
    self.label:SetTextColor(theme.textSecondary[1], theme.textSecondary[2], theme.textSecondary[3], 1)
    self.editBox:SetTextColor(theme.textPrimary[1], theme.textPrimary[2], theme.textPrimary[3], 1)
    self._syncBorder(theme.widgetBorder[1], theme.widgetBorder[2], theme.widgetBorder[3], theme.widgetBorder[4] or 1)
    Kaji.PaintMixed(self, self.label)
end

-- Pool --

---@param parent Frame
---@param labelText? string
---@param config table
function MultiLineEditBoxMixin:OnAcquire(parent, labelText, config)
    local containerHeight = config.height or 80
    self.rowHeight = LABEL_HEIGHT + containerHeight + 4

    self:SetParent(parent)
    self:ClearAllPoints()
    self:NCSetHeight(self.rowHeight)
    self.container:NCSetHeight(containerHeight)

    self.label:SetText(labelText or '')
    self._callback = config.callback
    self._onTextChanged = config.onTextChanged

    self.editBox:EnableMouse(true)
    self.editBox:EnableKeyboard(true)
    Kaji.SetMixed(self, config.mixed, DescribeValue)
    self.editBox:SetText(not config.mixed and tostring(config.value or '') or '') -- Mixed is blank, as WA's
    self.editBox:SetCursorPosition(0)
    self.container:EnableMouse(true)

    self.gui:SetTooltip(self, config.tooltip, nil, self.container)
    self.gui:SetNotice(self, self.label, config.notice)

    self:SetAlpha(1)
    self:UpdateColors()
    self:Show()
    self:UpdateScrollbar()
end

function MultiLineEditBoxMixin:OnRelease()
    self._hovered = false
    self._paintGlow()
    self._callback = nil
    self._onTextChanged = nil
    self.editBox:ClearFocus()
    self.editBox:SetText('')
    self.label:SetText('')
    Kaji.ClearTooltip(self)
end

Kaji:RegisterWidgetType(WIDGET_TYPE, function(gui)
    local theme = gui.theme

    ---@type KajiGUIMultiLineEditBox
    local row = CreateFrame('Frame', nil, gui._poolHost)
    row._tooltipAnchor = 'beside'
    row.gui = gui

    local label = row:CreateFontString(nil, 'OVERLAY')
    label:NCSetPoint('TOPLEFT', row, 'TOPLEFT', 0, 1)
    label:SetJustifyH('LEFT')
    gui:ApplyFont(label, 'small')
    row.label = label

    local container = CreateFrame('Frame', nil, row, 'BackdropTemplate')
    container:NCSetPoint('TOPLEFT', row, 'TOPLEFT', 0, -LABEL_HEIGHT)
    container:NCSetPoint('TOPRIGHT', row, 'TOPRIGHT', 0, -LABEL_HEIGHT)
    gui:SetBackdrop(container, { bg = 'bgDark', bgAlpha = 0.9, border = 'widgetBorder', borderAlpha = 1 })
    row.container = container

    local scrollFrame = CreateFrame('ScrollFrame', nil, container)
    scrollFrame:NCSetPoint('TOPLEFT', container, 'TOPLEFT', 6, -6)
    scrollFrame:NCSetPoint('BOTTOMRIGHT', container, 'BOTTOMRIGHT', -18, 6)
    row.scrollFrame = scrollFrame

    local scrollbar = gui:CreateScrollbar(scrollFrame, {
        thumbHeight = 24,
        padding = { top = 3, bottom = 3, right = 3 },
        scrollStep = 20,
    })
    row.scrollbar = scrollbar

    local editBox = CreateFrame('EditBox', nil, scrollFrame)
    editBox:SetMultiLine(true)
    editBox:SetAutoFocus(false)
    gui:ApplyFont(editBox, 'normal')
    editBox:SetCountInvisibleLetters(false)
    editBox:EnableMouse(true)
    scrollFrame:SetScrollChild(editBox)
    row.editBox = editBox

    Mixin(row, MultiLineEditBoxMixin)

    row._animateBorder, row._syncBorder = Animations:CreateHoverColorAnimator(container,
        function(r, g, b, a) container:SetBackdropBorderColor(r, g, b, a) end,
        theme.widgetBorder, theme.accent, theme.animDuration)

    -- The field glows faintly while hovered and fully while focused
    local fieldGlow = gui:CreateFrameGlow(container, gui.theme.glowReach, row)
    row._paintGlow = function()
        gui:SetFrameGlow(fieldGlow, editBox:HasFocus() and Kaji.GLOW_ACTIVE or (row._hovered and Kaji.GLOW_HOVER or 0))
    end

    local scrollWidth = scrollFrame:GetWidth()
    editBox:NCSetWidth(scrollWidth > 0 and scrollWidth - 14 or 186)

    editBox:SetScript('OnCursorChanged', function(_, _, y, _, cursorHeight)
        local _, maxVal = scrollbar:GetMinMaxValues()
        if maxVal <= 0 then return end
        local offset = scrollbar:GetValue()
        if -y < offset then
            scrollbar:SetValue(-y)
        else
            local bottom = -y + cursorHeight - scrollFrame:GetHeight()
            if bottom > offset then
                scrollbar:SetValue(bottom)
            end
        end
    end)

    editBox:SetScript('OnTextChanged', function(eb, userInput)
        if userInput then
            Kaji.ClearMixed(row) -- Typed text is the one value they all get
            Core:SafeCall(row._onTextChanged, eb:GetText())
        end
        -- A frame later so the edit box has resized, guarded as the widget may be re-pooled by then
        local alive = Kaji.Generation(row)
        After(0, function()
            if alive() then
                row:UpdateScrollbar()
            end
        end)
    end)

    scrollFrame:SetScript('OnSizeChanged', function(_, width)
        editBox:NCSetWidth(width - 14)
        row:UpdateScrollbar()
    end)

    editBox:SetScript('OnEscapePressed', function(eb) eb:ClearFocus() end)
    editBox:SetScript('OnEditFocusLost', function(eb)
        eb:HighlightText(0, 0)
        local border = row.gui.theme.widgetBorder
        container:SetBackdropBorderColor(border[1], border[2], border[3], 1)
        row._paintGlow()
        -- A mixed box nobody typed in stays as it was, rather than giving them all an empty value
        if row._mixed then return end
        Core:SafeCall(row._callback, eb:GetText())
    end)
    editBox:SetScript('OnEditFocusGained', function()
        local accent = row.gui.theme.accent
        container:SetBackdropBorderColor(accent[1], accent[2], accent[3], 1)
        row._paintGlow()
    end)

    -- One hover pair shared by every hit area in the widget
    local function OnEnter()
        row._hovered = true
        row._paintGlow()
        if not editBox:HasFocus() then
            row._animateBorder(true)
        end
        Kaji.ShowTooltip(row)
    end
    local function OnLeave()
        row._hovered = container:IsMouseOver()
        row._paintGlow()
        if not editBox:HasFocus() and not row._hovered then
            row._animateBorder(false)
        end
        Kaji.HideTooltip()
    end
    local function FocusEditBox() editBox:SetFocus() end

    editBox:SetScript('OnEnter', OnEnter)
    editBox:SetScript('OnLeave', OnLeave)

    container:EnableMouse(true)
    container:SetScript('OnMouseDown', FocusEditBox)
    container:SetScript('OnEnter', OnEnter)
    container:SetScript('OnLeave', OnLeave)

    scrollFrame:EnableMouse(true)
    scrollFrame:SetScript('OnMouseDown', FocusEditBox)
    scrollFrame:SetScript('OnEnter', OnEnter)
    scrollFrame:SetScript('OnLeave', OnLeave)

    -- HookScript accumulates, so this stays in the constructor as hooking it per acquire
    -- would add a layer on every reuse
    for _, part in ipairs({ scrollbar, scrollbar.up, scrollbar.down }) do
        part:HookScript('OnEnter', OnEnter)
        part:HookScript('OnLeave', OnLeave)
    end

    return row
end)

-- Create --

---@param parent Frame
---@param labelText? string
---@param config? KajiGUIMultiLineEditBoxConfig
---@return KajiGUIMultiLineEditBox
function InstanceMixin:CreateMultiLineEditBox(parent, labelText, config)
    return self:BuildWidget(WIDGET_TYPE, parent, labelText, config)
end

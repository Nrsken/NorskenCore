---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local L = Core.L

--[[
# SectionHeader

A clickable bar that opens and closes a run of rows inside one card, with optional icon actions.
It owns no rows, the caller leaves the body out of the next build to collapse it

## Example

card:Section(L['Big Defensives'], {
    collapsed = false,
    onToggle = function() end,
    summary = L['3 spells'], -- After the title
    summaryColor = theme.textSecondary,
    notice = { level = 'warning', text = L['Nothing loads'] },
    info = L['A Custom rule ignores this trigger'], -- A hint icon with this tooltip
    onMoveUp = function() end, -- Each on* adds its icon action
    onMoveDown = function() end,
    onDuplicate = function() end,
    onDelete = function() end,
})
]]

local CreateFrame = CreateFrame
local format = string.format
local ipairs = ipairs
local min = math.min
local Mixin = Mixin
local PI = math.pi

local GetAtlasInfo = C_Texture.GetAtlasInfo
local After = C_Timer.After

local WIDGET_TYPE = 'SectionHeader'
local HEIGHT = 26
local ARROW_SIZE = 10
local ACTION_SIZE = 18
local ACTION_SPACING = 2
local SUMMARY_GAP = 4
local SUMMARY_MIN = 24 -- Narrower than this the summary would only be an ellipsis
-- How long a rebuilt row waits for OnEnter before it stops assuming the pointer
local HOVER_CLAIM_WINDOW = 0.05

-- Right to left so Delete stays rightmost, a hint takes tooltip text in place of a callback
local ACTIONS = {
    { key = 'onDelete', texture = 'crossCustomTexture', color = 'error', size = 14, rotation = 0, title = 'Delete', tooltipKey = 'deleteTooltip' },
    { key = 'onDuplicate', texture = 'duplicateTexture', size = 16, rotation = 0, title = 'Duplicate', tooltipKey = 'duplicateTooltip' },
    { key = 'onMoveDown', atlas = 'channels-icon-arrowdown', rotation = 0, title = 'Move Down', tooltipKey = 'moveDownTooltip' },
    { key = 'onMoveUp', atlas = 'channels-icon-arrowup', rotation = PI, title = 'Move Up', tooltipKey = 'moveUpTooltip' },
    { key = 'info', texture = 'infoTexture', size = 14, rotation = 0, title = 'Info', hint = true },
}

-- The atlas while the client still has it, else theme media so a button is never invisible
---@param texture Texture
---@param action table
---@param theme table
local function SetIcon(texture, action, theme)
    if action.texture then
        texture:SetTexture(theme[action.texture])
        texture:SetRotation(action.rotation)
        return
    end
    if GetAtlasInfo and GetAtlasInfo(action.atlas) then
        texture:SetAtlas(action.atlas)
        texture:SetRotation(0)
        return
    end

    texture:SetTexture(action.key == 'onDelete' and theme.crossTexture or theme.stepperTexture)
    texture:SetRotation(action.rotation or 0)
end

---@class KajiGUISectionHeaderMixin
local SectionHeaderMixin = {}

-- Look --

---@param enabled boolean
function SectionHeaderMixin:SetEnabled(enabled)
    self:SetAlpha(enabled and 1 or self.gui.theme.disabledAlpha)
    self:EnableMouse(enabled)
end

function SectionHeaderMixin:UpdateColors()
    local theme = self.gui.theme
    Kaji.RefreshBackdrop(self)
    self.label:SetTextColor(theme.textPrimary[1], theme.textPrimary[2], theme.textPrimary[3], 1)
    self.arrow:SetVertexColor(theme.accent[1], theme.accent[2], theme.accent[3], 1)
    Kaji.PaintNotice(self)
    for _, action in ipairs(ACTIONS) do
        if action.texture then
            SetIcon(self.actions[action.key].icon, action, theme)
        end
    end
    self:SetSummary(self._summary, self._summaryColor)
end

-- Text --

---@param title string
function SectionHeaderMixin:SetTitle(title)
    self._title = title or ''
    self:SetSummary(self._summary, self._summaryColor)
end

---The text after the title, secondary colored unless given one, nil shows the title alone
---@param summary string?
---@param color? number[]
function SectionHeaderMixin:SetSummary(summary, color)
    self._summary, self._summaryColor = summary, color
    self.summary:SetText(summary or '')
    local text = color or self.gui.theme.textSecondary
    self.summary:SetTextColor(text[1], text[2], text[3], 1)
    self.gui:SetTooltip(self, self._title, summary)
    self:LayoutText()
end

---The title takes the width it needs and the summary what's left, so that truncates first
function SectionHeaderMixin:LayoutText()
    local room = self:GetWidth() - self._textLeft + self._textRight - Kaji.NoticeWidth(self)
    local fits = false
    self.label:SetText(self._title)
    if room > 0 then
        local titleWidth = self.label:GetUnboundedStringWidth()
        fits = self._summary ~= nil and room - titleWidth - SUMMARY_GAP >= SUMMARY_MIN
        if fits then
            self.label:SetText(format('%s:', self._title))
            titleWidth = self.label:GetUnboundedStringWidth()
        end
        -- One pixel over the measured width since snapping it down truncates a title that fits
        self.label:NCSetWidth(min(titleWidth + 1, room))
    else
        -- Not laid out yet, so the title sizes itself until OnSizeChanged brings the real width
        self.label:SetWidth(0)
    end
    self.summary:SetShown(fits)
end

-- Pool --

---@param parent Frame
---@param labelText? string
---@param config table
function SectionHeaderMixin:OnAcquire(parent, labelText, config)
    local theme = self.gui.theme

    self:SetParent(parent)
    self:ClearAllPoints()
    self:NCSetHeight(HEIGHT)
    -- Read by FluentCard:Section, so the card lays the row out to a known height rather than
    -- whatever GetHeight happens to report before the frame has been drawn
    self.layoutHeight = HEIGHT
    self:NCSetPoint('TOPLEFT', parent, 'TOPLEFT', 0, 0)
    self:NCSetPoint('TOPRIGHT', parent, 'TOPRIGHT', 0, 0)

    self._onToggle = config.onToggle
    -- Collapsed points right and expanded points down, as the main sidebar's headers do
    self.arrow:SetRotation(config.collapsed and PI / 2 or 0)

    self.gui:ApplyFont(self.label, 'normal')
    self.gui:ApplyFont(self.summary, 'normal')
    self._title, self._summary, self._summaryColor = labelText or '', config.summary, config.summaryColor

    -- Right to left so an omitted action leaves no gap, but in a list both moves keep a slot
    local inList = config.onMoveUp ~= nil or config.onMoveDown ~= nil
    local x = -theme.paddingSmall
    for _, action in ipairs(ACTIONS) do
        local button = self.actions[action.key]
        local value = config[action.key]
        local callback = not action.hint and value or nil
        local shown = value ~= nil or inList and (action.key == 'onMoveUp' or action.key == 'onMoveDown')

        button:SetShown(shown)
        button._callback = callback
        button:SetEnabled(value ~= nil)
        -- An inert slot lets clicks and hover through to the row
        button:EnableMouse(value ~= nil)
        if action.hint and value then
            self.gui:SetTooltip(button, L[action.title], value)
        elseif callback then
            self.gui:SetTooltip(button, L[action.title], config[action.tooltipKey])
        else
            Kaji.ClearTooltip(button)
        end

        if shown then
            button:ClearAllPoints()
            button:NCSetPoint('RIGHT', self, 'RIGHT', x, 0)
            x = x - ACTION_SIZE - ACTION_SPACING
        end
    end

    -- The text stops where the action cluster starts, so it truncates instead of running under
    self._textLeft, self._textRight = theme.paddingSmall + ARROW_SIZE + 6, x - theme.paddingSmall
    self.label:ClearAllPoints()
    self.label:NCSetPoint('LEFT', self, 'LEFT', self._textLeft, 0)
    -- Right after the title, which LayoutText sizes to its text
    self.gui:SetNotice(self, self.label, config.notice)
    self.summary:ClearAllPoints()
    self.summary:NCSetPoint('LEFT', self.label, 'RIGHT', SUMMARY_GAP + Kaji.NoticeWidth(self), 0)
    self.summary:NCSetPoint('RIGHT', self, 'RIGHT', self._textRight, 0)

    self:SetAlpha(1)
    self:EnableMouse(true)
    self:UpdateColors()
    self:Show()
end

---Ties the row to its section and starts it lit when it replaces a hovered row
---@param card table
---@param key any
function SectionHeaderMixin:ClaimHover(card, key)
    local gui = self.gui
    self._hoverCard, self._hoverKey = card, key
    if gui._releasedHoverCard ~= card or gui._releasedHoverKey ~= key then return end

    gui._releasedHoverCard, gui._releasedHoverKey = nil, nil
    self._syncHover(0, 0, 0, 1)
    self.hoverBg:SetAlpha(1)

    -- The new row hears OnEnter a frame later or never if the pointer left during a collapse
    local alive = Kaji.Generation(self)
    After(HOVER_CLAIM_WINDOW, function()
        if alive() and not self._hovered then
            self._setHovered(false)
        end
    end)
end

function SectionHeaderMixin:OnRelease()
    self._onToggle, self._summary = nil, nil
    self.gui:SetNotice(self, nil, nil)
    self.label:SetText('')
    self.summary:SetText('')
    Kaji.ClearTooltip(self)
    if self._hovered then
        self.gui._releasedHoverCard, self.gui._releasedHoverKey = self._hoverCard, self._hoverKey
    end
    self._hovered, self._hoverCard, self._hoverKey = nil, nil, nil
    self._syncHover(0, 0, 0, 0)
    self.hoverBg:SetAlpha(0)
    for _, action in ipairs(ACTIONS) do
        local button = self.actions[action.key]
        button._callback = nil
        Kaji.ClearTooltip(button)
        button:Hide()
    end
end

Kaji:RegisterWidgetType(WIDGET_TYPE, function(gui)
    ---@type KajiGUISectionHeader
    local header = CreateFrame('Button', nil, gui._poolHost, 'BackdropTemplate')
    header.gui = gui
    header._textLeft, header._textRight = 0, 0 -- OnSizeChanged can come before the first OnAcquire sets them
    header:RegisterForClicks('LeftButtonUp')

    local hoverBg = header:CreateTexture(nil, 'BACKGROUND')
    hoverBg:SetAllPoints()
    hoverBg:SetColorTexture(1, 1, 1, 0.04)
    hoverBg:SetAlpha(0)
    header.hoverBg = hoverBg

    -- Only the tween's alpha channel is used
    local fadeHover, syncHover = Core.Animations:CreateColorAnimator(header, function(_, _, _, alpha)
        hoverBg:SetAlpha(alpha)
    end, { 0, 0, 0, 0 }, gui.theme.animDuration)
    header._syncHover = syncHover

    local function SetHovered(hovered)
        header._hovered = hovered
        fadeHover(0, 0, 0, hovered and 1 or 0)
    end
    header._setHovered = SetHovered

    -- The full text only when the row can't show it
    header:SetScript('OnEnter', function(self)
        SetHovered(true)
        if self.label:IsTruncated() or self.summary:IsTruncated() or self._summary and not self.summary:IsShown() then
            Kaji.ShowTooltip(self)
        end
    end)
    header:SetScript('OnLeave', function()
        SetHovered(false)
        Kaji.HideTooltip()
    end)
    header:SetScript('OnSizeChanged', function(self)
        self:LayoutText()
    end)
    header:SetScript('OnClick', function(self)
        if self._onToggle then
            Core:SafeCall(self._onToggle)
        end
    end)

    local arrow = header:CreateTexture(nil, 'OVERLAY')
    arrow:NCSetSize(ARROW_SIZE, ARROW_SIZE)
    arrow:SetTexture(gui.theme.stepperTexture)
    arrow:NCDisablePixelSnap()
    header.arrow = arrow

    local label = header:CreateFontString(nil, 'OVERLAY')
    label:SetJustifyH('LEFT')
    label:SetWordWrap(false)
    header.label = label

    local summary = header:CreateFontString(nil, 'OVERLAY')
    summary:SetJustifyH('LEFT')
    summary:SetWordWrap(false)
    header.summary = summary

    -- The arrow is placed after the label so both exist before anchoring
    arrow:NCSetPoint('LEFT', header, 'LEFT', gui.theme.paddingSmall, 0)

    -- Every action is made up front and hidden when unused, so a recycled header has them all
    header.actions = {}
    for _, action in ipairs(ACTIONS) do
        ---@type KajiGUISectionHeaderAction
        local button = gui:CreateIconButton(header, nil, ACTION_SIZE)
        if action.size then
            button.icon:ClearAllPoints()
            button.icon:NCSetSize(action.size, action.size)
            button.icon:SetPoint('CENTER')
        end
        SetIcon(button.icon, action, gui.theme)
        -- Delete keeps its warning red at rest
        if action.color then
            button:SetRestColor(gui.theme[action.color])
        end

        -- Entering a child fires the row's OnLeave, so the button lights the row again
        button._onEnter = function()
            SetHovered(true)
        end
        button._onLeave = function()
            SetHovered(false)
        end
        button:SetScript('OnClick', function(self)
            if self._callback then
                Core:SafeCall(self._callback)
            end
        end)

        button:Hide()
        header.actions[action.key] = button
    end

    return Mixin(header, SectionHeaderMixin)
end)

-- Create --

---@param parent Frame
---@param labelText? string
---@param config? KajiGUISectionHeaderConfig
---@return KajiGUISectionHeader
function InstanceMixin:CreateSectionHeader(parent, labelText, config)
    return self:BuildWidget(WIDGET_TYPE, parent, labelText, config)
end

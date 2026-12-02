---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local L = Core.L

--[[
What sits beside a widget's label, the notice marker, the link arrow and the mixed tint
]]

local CreateFrame = CreateFrame
local GameTooltip = GameTooltip
local tconcat = table.concat
local ipairs = ipairs
local min = math.min
local type = type

local After = C_Timer.After

-- Notice --

local NOTICE_SIZE = 14
local NOTICE_GAP = 3
-- Only something wrong pulses, an info marker just explains and stays still
local NOTICE_LEVELS = {
    info = { title = 'Info', color = 'textMuted' },
    warning = { title = 'Warning', color = 'warning', pulse = true },
    error = { title = 'Error', color = 'error', pulse = true },
}

local NOTICE_PULSE_ALPHA = 0.25
local NOTICE_PULSE_STEP = 0.25 -- Seconds per fade, two flashes in all

---@param marker Frame
---@param label FontString?
---@param before Frame? sit left of this frame instead of after the label
local function PlaceNotice(marker, label, before)
    marker:ClearAllPoints()
    if before then
        marker:NCSetPoint('RIGHT', before, 'LEFT', -NOTICE_GAP, 0)
        return
    end
    ---@cast label -nil
    if label:GetNumPoints() == 1 then
        -- A label held by one point sizes to its text, so its right edge is where the text ends
        marker:NCSetPoint('LEFT', label, 'RIGHT', NOTICE_GAP, 0)
        return
    end

    local width = label:GetStringWidth()
    marker:NCSetPoint('LEFT', label, 'LEFT', min(width, label:GetWidth()) + NOTICE_GAP, 0)

    -- A cold font measures 0 on a fresh login's first pass, so place it again once loaded
    if width == 0 and (label:GetText() or '') ~= '' then
        After(0, function()
            if marker:IsShown() then
                PlaceNotice(marker, label)
            end
        end)
    end
end

---How far a shown notice marker reaches past its label, for layouts placing things after it
---@param owner Frame
---@return number
function Kaji.NoticeWidth(owner)
    local marker = owner._noticeMarker
    return marker and marker._noticeLevel and NOTICE_SIZE + NOTICE_GAP or 0
end

---Tints a notice marker from the current theme, the theme fire repaints every widget's
---@param owner Frame
function Kaji.PaintNotice(owner)
    local marker = owner._noticeMarker
    if not (marker and marker._noticeLevel) then return end

    local theme = marker._kajiGui.theme
    local color = theme[marker._noticeLevel.color]
    marker.icon:SetTexture(theme.noticeTexture)
    marker.icon:SetVertexColor(color[1], color[2], color[3], 1)
    marker._accentColor = color -- The tooltip titles in the level's color
end

---@param text string|string[]
---@return string
local function NoticeText(text)
    if type(text) ~= 'table' then
        return text
    end
    if #text == 1 then
        return text[1]
    end

    local lines = {}
    for i, line in ipairs(text) do
        lines[i] = '• ' .. line
    end
    return tconcat(lines, '\n')
end

-- Two soft flashes, so a message that just appeared catches the eye
-- Alpha rather than scale, as a scaled 14px marker steps a pixel at a time
---@param marker Frame
local function PulseNotice(marker)
    local pulse = marker._pulse
    if not pulse then
        pulse = marker:CreateAnimationGroup()
        for i = 1, 4 do
            local out = i % 2 == 1
            local fade = pulse:CreateAnimation('Alpha')
            fade:SetFromAlpha(out and 1 or NOTICE_PULSE_ALPHA)
            fade:SetToAlpha(out and NOTICE_PULSE_ALPHA or 1)
            fade:SetDuration(NOTICE_PULSE_STEP)
            fade:SetSmoothing('IN_OUT')
            fade:SetOrder(i)
        end
        marker._pulse = pulse
    end
    pulse:Stop()
    pulse:Play()
end

---A marker after label showing the message on hover, nil hides it, once the label has text
---A warning or error pulses the first time it shows after the window opens, rebuilds don't
---@param owner Frame the widget or card the marker belongs to
---@param label FontString? what the marker follows, unused with before
---@param notice? KajiGUINotice
---@param before? Frame sit left of this frame instead, for rows whose buttons end on the right
function InstanceMixin:SetNotice(owner, label, notice, before)
    local gui = self
    local marker = owner._noticeMarker
    if not notice then
        if marker then
            marker:Hide()
            marker._noticeLevel = nil
            Kaji.ClearTooltip(marker)
        end
        return
    end

    if not marker then
        marker = CreateFrame('Frame', nil, owner)
        marker._tooltipAnchor = 'above'
        marker:EnableMouse(true)
        marker:NCSetSize(NOTICE_SIZE, NOTICE_SIZE)
        local icon = marker:CreateTexture(nil, 'OVERLAY')
        icon:SetAllPoints()
        icon:NCDisablePixelSnap()
        marker.icon = icon
        marker:SetScript('OnEnter', Kaji.ShowTooltip)
        marker:SetScript('OnLeave', Kaji.HideTooltip)
        owner._noticeMarker = marker
    end

    local level = NOTICE_LEVELS[notice.level] or NOTICE_LEVELS.warning
    local text = NoticeText(notice.text)
    marker._noticeLevel = level
    gui:SetTooltip(marker, notice.title or L[level.title], text)
    -- Above the widget's own hit areas, which can cover its label
    marker:SetFrameLevel(owner:GetFrameLevel() + 10)
    PlaceNotice(marker, label, before)
    Kaji.PaintNotice(owner)
    marker:Show()

    -- Keyed by the message, as pooled widgets and rebuilt cards move one between frames
    if not level.pulse then return end
    gui._noticesSeen = gui._noticesSeen or {}
    if not gui._noticesSeen[text] then
        gui._noticesSeen[text] = true
        PulseNotice(marker)
    end
end

-- Windows --

---The window whose content holds a widget, nil for one outside every window
---@param frame Frame
---@return KajiGUIWindowMixin?
function Kaji.WindowOf(frame)
    for _, window in ipairs(Kaji.windows) do
        local host = window.content
        local parent = host and frame:GetParent()
        while parent and parent ~= host.frame do
            parent = parent:GetParent()
        end
        if parent then
            return window
        end
    end
end

-- Link --

local LINK_SIZE = 12
Kaji.LINK_WIDTH = LINK_SIZE + NOTICE_GAP -- What a Text with a link keeps free at its right end

---@param marker Button
---@param hover number 0 at rest to 1 hovered
local function PaintLinkAt(marker, hover)
    local theme = marker._kajiGui.theme
    local rest, accent = theme.textMuted, theme.accent
    marker.icon:SetVertexColor(rest[1] + (accent[1] - rest[1]) * hover, rest[2] + (accent[2] - rest[2]) * hover,
        rest[3] + (accent[3] - rest[3]) * hover, 1)
    marker.paintGlow(hover)
end

---Repaints a link arrow from the current theme, as PaintNotice does a notice
---@param owner Frame
function Kaji.PaintLink(owner)
    local marker = owner._linkMarker
    if marker and marker:IsShown() then
        PaintLinkAt(marker, 0)
    end
end

---An arrow that opens another page, muted until hovered and hidden by nil
---It follows the label or with area sits at that frame's right end, the whole frame clicking
---@param owner Frame the widget the arrow belongs to
---@param label FontString? what the arrow follows, unused with area
---@param link? KajiGUILink
---@param area? Frame a note's own frame, all of it a link
function InstanceMixin:SetLink(owner, label, link, area)
    local gui = self
    owner._link = link
    local marker = owner._linkMarker
    if area then
        area:EnableMouse(link ~= nil)
    end
    if not link then
        if marker then
            if GameTooltip:IsOwned(marker) then
                Kaji.HideTooltip()
            end
            marker:Hide()
        end
        return
    end

    if not marker then
        marker = CreateFrame('Button', nil, owner)
        marker._tooltipAnchor = 'above'
        marker:NCSetSize(LINK_SIZE, LINK_SIZE)
        local icon = marker:CreateTexture(nil, 'OVERLAY')
        icon:SetAllPoints()
        icon:NCDisablePixelSnap()
        marker.icon = icon
        marker._kajiGui = gui
        marker.paintGlow = gui:AddIconGlow(marker, icon, LINK_SIZE, LINK_SIZE, gui.theme.linkGlowTexture)
        local animate = Core.Animations:CreateColorAnimator(marker, function(hover) PaintLinkAt(marker, hover) end, { 0, 0, 0, 0 }, gui.theme.animDuration)

        local function Enter()
            animate(1, 0, 0, 0)
            Kaji.ShowTooltip(marker)
        end
        local function Leave()
            animate(0, 0, 0, 0)
            Kaji.HideTooltip()
        end
        local function Open()
            local open = owner._link and owner._link.onClick
            if not open then return end
            -- Through the window it sits in, so the page it opens can lead back
            local window = Kaji.WindowOf(owner)
            if window then
                return window.content:FollowLink(open, window)
            end
            Core:SafeCall(open)
        end
        marker:SetScript('OnEnter', Enter)
        marker:SetScript('OnLeave', Leave)
        marker:SetScript('OnClick', Open)
        if area then
            area:SetScript('OnEnter', Enter)
            area:SetScript('OnLeave', Leave)
            area:SetScript('OnMouseUp', function(_, button)
                if button == 'LeftButton' then
                    Open()
                end
            end)
        end
        owner._linkMarker = marker
    end

    marker.icon:SetTexture(gui.theme.linkTexture)
    gui:SetTooltip(marker, link.tooltip, nil)
    marker:SetFrameLevel(owner:GetFrameLevel() + 10)
    marker:ClearAllPoints()

    local notice = owner._noticeMarker
    if area then
        marker:NCSetPoint('RIGHT', area, 'RIGHT', 0, 0)
    elseif notice and notice:IsShown() then
        marker:NCSetPoint('LEFT', notice, 'RIGHT', NOTICE_GAP, 0)
    else
        PlaceNotice(marker, label)
    end

    PaintLinkAt(marker, 0)
    marker:Show()
end

-- Mixed --

---A setting that differs between the things edited together, its label in theme.mixed
---The tooltip lists each value and the widget shows its empty state until ClearMixed
---@param owner Frame the widget, whose own OnEnter shows the tooltip
---@param mixed? KajiGUIMixedEntry[] nil when they all agree
---@param describe fun(value: any): string a value as the widget words it
function Kaji.SetMixed(owner, mixed, describe)
    owner._mixed = mixed
    owner._mixedDescribe = describe
end

---The mixed tint on a widget's label, called last in UpdateColors so a repaint keeps it
---@param owner table any widget, with gui, _mixed and UpdateColors
---@param label FontString
function Kaji.PaintMixed(owner, label)
    if not owner._mixed then return end

    local c = owner.gui.theme.mixed
    label:SetTextColor(c[1], c[2], c[3], 1)
end

---The first change writes one value to them all, so the mark goes and the widget repaints
---@param owner table a widget with UpdateColors
function Kaji.ClearMixed(owner)
    if not owner._mixed then return end

    owner._mixed = nil
    owner:UpdateColors()
end

---Lets every message pulse once more, for when the window opens again
function InstanceMixin:ResetNoticePulses()
    local gui = self
    gui._noticesSeen = nil
end

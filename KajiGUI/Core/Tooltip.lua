---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local L = Core.L

--[[
The tooltip every widget shows, its content kept in fields so a pooled widget never stacks handlers
]]

local GameTooltip = GameTooltip
local format = string.format
local tostring = tostring
local ipairs = ipairs
local type = type

local TOOLTIP_GAP = 4
local CURSOR_GAP = 30 -- Clear of the cursor art

-- Tooltip --

---Stores tooltip content in fields, never hooks, so a recycled widget can't stack handlers
---@param frame Frame
---@param title? string shown in the accent color
---@param tooltip? KajiTooltipBody
---@param owner? Frame what the tooltip opens beside, the frame itself by default
function InstanceMixin:SetTooltip(frame, title, tooltip, owner)
    local gui = self
    local text, default, content
    local kind = type(tooltip)
    if kind == 'function' then
        content = tooltip
    elseif kind == 'table' then
        text, default = tooltip.text, tooltip.default
    else
        text = tooltip
    end

    frame._kajiGui = gui
    frame._tooltipTitle = title
    frame._tooltipText = text
    frame._tooltipContent = content
    frame._tooltipDefault = default ~= nil and (type(default) == 'boolean' and (default and L['On'] or L['Off']) or tostring(default)) or nil
    frame._tooltipOwner = owner
end

---Opens GameTooltip by kind, at the cursor for rows and widgets, above a small icon so the
---next one stays clear, beside a field or list it helps you fill in
---@param owner Frame
---@param anchor? KajiTooltipAnchor cursor by default
function Kaji.AnchorTooltip(owner, anchor)
    if anchor == 'beside' then
        GameTooltip:SetOwner(owner, 'ANCHOR_NONE')
        GameTooltip:ClearAllPoints()
        GameTooltip:SetPoint('TOPLEFT', owner, 'TOPRIGHT', TOOLTIP_GAP, 0)
    elseif anchor == 'above' then
        GameTooltip:SetOwner(owner, 'ANCHOR_TOP', 0, TOOLTIP_GAP)
    else
        GameTooltip:SetOwner(owner, 'ANCHOR_CURSOR_RIGHT', CURSOR_GAP, 0)
    end
end

---Clears a frame's tooltip content, its scripts stay put
---@param frame Frame
function Kaji.ClearTooltip(frame)
    frame._tooltipTitle = nil
    frame._tooltipText = nil
    frame._tooltipContent = nil
    frame._tooltipDefault = nil
end

-- A list reads as one line each, a string wraps
---@param text string|string[]
---@param color number[]
local function AddBody(text, color)
    if type(text) == 'table' then
        for _, line in ipairs(text) do
            GameTooltip:AddLine(line, color[1], color[2], color[3], false)
        end
    else
        GameTooltip:AddLine(text, color[1], color[2], color[3], true)
    end
end

---Shows the tooltip configured by SetTooltip, from the widget's own OnEnter
---@param frame Frame
function Kaji.ShowTooltip(frame)
    local title, text, content = frame._tooltipTitle, frame._tooltipText, frame._tooltipContent
    -- An icon-only button carries an empty label, which is a title we must not print
    if title == '' then
        title = nil
    end
    if not (title or text or content or frame._mixed) then return end

    local theme = frame._kajiGui.theme
    local accent = frame._accentColor or theme.accent -- A config.accentColor widget titles in its own accent
    Kaji.AnchorTooltip(frame._tooltipOwner or frame, frame._tooltipAnchor)

    -- A filler writes its own header, so the widget's title is its to set and ours only appends
    if content then
        content(GameTooltip, frame)
    else
        GameTooltip:SetText(title or text, accent[1], accent[2], accent[3], 1, false)
    end
    if text and (content or title) then
        AddBody(text, theme.textSecondary)
    end
    if frame._tooltipDefault then
        GameTooltip:AddLine(format(L['Default: %s'], frame._tooltipDefault), theme.success[1], theme.success[2], theme.success[3])
    end
    -- A setting that differs lists each one's value, as WA does
    if frame._mixed then
        local mixed, secondary, primary = theme.mixed, theme.textSecondary, theme.textPrimary
        GameTooltip:AddLine(' ')
        GameTooltip:AddLine(L['Differs'], mixed[1], mixed[2], mixed[3])
        for _, entry in ipairs(frame._mixed) do
            GameTooltip:AddDoubleLine(entry.name, frame._mixedDescribe(entry.value), secondary[1], secondary[2], secondary[3], primary[1], primary[2], primary[3])
        end
    end
    GameTooltip:Show()
end

---Counterpart to ShowTooltip, for the widget's own OnLeave
function Kaji.HideTooltip()
    GameTooltip:Hide()
end

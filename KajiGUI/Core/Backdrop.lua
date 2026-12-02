---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local WHITE = Core.WhiteTexture

--[[
The standard backdrop every widget draws and the popup look on top of it
]]

local type = type

-- Backdrop --

-- A color given as a theme key, a literal {r,g,b[,a]} or nil
---@param theme table
---@param color? string|number[]
---@return number[]?
local function ResolveColor(theme, color)
    if type(color) == 'string' then
        return theme[color]
    end

    return color
end

---Re-applies the spec recorded by SetBackdrop, resolving theme colors fresh on every call
---@param frame Frame|BackdropTemplate
function Kaji.RefreshBackdrop(frame)
    local spec = frame._kajiBackdrop
    if not spec then return end
    local theme = frame._kajiGui.theme

    local bg = ResolveColor(theme, spec.bg)
    if bg then
        frame:SetBackdropColor(bg[1], bg[2], bg[3], spec.bgAlpha or bg[4] or 1)
    end

    local border = ResolveColor(theme, spec.border)
    if border then
        frame:SetBackdropBorderColor(border[1], border[2], border[3], spec.borderAlpha or border[4] or 1)
    end
end

---The ghost of a dragged row, in every list
---@type KajiGUIBackdropSpec
Kaji.DRAG_GHOST = { bg = 'bgMedium', bgAlpha = 0.95, border = 'accent' }

---Applies the standard backdrop and records the spec for RefreshBackdrop
---@param frame Frame|BackdropTemplate
---@param spec KajiGUIBackdropSpec
function InstanceMixin:SetBackdrop(frame, spec)
    local gui = self
    local theme = gui.theme
    local hasBorder = spec.border ~= nil
    local edgeSize = spec.edgeSize

    if type(edgeSize) == 'string' then
        edgeSize = theme[edgeSize]
    end

    frame:SetBackdrop({
        bgFile = spec.bg ~= nil and WHITE or nil,
        edgeFile = hasBorder and WHITE or nil,
        edgeSize = hasBorder and (edgeSize or 1) or nil,
        insets = spec.insets,
    })

    frame._kajiGui = gui
    frame._kajiBackdrop = spec
    Kaji.RefreshBackdrop(frame)
end

-- Popup --

---Shared popup look, the window's faint accent edge and a soft black shadow
---@param frame Frame|BackdropTemplate a frame with a backdrop edge
---@param accentEdge? boolean false keeps the plain widget border
---@return fun() restyle call again on theme changes
function InstanceMixin:StylePopup(frame, accentEdge)
    local gui = self
    local shadow = gui:CreateFrameGlow(frame, gui.theme.shadowSize)

    shadow:Show()

    return function()
        local theme = gui.theme
        local edge, alpha = theme.accent, theme.windowEdgeAlpha

        if accentEdge == false then
            edge, alpha = theme.widgetBorder, 1
        end

        frame:SetBackdropBorderColor(edge[1], edge[2], edge[3], alpha)
        shadow:SetVertexColor(0, 0, 0, theme.shadowAlpha)
    end
end

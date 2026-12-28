---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local Smooth = Core.Animations.Smooth
local WHITE = Core.WhiteTexture

--[[
A list row's or tab's selection and hover, and the tick box the slim checkbox draws
]]

local CreateColor = CreateColor
local CreateFrame = CreateFrame
local ipairs = ipairs
local max = math.max
local min = math.min

-- Row selection --

local SELECT_BAR = 2
local SELECT_HOVER = 0.2 -- How strongly hover previews the selection, in white
local SELECT_FADE = 0.15
local SELECT_EDGE_ALPHA = 0.6 -- The lines above and below a row's tint

-- Brightest in the middle, as two halves since a gradient only takes two colors
---@param row Frame
---@param alpha number
---@param side? "TOP"|"BOTTOM" a line along that edge, else the whole row
---@param height? number the line's
---@return table wash
local function CreateWash(row, alpha, side, height)
    local wash = { alpha = alpha }
    for _, half in ipairs({ 'LEFT', 'RIGHT' }) do
        local texture = row:CreateTexture(nil, 'BACKGROUND', nil, side and 2 or 1)
        texture:SetTexture(WHITE)
        local other = half == 'LEFT' and 'RIGHT' or 'LEFT'
        texture:NCSetPoint((side or 'TOP') .. half, row, (side or 'TOP') .. half, 0, 0)
        texture:NCSetPoint((side or 'BOTTOM') .. other, row, side or 'BOTTOM', 0, 0)
        if height then
            texture:NCSetHeight(height)
        end
        texture:NCDisablePixelSnap()
        wash[half] = texture
    end
    return wash
end

---A list row's or tab's selection, a 2px bar on its track's edge and a tint fading from it
---Dark until gui:SetRowSelection lights it, move row.selection.bar for a narrower stretch
---@param row Frame
---@param edge? "left"|"bottom" the track's side, left by default
---True or line is only the bar, none only the progress, center for rows never selected
---@param look? boolean|"line"|"none"|"center"
function InstanceMixin:CreateRowSelection(row, edge, look)
    local theme = self.theme
    if look == true then
        look = 'line'
    end
    local s = { lit = 0, hover = 0, litTo = 0, hoverTo = 0, lineOnly = look == 'line', none = look == 'none' }
    if look == 'center' then
        s.washes = {
            CreateWash(row, theme.selectionGlowAlpha),
            CreateWash(row, SELECT_EDGE_ALPHA, 'TOP', theme.borderSize),
            CreateWash(row, SELECT_EDGE_ALPHA, 'BOTTOM', theme.borderSize),
        }
        row.selection = s
        self:SetRowSelection(row, 0, 0, true)
        return
    end

    local bottom = edge == 'bottom'
    -- The tint fades away from the bar, VERTICAL runs bottom (first color) to top
    s.orientation = bottom and 'VERTICAL' or 'HORIZONTAL'

    s.bar = row:CreateTexture(nil, 'OVERLAY')
    s.bar:SetTexture(WHITE)
    if bottom then
        s.bar:NCSetHeight(SELECT_BAR)
        s.bar:NCSetPoint('BOTTOMLEFT', row, 'BOTTOMLEFT', 0, 0)
        s.bar:NCSetPoint('BOTTOMRIGHT', row, 'BOTTOMRIGHT', 0, 0)
    else
        s.bar:NCSetWidth(SELECT_BAR)
        s.bar:NCSetPoint('TOPLEFT', row, 'TOPLEFT', 0, 0)
        s.bar:NCSetPoint('BOTTOMLEFT', row, 'BOTTOMLEFT', 0, 0)
    end
    s.bar:NCDisablePixelSnap()

    s.tint = row:CreateTexture(nil, 'BACKGROUND', nil, 1)
    s.tint:SetTexture(WHITE)
    if bottom then
        s.tint:SetPoint('BOTTOMLEFT', s.bar, 'TOPLEFT')
        s.tint:SetPoint('TOPRIGHT')
    else
        s.tint:SetPoint('TOPLEFT', s.bar, 'TOPRIGHT')
        s.tint:SetPoint('BOTTOMRIGHT')

        -- Above the tint, below icons and text
        s.edges = {}
        for _, side in ipairs({ 'TOP', 'BOTTOM' }) do
            local line = row:CreateTexture(nil, 'BACKGROUND', nil, 2)
            line:SetTexture(WHITE)
            line:NCSetHeight(theme.borderSize)
            line:NCSetPoint(side .. 'LEFT', s.bar, side .. 'RIGHT', 0, 0)
            line:NCSetPoint(side .. 'RIGHT', row, side .. 'RIGHT', 0, 0)
            line:NCDisablePixelSnap()
            s.edges[#s.edges + 1] = line
        end
    end

    row.selection = s
    self:SetRowSelection(row, 0, 0, true)
end

---The row's eased selection and hover, for painting its label alongside
---@return number lit
---@return number hover
function Kaji.RowSelectionProgress(row)
    return Smooth(row.selection.lit), Smooth(row.selection.hover)
end

local HOVER_LIGHTEN = 0.6 -- How far a full hover goes toward textPrimary

---An accent shape lightens half as far as a label, a small shift on the bright color
Kaji.ACCENT_HOVER = 0.5

---The white wash on every other row of a long list, as the background shades sit too close
Kaji.STRIPE_ALPHA = 0.05

---A color lightened toward textPrimary as it's hovered, for every list, tab and button hover
---@param rest number[]
---@param hover number 0 at rest, 1 fully hovered
---@return number r
---@return number g
---@return number b
function InstanceMixin:HoverColor(rest, hover)
    local theme = self.theme
    local hi = theme.textPrimary
    return Core:ColorGradient(hover * HOVER_LIGHTEN, 1, rest[1], rest[2], rest[3], hi[1], hi[2], hi[3])
end

local function PaintRowSelection(row, theme)
    local s = row.selection
    local l, h = Kaji.RowSelectionProgress(row)
    local light = l + h * SELECT_HOVER
    local tinted = light > 0 and not s.none and not s.lineOnly

    for _, line in ipairs(s.edges or {}) do
        line:SetShown(tinted)
    end
    for _, wash in ipairs(s.washes or {}) do
        wash.LEFT:SetShown(tinted)
        wash.RIGHT:SetShown(tinted)
    end

    if light <= 0 or s.none then
        if s.washes then return end

        s.bar:Hide()
        s.tint:Hide()
        return
    end

    -- A hover preview is white and turns accent by how much of the light is selection
    local a, w = theme.accent, l / light
    local r, g, b = 1 + (a[1] - 1) * w, 1 + (a[2] - 1) * w, 1 + (a[3] - 1) * w
    local clear = CreateColor(r, g, b, 0)

    if s.washes then
        for _, wash in ipairs(s.washes) do
            local color = CreateColor(r, g, b, wash.alpha * light)
            wash.LEFT:SetGradient('HORIZONTAL', clear, color)
            wash.RIGHT:SetGradient('HORIZONTAL', color, clear)
        end
        return
    end

    s.bar:SetVertexColor(r, g, b, light)
    s.tint:SetGradient(s.orientation, CreateColor(r, g, b, theme.selectionGlowAlpha * light), clear)
    for _, line in ipairs(s.edges or {}) do
        line:SetGradient('HORIZONTAL', CreateColor(r, g, b, SELECT_EDGE_ALPHA * light), clear)
    end
    s.bar:Show()
    s.tint:SetShown(not s.lineOnly)
end

---Aims a row's selection at lit (selected) and hover, crossfading there unless instant
---@param lit number 0 or 1
---@param hover number 0 or 1
---@param instant? boolean snap, for a pooled row taking on a new entry
function InstanceMixin:SetRowSelection(row, lit, hover, instant)
    local theme = self.theme
    local s = row.selection
    s.litTo, s.hoverTo = lit, hover
    if instant then
        s.lit, s.hover = lit, hover
        PaintRowSelection(row, theme)
    end
end

---Steps a row's selection toward its aim, from the row's OnUpdate
---@return boolean moved repaint the label when true
function InstanceMixin:StepRowSelection(row, elapsed)
    local theme = self.theme
    local s = row.selection
    if s.lit == s.litTo and s.hover == s.hoverTo then return false end
    local step = elapsed / SELECT_FADE

    s.lit = s.litTo > s.lit and min(s.lit + step, s.litTo) or max(s.lit - step, s.litTo)
    s.hover = s.hoverTo > s.hover and min(s.hover + step, s.hoverTo) or max(s.hover - step, s.hoverTo)

    PaintRowSelection(row, theme)

    return true
end

-- Tick box --

---A square tick in the Checkbox knob's style, fill, mark and glow fading in while checked
---@param parent Frame
---@param size number
---@return KajiTickBox
function InstanceMixin:CreateTickBox(parent, size)
    local gui = self
    local box = CreateFrame('Frame', nil, parent, 'BackdropTemplate')
    box:NCSetSize(size, size)
    gui:SetBackdrop(box, { bg = { 0, 0, 0 }, bgAlpha = 0.9, border = 'widgetBorder', borderAlpha = 1 })
    ---@cast box KajiTickBox

    local glow = gui:CreateFrameGlow(box, gui.theme.glowReach, parent)

    local fill = box:CreateTexture(nil, 'ARTWORK')
    fill:SetAllPoints()
    fill:NCDisablePixelSnap()

    local check = box:CreateTexture(nil, 'OVERLAY')
    check:SetAllPoints()
    check:NCDisablePixelSnap()

    local cross = box:CreateTexture(nil, 'OVERLAY')
    cross:NCSetSize(size, size)
    cross:NCSetPoint('CENTER', box, 'CENTER', 0, 0)
    cross:NCDisablePixelSnap()
    cross:SetVertexColor(0, 0, 0, 1)

    local progress, hovered, enabled = 0, false, true
    local triState ---@type boolean?

    -- One tween drives fill, mark and glow together, only its alpha channel is used
    local function Paint(_, _, _, p)
        progress = p
        local negated = triState == false
        local color = gui.theme.accent
        if triState ~= nil then
            color = triState and gui.theme.success or gui.theme.error
        end
        fill:SetColorTexture(color[1], color[2], color[3], p)
        check:SetAlpha(negated and 0 or p)
        cross:SetAlpha(negated and p or 0)
        gui:SetFrameGlow(glow, enabled and p or 0, color)
    end
    local animate, sync = Core.Animations:CreateColorAnimator(box, Paint, { 0, 0, 0, 0 }, gui.theme.animDuration)
    local animateEdge, syncEdge = Core.Animations:CreateHoverColorAnimator(
        box,
        function(r, g, b)
            box:SetBackdropBorderColor(r, g, b, 1)
        end,
        gui.theme.widgetBorder,
        gui.theme.accent,
        gui.theme.animDuration
    )

    function box:SetChecked(checked, instant)
        local target = checked and 1 or 0
        if instant then
            sync(0, 0, 0, target)
            Paint(0, 0, 0, target)
        else
            animate(0, 0, 0, target)
        end
    end

    function box:SetHovered(isHovered, instant)
        if instant then
            hovered = isHovered
            local edge = hovered and gui.theme.accent or gui.theme.widgetBorder
            syncEdge(edge[1], edge[2], edge[3], 1)
            self:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1)
        elseif isHovered ~= hovered then
            hovered = isHovered
            animateEdge(hovered)
        end
    end

    function box:SetEnabled(isEnabled)
        enabled = isEnabled
        Paint(0, 0, 0, progress)
    end

    function box:SetTriState(state)
        triState = state
        Paint(0, 0, 0, progress)
    end

    function box:Repaint()
        Kaji.RefreshBackdrop(self)
        check:SetTexture(gui.theme.checkTexture)
        cross:SetTexture(gui.theme.crossTexture)
        Paint(0, 0, 0, progress)
        self:SetHovered(hovered, true)
    end

    check:SetTexture(gui.theme.checkTexture)
    cross:SetTexture(gui.theme.crossTexture)
    return box
end

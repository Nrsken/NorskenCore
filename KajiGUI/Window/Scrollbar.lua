---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local pixel = Core.Pixel
local ARROW_TEXTURE = Core.Media.GUITextures .. 'collapse-bold.png'

--[[
# Scrollbar

A themed vertical scrollbar bound to a ScrollFrame, scrolling on the pixel grid, by mouse wheel and
by the arrow at each end

## Example

local scrollbar = gui:CreateScrollbar(scrollFrame, { width = theme.scrollbarWidth })
scrollbar:UpdateVisibility(scrollChild:GetHeight(), scrollFrame:GetHeight())
]]

local CreateFrame = CreateFrame
local ipairs = ipairs
local abs = math.abs
local max = math.max
local min = math.min
local Mixin = Mixin
local PI = math.pi

local THUMB_INSET = 2
local ARROW_ICON_SCALE = 0.85 -- Of the scrollbar's width
local THUMB_REST_ALPHA = 0.6
local THUMB_HOVER_ALPHA = 0.5 -- Accent, full while dragged
local ARROW_HOLD_DELAY = 0.35
local ARROW_HOLD_INTERVAL = 0.06
local SNAP_TOLERANCE = 0.001

---@class KajiGUIScrollbarMixin
local ScrollbarMixin = {}

---An arrow dims at the end it leads to
function ScrollbarMixin:UpdateArrows()
    local value = self:GetValue()
    local low, high = self:GetMinMaxValues()
    self.up:SetEnabled(value - low > SNAP_TOLERANCE)
    self.down:SetEnabled(high - value > SNAP_TOLERANCE)
end

---Shows the scrollbar when the content outgrows the frame, returns whether it shows
---@param contentHeight number
---@param frameHeight number
---@return boolean visible
function ScrollbarMixin:UpdateVisibility(contentHeight, frameHeight)
    -- A fractional max would clamp the bottom back onto fractions, defeating the snap
    local range = pixel.ToPixelGrid(contentHeight - frameHeight)
    -- Snapped, as a slider at 0..0 hides its thumb for good, even once the range grows
    local needsScrollbar = range > 0
    if needsScrollbar then
        self:SetMinMaxValues(0, range)
        self:Show()
        self.thumb:Show()
    else
        self:Hide()
        self:SetMinMaxValues(0, 0)
        self._scrollFrame:SetVerticalScroll(0)
    end
    self:UpdateArrows()
    return needsScrollbar
end

-- An arrow past one end of the track, scrolling on while it's held
---@param gui KajiGUIInstance
---@param scrollbar KajiGUIScrollbarMixin
---@param width number
---@param up boolean
---@param Scroll fun(delta: number)
---@return KajiIconButton
local function CreateArrow(gui, scrollbar, width, up, Scroll)
    local arrow = gui:CreateIconButton(scrollbar, ARROW_TEXTURE, width)
    if up then
        arrow:NCSetPoint('BOTTOMLEFT', scrollbar, 'TOPLEFT', 0, 0)
    else
        arrow:NCSetPoint('TOPLEFT', scrollbar, 'BOTTOMLEFT', 0, 0)
    end
    arrow.icon:ClearAllPoints()
    arrow.icon:NCSetSize(width * ARROW_ICON_SCALE, width * ARROW_ICON_SCALE)
    arrow.icon:NCSetPoint('CENTER', arrow, 'CENTER', 0, 0)
    arrow.icon:SetRotation(up and PI or 0)

    -- The button's own OnUpdate fades its hover
    local timer = CreateFrame('Frame', nil, arrow)
    local delta = up and 1 or -1
    local wait = 0
    local function Release() timer:SetScript('OnUpdate', nil) end
    local function Hold(_, elapsed)
        -- Dimmed at the end, a button that's off never hears the mouse let go
        if not arrow:IsEnabled() then
            Release()
            return
        end
        wait = wait - elapsed
        if wait <= 0 then
            wait = ARROW_HOLD_INTERVAL
            Scroll(delta)
        end
    end
    arrow:SetScript('OnMouseDown', function(_, button)
        if button ~= 'LeftButton' then return end

        wait = ARROW_HOLD_DELAY
        Scroll(delta)
        timer:SetScript('OnUpdate', Hold)
    end)
    arrow:SetScript('OnMouseUp', Release)
    timer:SetScript('OnHide', Release)
    return arrow
end

---Creates a scrollbar for a ScrollFrame
---@param scrollFrame ScrollFrame
---@param options? KajiGUIScrollbarOptions
---@return KajiGUIScrollbarMixin
function InstanceMixin:CreateScrollbar(scrollFrame, options)
    options = options or {}
    local width = options.width or 12
    local thumbHeight = options.thumbHeight or 30
    local padding = options.padding or { top = 0, bottom = 0, right = 0 }
    local scrollStep = options.scrollStep or 20

    local gui = self
    local theme = self.theme
    local parent = scrollFrame:GetParent()
    local anchorFrame = options.anchorToScrollFrame and scrollFrame or parent

    -- Its fields and the mixin go on below
    ---@type KajiGUIScrollbarMixin
    local scrollbar = CreateFrame('Slider', nil, parent)
    -- The track runs between the arrows
    scrollbar:NCSetPoint('TOPRIGHT', anchorFrame, 'TOPRIGHT', -padding.right, -padding.top - width)
    scrollbar:NCSetPoint('BOTTOMRIGHT', anchorFrame, 'BOTTOMRIGHT', -padding.right, padding.bottom + width)
    scrollbar:NCSetWidth(width)
    scrollbar:SetOrientation('VERTICAL')

    scrollbar:SetValueStep(pixel.GetMult())
    scrollbar:SetMinMaxValues(0, 1)
    scrollbar:SetValue(0)
    scrollbar:Hide()

    -- Grabbed anywhere across the bar, a little less of it is drawn
    scrollbar:SetThumbTexture(Core.WhiteTexture)
    local thumb = scrollbar:GetThumbTexture()
    thumb:SetSize(width, thumbHeight)
    thumb:SetAlpha(0)
    scrollbar.thumb = thumb
    scrollbar._scrollFrame = scrollFrame

    local line = scrollbar:CreateTexture(nil, 'OVERLAY')
    line:NCSetWidth(width - THUMB_INSET * 2)
    line:NCSetPoint('TOP', thumb, 'TOP', 0, 0)
    line:NCSetPoint('BOTTOM', thumb, 'BOTTOM', 0, 0)
    line:NCDisablePixelSnap()

    -- Gray at rest, a dim accent on hover, the full accent while dragged
    local dragging = false
    -- The state last drawn, so the hover poll only repaints on a change
    local painted
    local function PaintThumb(force)
        local state = dragging and 'drag' or (thumb:IsMouseOver() and 'hover' or 'rest')
        if state == painted and force ~= true then return end

        painted = state
        if state == 'rest' then
            local c = theme.textMuted
            line:SetColorTexture(c[1], c[2], c[3], THUMB_REST_ALPHA)
        else
            local c = theme.accent
            line:SetColorTexture(c[1], c[2], c[3], state == 'drag' and 1 or THUMB_HOVER_ALPHA)
        end
    end

    -- The thumb is a texture without mouse scripts, so its hover is polled while on the track
    scrollbar:SetScript('OnEnter', function(self)
        self:SetScript('OnUpdate', PaintThumb)
        PaintThumb()
    end)
    scrollbar:SetScript('OnLeave', function(self)
        self:SetScript('OnUpdate', nil)
        PaintThumb()
    end)
    scrollbar:SetScript('OnMouseDown', function()
        dragging = true
        PaintThumb()
    end)
    scrollbar:SetScript('OnMouseUp', function()
        dragging = false
        PaintThumb()
    end)

    PaintThumb(true)
    gui.RegisterCallback(scrollbar, 'ThemeChanged', function() PaintThumb(true) end)

    local isSnapping = false
    scrollbar:SetScript('OnValueChanged', function(bar, value)
        scrollFrame:SetVerticalScroll(pixel.ToPixelGrid(value))
        if bar.onValueChanged then
            bar.onValueChanged(bar, value)
        end
        bar:UpdateArrows()

        if isSnapping then return end
        local snappedValue = pixel.ToPixelGrid(value)
        if abs(value - snappedValue) > SNAP_TOLERANCE then
            isSnapping = true
            bar:SetValue(snappedValue)
            isSnapping = false
        end
    end)

    ---@param delta number steps up, negative for down
    local function Scroll(delta)
        local low, high = scrollbar:GetMinMaxValues()
        scrollbar:SetValue(max(low, min(high, scrollbar:GetValue() - delta * scrollStep)))
    end
    local function OnMouseWheel(_, delta) Scroll(delta) end
    scrollFrame:EnableMouseWheel(true)
    scrollFrame:SetScript('OnMouseWheel', OnMouseWheel)
    scrollbar:EnableMouseWheel(true)
    scrollbar:SetScript('OnMouseWheel', OnMouseWheel)

    Mixin(scrollbar, ScrollbarMixin)
    scrollbar.up = CreateArrow(gui, scrollbar, width, true, Scroll)
    scrollbar.down = CreateArrow(gui, scrollbar, width, false, Scroll)
    for _, arrow in ipairs({ scrollbar.up, scrollbar.down }) do
        arrow:EnableMouseWheel(true)
        arrow:SetScript('OnMouseWheel', OnMouseWheel)
    end
    return scrollbar
end

---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local pixel = Core.Pixel

--[[
# Scrollbar

A themed vertical scrollbar bound to a ScrollFrame, scrolling on the pixel grid and by mouse wheel

## Example

local scrollbar = gui:CreateScrollbar(scrollFrame, { width = 8 })
scrollbar:UpdateVisibility(scrollChild:GetHeight(), scrollFrame:GetHeight())
]]

local CreateFrame = CreateFrame
local abs = math.abs
local max = math.max
local min = math.min
local Mixin = Mixin

local THUMB_REST_ALPHA = 0.6 -- The slider thumb's gray
local THUMB_HOVER_ALPHA = 0.5 -- Accent, full while dragged

---@class KajiGUIScrollbarMixin
local ScrollbarMixin = {}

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
    return needsScrollbar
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
    local scrollbar = CreateFrame('Slider', nil, parent, 'BackdropTemplate')
    scrollbar:NCSetPoint('TOPRIGHT', anchorFrame, 'TOPRIGHT', -padding.right, -padding.top)
    scrollbar:NCSetPoint('BOTTOMRIGHT', anchorFrame, 'BOTTOMRIGHT', -padding.right, padding.bottom)
    scrollbar:NCSetWidth(width)
    gui:SetBackdrop(scrollbar, { bg = 'bgDark', border = 'border' })
    scrollbar:SetOrientation('VERTICAL')

    scrollbar:SetValueStep(pixel.GetMult())
    scrollbar:SetMinMaxValues(0, 1)
    scrollbar:SetValue(0)
    scrollbar:Hide()

    scrollbar:SetThumbTexture(Core.WhiteTexture)
    local thumb = scrollbar:GetThumbTexture()
    thumb:SetSize(width, thumbHeight)
    scrollbar.thumb = thumb

    local thumbBorder = CreateFrame('Frame', nil, scrollbar, 'BackdropTemplate')
    thumbBorder:NCSetPoint('TOPLEFT', thumb, 0, 0)
    thumbBorder:NCSetPoint('BOTTOMRIGHT', thumb, 0, 0)
    gui:SetBackdrop(thumbBorder, { border = 'border' })
    scrollbar.thumbBorder = thumbBorder

    scrollbar._scrollFrame = scrollFrame

    thumb:HookScript('OnShow', function() thumbBorder:Show() end)
    thumb:HookScript('OnHide', function() thumbBorder:Hide() end)

    -- Gray at rest like the slider thumb, a dim accent on hover, the full accent while dragged
    local dragging = false
    -- The state last drawn, so the hover poll only repaints on a change
    local painted
    local function PaintThumb(force)
        local state = dragging and 'drag' or (thumbBorder:IsMouseOver() and 'hover' or 'rest')
        if state == painted and force ~= true then return end

        painted = state
        if state == 'rest' then
            local c = theme.textSecondary
            thumb:SetColorTexture(c[1], c[2], c[3], THUMB_REST_ALPHA)
        else
            local c = theme.accent
            thumb:SetColorTexture(c[1], c[2], c[3], state == 'drag' and 1 or THUMB_HOVER_ALPHA)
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

    -- Colors, now and on every theme change
    local function Restyle()
        Kaji.RefreshBackdrop(scrollbar)
        Kaji.RefreshBackdrop(thumbBorder)
        PaintThumb(true)
    end
    Restyle()
    gui.RegisterCallback(scrollbar, 'ThemeChanged', Restyle)

    local isSnapping = false
    scrollbar:SetScript('OnValueChanged', function(bar, value)
        scrollFrame:SetVerticalScroll(pixel.ToPixelGrid(value))
        if bar.onValueChanged then
            bar.onValueChanged(bar, value)
        end

        if isSnapping then return end
        local snappedValue = pixel.ToPixelGrid(value)
        if abs(value - snappedValue) > 0.001 then
            isSnapping = true
            bar:SetValue(snappedValue)
            isSnapping = false
        end
    end)

    local function OnMouseWheel(_, delta)
        local currentVal = scrollbar:GetValue()
        local minVal, maxVal = scrollbar:GetMinMaxValues()
        scrollbar:SetValue(max(minVal, min(maxVal,currentVal - delta * scrollStep)))
    end
    scrollFrame:EnableMouseWheel(true)
    scrollFrame:SetScript('OnMouseWheel', OnMouseWheel)
    scrollbar:EnableMouseWheel(true)
    scrollbar:SetScript('OnMouseWheel', OnMouseWheel)

    Mixin(scrollbar, ScrollbarMixin)
    return scrollbar
end

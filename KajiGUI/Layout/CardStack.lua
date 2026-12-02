---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin

--[[
# CardStack

Cards stacked down a scroll child, each under the last, with the scroll child sized to fit them.
Pausing it batches several changes into one reflow

## Example

local stack = gui:CreateCardStack(scrollChild, yOffset)
]]

local ipairs = ipairs
local Mixin = Mixin

---@class KajiGUICardStackMixin
local CardStackMixin = {}

---@generic T : Frame
---@param card T
---@return T card the same card, for inline use
function CardStackMixin:Add(card)
    self.cards[#self.cards + 1] = card
    -- Lets a card that grew on its own (auto-height text) pull the stack back into line
    card._onHeightChanged = function() self:DoLayout() end
    return card
end

---Re-anchors every card below the previous one and sizes the scroll child
---Call after any card changes height
---@return number height the total stack height the scroll child was sized to
function CardStackMixin:DoLayout()
    -- Re-anchoring a card can resize it, as auto-height text remeasures, which lands back here
    -- mid-pass, so that folds into one more pass rather than recursing
    if self.laying then
        self.pending = true
        return self.parent:GetHeight()
    end
    self.laying = true

    local pad = self.gui.theme.paddingSmall
    local y = self.topOffset
    for _, card in ipairs(self.cards) do
        card:ClearAllPoints()
        card:NCSetPoint('TOPLEFT', self.parent, 'TOPLEFT', pad, -y)
        card:NCSetPoint('RIGHT', self.parent, 'RIGHT', -pad, 0)
        card._yOffset = y
        y = card:GetNextOffset()
    end

    self.parent:NCSetHeight(y)
    self.laying = false

    if self.pending then
        self.pending = false
        return self:DoLayout()
    end

    if self.onLayout then
        self.onLayout(y)
    end

    return y
end

---Runs fn paused, then lays out once, as half-built heights would clamp the scroll
---@param fn fun()
---@return number height
function CardStackMixin:Batch(fn)
    if self.laying then
        Core:SafeCall(fn)
        self.pending = true
        return self.parent:GetHeight()
    end

    self.laying = true
    Core:SafeCall(fn)
    self.laying = false
    self.pending = false
    return self:DoLayout()
end

---@param parent Frame the scroll child
---@param topOffset? number y of the first card (defaults to a small padding)
---@param onLayout? fun(height: number) called after each layout, for the chrome around the stack
---@return KajiGUICardStack
function InstanceMixin:CreateCardStack(parent, topOffset, onLayout)
    ---@class KajiGUICardStack
    local stack = {
        gui = self,
        parent = parent,
        topOffset = topOffset or self.theme.paddingSmall,
        cards = {},
        laying = false,
        pending = false,
        onLayout = onLayout,
    }

    return Mixin(stack, CardStackMixin)
end

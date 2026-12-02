---@class NorskenCore
local Core = select(2, ...)
---@class NorskenAnimations
local Animations = {}
Core.Animations = Animations

--[[
# Kaji animations

Color tweens, a reject shake and the easings Kaji's widgets move by, on Core.Animations

## Example

local animate = Animations:CreateHoverColorAnimator(frame, setter, baseColor, hoverColor)
animate(true)
]]

local ipairs = ipairs

local DEFAULT_DURATION = 0.15
local WOBBLE_OFFSETS = { -6, 5, -4, 3, -2, 1 }
local WOBBLE_DURATION = 0.4

-- Easings --

---@param t number 0 to 1
---@return number
local function EaseOutQuad(t)
    return 1 - (1 - t) * (1 - t)
end

---@param t number 0 to 1
---@return number
function Animations.EaseInQuad(t)
    return t * t
end

---@param t number 0 to 1
---@return number
function Animations.EaseOutCubic(t)
    return 1 - (1 - t) * (1 - t) * (1 - t)
end

---Slow at both ends, a selection or hover settling in
---@param t number 0 to 1
---@return number
function Animations.Smooth(t)
    return t * t * (3 - 2 * t)
end

---Tween a color to a target over a duration, the setter draws each step
---@param frame Frame
---@param setter fun(r: number, g: number, b: number, a: number)
---@param initialColor number[]
---@param duration? number
---@return fun(toR: number, toG: number, toB: number, toA?: number) animate
---@return fun(r: number, g: number, b: number, a?: number) setCurrent
function Animations:CreateColorAnimator(frame, setter, initialColor, duration)
    duration = duration or DEFAULT_DURATION

    local curR = initialColor[1]
    local curG = initialColor[2]
    local curB = initialColor[3]
    local curA = initialColor[4] or 1

    local animGroup = frame:CreateAnimationGroup()
    animGroup:CreateAnimation('Animation'):SetDuration(duration)

    local fromR, fromG, fromB, fromA = curR, curG, curB, curA
    local toR, toG, toB, toA = curR, curG, curB, curA

    animGroup:SetScript('OnUpdate', function()
        local progress = EaseOutQuad(animGroup:GetProgress())
        curR = fromR + (toR - fromR) * progress
        curG = fromG + (toG - fromG) * progress
        curB = fromB + (toB - fromB) * progress
        curA = fromA + (toA - fromA) * progress
        setter(curR, curG, curB, curA)
    end)

    animGroup:SetScript('OnFinished', function()
        curR, curG, curB, curA = toR, toG, toB, toA
        setter(curR, curG, curB, curA)
    end)

    ---@param newR number
    ---@param newG number
    ---@param newB number
    ---@param newA number?
    local function animate(newR, newG, newB, newA)
        animGroup:Stop()
        fromR, fromG, fromB, fromA = curR, curG, curB, curA
        toR, toG, toB, toA = newR, newG, newB, newA or curA
        animGroup:Play()
    end

    ---@param r number
    ---@param g number
    ---@param b number
    ---@param a number?
    local function setCurrent(r, g, b, a)
        animGroup:Stop()
        curR, curG, curB, curA = r, g, b, a or curA
    end

    return animate, setCurrent
end

---Tween between a base and a hover color
---@param frame Frame
---@param setter fun(r: number, g: number, b: number, a: number)
---@param baseColor number[]
---@param hoverColor number[]
---@param duration? number
---@return fun(isHover: boolean) animate
---@return fun(r: number, g: number, b: number, a?: number) setCurrent
function Animations:CreateHoverColorAnimator(frame, setter, baseColor, hoverColor, duration)
    local animate, setCurrent = self:CreateColorAnimator(frame, setter, baseColor, duration)

    ---@param isHover boolean
    local function applyHover(isHover)
        local color = isHover and hoverColor or baseColor
        animate(color[1], color[2], color[3])
    end

    return applyHover, setCurrent
end

---Shake a frame sideways once, to reject invalid input
---@param frame Frame
function Animations:Wobble(frame)
    if frame._wobble and frame._wobble:IsPlaying() then return end

    if not frame._wobble then
        local animGroup = frame:CreateAnimationGroup()
        local stepDuration = WOBBLE_DURATION / #WOBBLE_OFFSETS

        for i, offset in ipairs(WOBBLE_OFFSETS) do
            local anim = animGroup:CreateAnimation('Translation')
            anim:SetOffset(offset, 0)
            anim:SetDuration(stepDuration)
            anim:SetOrder(i)
            anim:SetSmoothing('OUT')
        end

        local reset = animGroup:CreateAnimation('Translation')
        reset:SetOffset(0, 0)
        reset:SetDuration(0.01)
        reset:SetOrder(#WOBBLE_OFFSETS + 1)

        frame._wobble = animGroup
    end

    frame._wobble:Play()
end

-- Exports --

Animations.EaseOutQuad = EaseOutQuad

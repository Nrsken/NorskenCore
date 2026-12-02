---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local EaseOutCubic = Core.Animations.EaseOutCubic
local EaseInQuad = Core.Animations.EaseInQuad

--[[
# Fold

Sections and groups opening and closing, as cards, sidebars and trees do. Opening eases out and closing
eases in, and a toggle mid-way turns round from wherever the fold has got to

## Example

gui:StartFold(anims, key, expanded and 1 or 0)
local finished, running = Kaji.StepFolds(anims, elapsed) -- From an OnUpdate, finished keys still in anims
]]

local min = math.min
local pairs = pairs

---@param anims table<any, KajiFold>
---@param key any
---@param to 0|1
---@return KajiFold
function InstanceMixin:StartFold(anims, key, to)
    local running = anims[key]
    local from = running and running.p or 1 - to
    local fold = {
        p = from,
        from = from,
        to = to,
        t = 0,
        duration = to == 1 and self.theme.expandDuration or self.theme.collapseDuration,
    }
    anims[key] = fold
    return fold
end

---@param anims table<any, KajiFold>
---@param elapsed number
---@return any[]? finished keys that reached their end, left in anims for one last layout
---@return boolean running
function Kaji.StepFolds(anims, elapsed)
    local finished, running = nil, false
    for key, fold in pairs(anims) do
        fold.t = min(fold.t + elapsed, fold.duration)
        local x = fold.t / fold.duration
        local eased = fold.to > fold.from and EaseOutCubic(x) or EaseInQuad(x)
        fold.p = fold.from + (fold.to - fold.from) * eased
        if x >= 1 then
            finished = finished or {}
            finished[#finished + 1] = key
        else
            running = true
        end
    end
    return finished, running
end

---@class NorskenCore
local Core = select(2, ...)

--[[
The animation presets and the one builder turning a saved slot into an AnimationGroup on a region
]]

local CopyTable = CopyTable
local floor = math.floor
local ipairs = ipairs
local abs = math.abs
local cos = math.cos
local max = math.max
local min = math.min
local sin = math.sin
local pairs = pairs
local PI = math.pi

-- What a preset's build makes on the group and its configure sets
---@class NorskenCore.AnimationFadeParts
---@field fade Alpha

---@class NorskenCore.AnimationSlideParts : NorskenCore.AnimationFadeParts
---@field moves Translation[]

---@class NorskenCore.AnimationScaleParts : NorskenCore.AnimationFadeParts
---@field scale Scale

---@class NorskenCore.AnimationStepParts
---@field jump Translation
---@field steps Translation[]

---@class NorskenCore.AnimationCurveParts : NorskenCore.AnimationStepParts
---@field fade Alpha

---@alias NorskenCore.AnimationParts NorskenCore.AnimationFadeParts|NorskenCore.AnimationStepParts|Animation[]

---@class NorskenCore.AnimationPreset
---@field defaults NorskenCore.AnimationPresetDefaults
---@field build fun(group: AnimationGroup): NorskenCore.AnimationParts
---@field configure fun(parts: NorskenCore.AnimationParts, slot: NorskenCore.AnimationSlot, rest: number)
---@field scales boolean? Never on text or an aura button
---@field size (fun(p: number, slot: NorskenCore.AnimationSlot): number, number, number)? Width, height, alpha
---@field uniform boolean? width and height move together
---@field move (fun(p: number, slot: NorskenCore.AnimationSlot): number, number, number)? X, y, alpha

-- A new slot starts here, picking a preset writes that preset's defaults over it
---@type NorskenCore.AnimationSlot
Core.ANIMATION_SLOT_TEMPLATE = {
    Preset = 'none',
    Duration = 0.4,
    Smoothing = 'IN_OUT',
    Alpha = 0,
    Scale = 1.25,
    Distance = 20,
}

---@type NorskenCore.AnimationSettings
Core.ANIMATION_TEMPLATE = {
    Start = CopyTable(Core.ANIMATION_SLOT_TEMPLATE),
    Main = CopyTable(Core.ANIMATION_SLOT_TEMPLATE),
    Finish = CopyTable(Core.ANIMATION_SLOT_TEMPLATE),
}

---@type NorskenCore.AnimationPhase[]
Core.ANIMATION_PHASES = { 'Start', 'Main', 'Finish' }

---@type SmoothingType[]
Core.ANIMATION_SMOOTHING = { 'NONE', 'IN', 'OUT', 'IN_OUT' }

-- In the order the WA style lists them
---@type string[]
local IN_OUT = {
    'none', 'bounce', 'fade', 'shrink', 'grow', 'slidebottom', 'slideleft', 'slideright', 'slidetop', 'spiral',
    'starshake',
}
---@type NorskenCore.AnimationPresetLists
Core.ANIMATION_PRESETS = {
    Start = IN_OUT,
    Main = { 'none', 'flash', 'bounce', 'flip', 'pulse', 'shake', 'spin', 'spiral' },
    Finish = IN_OUT,
}

local STAR_SPOKES = 10
-- A spin or flip's narrowest, never a zero scale
local SQUEEZED = 0.02

-- Parts --

---@generic T: Animation
---@param group AnimationGroup
---@param kind `T`
---@param count number
---@return T[]
local function Create(group, kind, count)
    local anims = {}
    for order = 1, count do
        local anim = group:CreateAnimation(kind)
        anim:SetOrder(order)
        anims[order] = anim
    end
    return anims
end

-- Sizes --

-- A size track's progress through the native smoothing curves, close to the engine's
---@param smoothing SmoothingType
---@param p number
---@return number
local function Ease(smoothing, p)
    if smoothing == 'IN' then
        return p * p
    elseif smoothing == 'OUT' then
        return 1 - (1 - p) * (1 - p)
    elseif smoothing == 'IN_OUT' then
        return p < 0.5 and 2 * p * p or 1 - 2 * (1 - p) * (1 - p)
    end
    return p
end

---@param from number
---@param to number
---@param p number
---@return number
local function Lerp(from, to, p)
    return from + (to - from) * p
end

-- The same squeeze as the native Spin and Flip, to the narrowest and back twice
---@param wide boolean
---@return fun(p: number, slot: NorskenCore.AnimationSlot): number, number, number
local function SqueezeSize(wide)
    return
    ---@param p number
    ---@param slot NorskenCore.AnimationSlot
    ---@return number, number, number
    function(p, slot)
        local quarter = floor(p * 4)
        if quarter > 3 then
            quarter = 3
        end
        local eased = Ease(slot.Smoothing, p * 4 - quarter)
        local by = quarter % 2 == 0 and Lerp(1, SQUEEZED, eased) or Lerp(SQUEEZED, 1, eased)
        if wide then
            return by, 1, 1
        end
        return 1, by, 1
    end
end

---@param p number
---@param slot NorskenCore.AnimationSlot
---@return number, number, number
local function PulseSize(p, slot)
    local growing = p < 0.5
    local eased = Ease(slot.Smoothing, growing and p * 2 or p * 2 - 1)
    local by = growing and Lerp(1, slot.Scale, eased) or Lerp(slot.Scale, 1, eased)
    return by, by, 1
end

---@param fade Alpha
---@param from number
---@param to number
---@param slot NorskenCore.AnimationSlot
local function SetFade(fade, from, to, slot)
    fade:SetFromAlpha(from)
    fade:SetToAlpha(to)
    fade:SetDuration(slot.Duration)
    fade:SetSmoothing(slot.Smoothing)
end

-- Curves --

-- Each takes the progress and gives an offset at distance 1, ending at the resting spot

---@param p number
---@return number, number
local function BounceIn(p)
    return 0, abs(sin(p * 3.5 * PI)) * (1 - p)
end

---@param p number
---@return number, number
local function SpiralIn(p)
    local angle = p * 3 * PI
    return (1 - p) * cos(angle), (1 - p) * sin(angle)
end

---@param spoke number
---@return number, number
local function StarPoint(spoke)
    local reach = 1 - spoke / STAR_SPOKES
    local angle = spoke * 0.8 * PI
    return reach * cos(angle), reach * sin(angle)
end

-- Straight lines between the star's points, shrinking in to the resting spot
---@param p number
---@return number, number
local function StarIn(p)
    local spoke = min(floor(p * STAR_SPOKES), STAR_SPOKES - 1)
    local along = p * STAR_SPOKES - spoke
    local fromX, fromY = StarPoint(spoke)
    local toX, toY = StarPoint(spoke + 1)
    return Lerp(fromX, toX, along), Lerp(fromY, toY, along)
end

-- A loop that ends where it began
---@param p number
---@return number, number
local function SpiralLoop(p)
    local angle = (p + 0.25) * 2 * PI
    return cos(angle) * cos(angle * 2), abs(cos(angle)) * sin(angle * 2)
end

local CURVES = { bounce = BounceIn, spiral = SpiralIn, starshake = StarIn }

-- A curve as Translation steps, as a long Path stopped short of its last point in game
-- They share one order and start one after another, so a fade runs across the whole curve
---@param group AnimationGroup
---@param count number
---@return NorskenCore.AnimationStepParts
local function BuildSteps(group, count)
    local jump = group:CreateAnimation('Translation') ---@type Translation
    jump:SetOrder(1)
    jump:SetDuration(0)
    local steps = {}
    for index = 1, count do
        local step = group:CreateAnimation('Translation') ---@type Translation
        step:SetOrder(1)
        step:SetSmoothing('NONE')
        steps[index] = step
    end
    return { jump = jump, steps = steps }
end

---@param parts NorskenCore.AnimationStepParts
---@param curve fun(p: number): number, number
---@param reverse boolean the curve run backwards, leaving the resting spot
---@param slot NorskenCore.AnimationSlot
local function SetSteps(parts, curve, reverse, slot)
    local distance = slot.Distance
    local lastX, lastY = curve(reverse and 1 or 0)
    parts.jump:SetOffset(lastX * distance, lastY * distance)
    local steps = parts.steps
    local count = #steps
    local length = slot.Duration / count
    for index, step in ipairs(steps) do
        local p = index / count
        local x, y = curve(reverse and 1 - p or p)
        step:SetOffset((x - lastX) * distance, (y - lastY) * distance)
        step:SetDuration(length)
        step:SetStartDelay((index - 1) * length)
        lastX, lastY = x, y
    end
end

-- Start and Finish --

local SLIDES = {
    slideleft = { -1, 0 },
    slideright = { 1, 0 },
    slidetop = { 0, 1 },
    slidebottom = { 0, -1 },
}

local CURVE_POINTS = 24

---@param phase 'Start'|'Finish'
---@return table<string, NorskenCore.AnimationPreset>
local function InOutPresets(phase)
    local into = phase == 'Start'
    -- An Alpha animation replaces the region's own alpha, so it runs to the resting one
    ---@param parts NorskenCore.AnimationFadeParts|NorskenCore.AnimationCurveParts
    ---@param slot NorskenCore.AnimationSlot
    ---@param rest number
    local function Fade(parts, slot, rest)
        if into then
            SetFade(parts.fade, slot.Alpha * rest, rest, slot)
        else
            SetFade(parts.fade, rest, slot.Alpha * rest, slot)
        end
    end

    ---@type table<string, NorskenCore.AnimationPreset>
    local presets = {
        fade = {
            defaults = { Duration = 0.25, Alpha = 0 },
            ---@param group AnimationGroup
            ---@return NorskenCore.AnimationFadeParts
            build = function(group) return { fade = Create(group, 'Alpha', 1)[1] } end,
            configure = Fade,
        },
    }

    for key, step in pairs(SLIDES) do
        presets[key] = {
            defaults = { Duration = 0.25, Distance = 50, Alpha = 0 },
            ---@param group AnimationGroup
            ---@return NorskenCore.AnimationSlideParts
            build = function(group)
                local moves = Create(group, 'Translation', into and 2 or 1)
                -- Same order, so the jump adds to the move instead of going first
                if into then
                    moves[2]:SetOrder(1)
                end
                return { moves = moves, fade = Create(group, 'Alpha', 1)[1] }
            end,
            ---@param parts NorskenCore.AnimationSlideParts
            ---@param slot NorskenCore.AnimationSlot
            ---@param rest number
            configure = function(parts, slot, rest)
                local x, y = step[1] * slot.Distance, step[2] * slot.Distance
                local moves = parts.moves
                if into then
                    -- Out of place at once, moving back in
                    moves[1]:SetOffset(x, y)
                    moves[1]:SetDuration(0)
                    moves[2]:SetOffset(-x, -y)
                    moves[2]:SetDuration(slot.Duration)
                    moves[2]:SetSmoothing(slot.Smoothing)
                else
                    moves[1]:SetOffset(x, y)
                    moves[1]:SetDuration(slot.Duration)
                    moves[1]:SetSmoothing(slot.Smoothing)
                end
                Fade(parts, slot, rest)
            end,
            ---@param p number
            ---@param slot NorskenCore.AnimationSlot
            ---@return number, number, number
            move = function(p, slot)
                local eased = Ease(slot.Smoothing, p)
                local away = into and 1 - eased or eased
                return step[1] * slot.Distance * away, step[2] * slot.Distance * away, Lerp(1, slot.Alpha, away)
            end,
        }
    end

    -- A Start grows or shrinks into full size, a Finish away from it
    for key, from in pairs({ grow = into and 0.1 or 2, shrink = into and 2 or 0.1 }) do
        presets[key] = {
            defaults = { Duration = 0.25, Scale = from, Alpha = 0 },
            scales = true,
            ---@param group AnimationGroup
            ---@return NorskenCore.AnimationScaleParts
            build = function(group)
                return { scale = Create(group, 'Scale', 1)[1], fade = Create(group, 'Alpha', 1)[1] }
            end,
            ---@param parts NorskenCore.AnimationScaleParts
            ---@param slot NorskenCore.AnimationSlot
            ---@param rest number
            configure = function(parts, slot, rest)
                local size = max(slot.Scale, SQUEEZED)
                local scale = parts.scale
                scale:SetScaleFrom(into and size or 1, into and size or 1)
                scale:SetScaleTo(into and 1 or size, into and 1 or size)
                scale:SetDuration(slot.Duration)
                scale:SetSmoothing(slot.Smoothing)
                Fade(parts, slot, rest)
            end,
            uniform = true,
            ---@param p number
            ---@param slot NorskenCore.AnimationSlot
            ---@return number, number, number
            size = function(p, slot)
                local size = max(slot.Scale, SQUEEZED)
                local eased = Ease(slot.Smoothing, p)
                local by = into and Lerp(size, 1, eased) or Lerp(1, size, eased)
                return by, by, into and Lerp(slot.Alpha, 1, eased) or Lerp(1, slot.Alpha, eased)
            end,
        }
    end

    for key, curve in pairs(CURVES) do
        presets[key] = {
            defaults = {
                Duration = key == 'bounce' and 1.5 or key == 'spiral' and 0.5 or 1,
                Distance = key == 'spiral' and 100 or 50,
                Alpha = 0,
            },
            ---@param group AnimationGroup
            ---@return NorskenCore.AnimationCurveParts
            build = function(group)
                local parts = BuildSteps(group, key == 'starshake' and STAR_SPOKES or CURVE_POINTS) ---@type NorskenCore.AnimationCurveParts
                parts.fade = Create(group, 'Alpha', 1)[1]
                return parts
            end,
            ---@param parts NorskenCore.AnimationCurveParts
            ---@param slot NorskenCore.AnimationSlot
            ---@param rest number
            configure = function(parts, slot, rest)
                SetSteps(parts, curve, not into, slot)
                Fade(parts, slot, rest)
            end,
            ---@param p number
            ---@param slot NorskenCore.AnimationSlot
            ---@return number, number, number
            move = function(p, slot)
                local x, y = curve(into and p or 1 - p)
                local eased = Ease(slot.Smoothing, p)
                local alpha = into and Lerp(slot.Alpha, 1, eased) or Lerp(1, slot.Alpha, eased)
                return x * slot.Distance, y * slot.Distance, alpha
            end,
        }
    end
    return presets
end

-- Main --

-- Two steps rather than BOUNCE, which flashes a bigger copy at the turnaround
---@param parts Scale[]
---@param slot NorskenCore.AnimationSlot
local function ConfigurePulse(parts, slot)
    local grow, shrink = parts[1], parts[2]
    grow:SetScale(slot.Scale, slot.Scale)
    shrink:SetScale(1 / slot.Scale, 1 / slot.Scale)
    for _, anim in ipairs(parts) do
        anim:SetDuration(slot.Duration / 2)
        anim:SetSmoothing(slot.Smoothing)
    end
end

---@param parts Alpha[]
---@param slot NorskenCore.AnimationSlot
---@param rest number
local function ConfigureFlash(parts, slot, rest)
    SetFade(parts[1], rest, slot.Alpha * rest, slot)
    SetFade(parts[2], slot.Alpha * rest, rest, slot)
    for _, anim in ipairs(parts) do
        anim:SetDuration(slot.Duration / 2)
    end
end

-- Slowing only at the edges, so a loop never stops in the middle
---@type { by: number, smoothing: SmoothingType }[]
local SHAKE_STEPS = {
    { by = 1, smoothing = 'OUT' },
    { by = -2, smoothing = 'IN_OUT' },
    { by = 1, smoothing = 'IN' },
}

---@param parts Translation[]
---@param slot NorskenCore.AnimationSlot
local function ConfigureShake(parts, slot)
    for index, anim in ipairs(parts) do
        local step = SHAKE_STEPS[index]
        anim:SetOffset(step.by * slot.Distance, 0)
        anim:SetDuration(slot.Duration * abs(step.by) / 4)
        anim:SetSmoothing(step.smoothing)
    end
end

---@param p number
---@param slot NorskenCore.AnimationSlot
---@return number, number, number
local function ShakeMove(p, slot)
    local at, from = 0, 0
    for _, step in ipairs(SHAKE_STEPS) do
        local length = abs(step.by) / 4
        if p < at + length then
            return (from + step.by * Ease(step.smoothing, (p - at) / length)) * slot.Distance, 0, 1
        end
        at, from = at + length, from + step.by
    end
    return 0, 0, 1
end

-- Up easing out, down easing in, so it lands like a ball
---@param parts Translation[]
---@param slot NorskenCore.AnimationSlot
local function ConfigureBounce(parts, slot)
    local up, down = parts[1], parts[2]
    up:SetOffset(0, slot.Distance)
    up:SetSmoothing('OUT')
    down:SetOffset(0, -slot.Distance)
    down:SetSmoothing('IN')
    for _, anim in ipairs(parts) do
        anim:SetDuration(slot.Duration / 2)
    end
end

---@param p number
---@param slot NorskenCore.AnimationSlot
---@return number, number, number
local function BounceMove(p, slot)
    if p < 0.5 then
        return 0, slot.Distance * Ease('OUT', p * 2), 1
    end
    return 0, slot.Distance * (1 - Ease('IN', p * 2 - 1)), 1
end

---@param p number
---@param slot NorskenCore.AnimationSlot
---@return number, number, number
local function SpiralMove(p, slot)
    local x, y = SpiralLoop(p)
    return x * slot.Distance, y * slot.Distance, 1
end

-- Not a turn, the width or height squeezes to nothing and back twice a loop
-- Steps compound like Pulse's, so each scales from where the last one left it
---@param wide boolean
---@return fun(parts: Scale[], slot: NorskenCore.AnimationSlot)
local function Squeeze(wide)
    return
    ---@param parts Scale[]
    ---@param slot NorskenCore.AnimationSlot
    function(parts, slot)
        for index, anim in ipairs(parts) do
            local by = index % 2 == 1 and SQUEEZED or 1 / SQUEEZED
            anim:SetScale(wide and by or 1, wide and 1 or by)
            anim:SetDuration(slot.Duration / 4)
            anim:SetSmoothing(slot.Smoothing)
        end
    end
end

-- Presets --

-- The loop runs long and wide, so it needs short steps to read as a curve
local LOOP_POINTS = 120

---@type table<NorskenCore.AnimationPhase, table<string, NorskenCore.AnimationPreset>>
local PRESETS = {
    Start = InOutPresets('Start'),
    Main = {
        flash = {
            defaults = { Duration = 0.5, Alpha = 0.5 },
            ---@param group AnimationGroup
            ---@return Alpha[]
            build = function(group) return Create(group, 'Alpha', 2) end,
            configure = ConfigureFlash,
        },
        bounce = {
            defaults = { Duration = 0.6, Distance = 6 },
            ---@param group AnimationGroup
            ---@return Translation[]
            build = function(group) return Create(group, 'Translation', 2) end,
            configure = ConfigureBounce,
            move = BounceMove,
        },
        flip = {
            defaults = { Duration = 1, Smoothing = 'NONE' },
            scales = true,
            ---@param group AnimationGroup
            ---@return Scale[]
            build = function(group) return Create(group, 'Scale', 4) end,
            configure = Squeeze(false),
            size = SqueezeSize(false),
        },
        pulse = {
            defaults = { Duration = 0.8, Scale = 1.25 },
            scales = true,
            ---@param group AnimationGroup
            ---@return Scale[]
            build = function(group) return Create(group, 'Scale', 2) end,
            configure = ConfigurePulse,
            uniform = true,
            size = PulseSize,
        },
        shake = {
            defaults = { Duration = 0.5, Distance = 10 },
            ---@param group AnimationGroup
            ---@return Translation[]
            build = function(group) return Create(group, 'Translation', 3) end,
            configure = ConfigureShake,
            move = ShakeMove,
        },
        spin = {
            defaults = { Duration = 1, Smoothing = 'NONE' },
            scales = true,
            ---@param group AnimationGroup
            ---@return Scale[]
            build = function(group) return Create(group, 'Scale', 4) end,
            configure = Squeeze(true),
            size = SqueezeSize(true),
        },
        spiral = {
            defaults = { Duration = 6, Distance = 100 },
            ---@param group AnimationGroup
            ---@return NorskenCore.AnimationStepParts
            build = function(group) return BuildSteps(group, LOOP_POINTS) end,
            ---@param parts NorskenCore.AnimationStepParts
            ---@param slot NorskenCore.AnimationSlot
            configure = function(parts, slot) SetSteps(parts, SpiralLoop, false, slot) end,
            move = SpiralMove,
        },
    },
    Finish = InOutPresets('Finish'),
}

---What picking a preset writes over a slot
---@param phase NorskenCore.AnimationPhase
---@param preset string
---@return NorskenCore.AnimationPresetDefaults?
function Core:GetAnimationPresetDefaults(phase, preset)
    local def = PRESETS[phase][preset]
    return def and def.defaults
end

---Whether a preset scales, which a text or an aura button can't take
---@param phase NorskenCore.AnimationPhase
---@param preset string
---@return boolean
function Core:AnimationPresetScales(phase, preset)
    local def = PRESETS[phase][preset]
    return def ~= nil and def.scales == true
end

---How a scaling preset sizes its region partway through, nil for one that doesn't scale
---@param phase NorskenCore.AnimationPhase
---@param preset string
---@return (fun(p: number, slot: NorskenCore.AnimationSlot): number, number, number)? size
---@return boolean uniform width and height move together, so a frame's scale can play it smoothly
function Core:GetAnimationSize(phase, preset)
    local def = PRESETS[phase][preset]
    if not def then
        return nil, false
    end
    return def.size, def.uniform == true
end

---How a moving preset places its region partway through, nil for one that doesn't move
---@param phase NorskenCore.AnimationPhase
---@param preset string
---@return (fun(p: number, slot: NorskenCore.AnimationSlot): number, number, number)?
function Core:GetAnimationMove(phase, preset)
    local def = PRESETS[phase][preset]
    return def and def.move
end

---The region's group for this phase and preset, set to the slot's values, nil for no preset
---Groups can't be destroyed, so a region keeps one per preset and reconfigures it
---@param region Region
---@param phase NorskenCore.AnimationPhase
---@param slot NorskenCore.AnimationSlot
---@param rest number? the region's own alpha, which fades run to, 1 by default
---@return AnimationGroup?
function Core:GetAnimationGroup(region, phase, slot, rest)
    local def = PRESETS[phase][slot.Preset]
    if not def then return end

    local cache = region._animations ---@type table<string, NorskenCore.AnimationEntry>?
    if not cache then
        cache = {}
        region._animations = cache
    end
    local key = phase .. slot.Preset
    local entry = cache[key]
    if not entry then
        local group = region:CreateAnimationGroup()
        if phase == 'Main' then
            group:SetLooping('REPEAT')
        end
        entry = { group = group, parts = def.build(group) }
        cache[key] = entry
    end
    def.configure(entry.parts, slot, rest or 1)
    return entry.group
end

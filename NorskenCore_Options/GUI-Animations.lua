---@class NorskenCore
local Core = _G.NorskenCore
---@class NorskenCore.GUIAnimations
local Animations = {}
Core.GUIAnimations = Animations
local L = Core.L
local ROW_HEIGHT = Core.Kaji.ROW_HEIGHT
local Apply = Core.Enum.Apply

local ipairs = ipairs
local pairs = pairs

local PHASES = Core.ANIMATION_PHASES
local PHASE_TITLES = { Start = L['Start'], Main = L['Main'], Finish = L['Finish'] }

local PRESET_LABELS = {
    Start = {
        none = L['None'],
        bounce = L['Bounce'],
        fade = L['Fade In'],
        shrink = L['Shrink'],
        grow = L['Grow'],
        slidebottom = L['Slide from Bottom'],
        slideleft = L['Slide from Left'],
        slideright = L['Slide from Right'],
        slidetop = L['Slide from Top'],
        spiral = L['Spiral'],
        starshake = L['Star Shake'],
    },
    Main = {
        none = L['None'],
        flash = L['Flash'],
        bounce = L['Bounce'],
        flip = L['Flip'],
        pulse = L['Pulse'],
        shake = L['Shake'],
        spin = L['Spin'],
        spiral = L['Spiral'],
    },
    Finish = {
        none = L['None'],
        bounce = L['Bounce'],
        fade = L['Fade Out'],
        shrink = L['Shrink'],
        grow = L['Grow'],
        slidebottom = L['Slide to Bottom'],
        slideleft = L['Slide to Left'],
        slideright = L['Slide to Right'],
        slidetop = L['Slide to Top'],
        spiral = L['Spiral'],
        starshake = L['Star Shake'],
    },
}

-- Curves and Main's bounce and shake pace themselves, so they take no easing
local UNEASED = {
    Start = { bounce = true, spiral = true, starshake = true },
    Main = { bounce = true, shake = true, spiral = true },
    Finish = { bounce = true, spiral = true, starshake = true },
}

local SMOOTHING_LABELS = { NONE = L['None'], IN = L['Ease In'], OUT = L['Ease Out'], IN_OUT = L['Ease In and Out'] }

-- The sliders a preset reads, the rest of the slot stays as it was
local KNOBS = {
    Alpha = { label = L['Opacity'], min = 0, max = 1, step = 0.05 },
    Scale = { label = L['Scale'], min = 0.1, max = 3, step = 0.05 },
    Distance = { label = L['Distance'], min = 1, max = 200, step = 1 },
}
local MOVE_IN_OUT = { 'Distance', 'Alpha' }
-- Displays on different presets show every slider, as a multi edit never hides one
local ALL_KNOBS = { 'Alpha', 'Scale', 'Distance' }
local IN_OUT_KNOBS = {
    fade = { 'Alpha' },
    grow = { 'Scale', 'Alpha' },
    shrink = { 'Scale', 'Alpha' },
    bounce = MOVE_IN_OUT,
    slidebottom = MOVE_IN_OUT,
    slideleft = MOVE_IN_OUT,
    slideright = MOVE_IN_OUT,
    slidetop = MOVE_IN_OUT,
    spiral = MOVE_IN_OUT,
    starshake = MOVE_IN_OUT,
}
local PRESET_KNOBS = {
    Start = IN_OUT_KNOBS,
    Main = {
        flash = { 'Alpha' },
        bounce = { 'Distance' },
        shake = { 'Distance' },
        spiral = { 'Distance' },
        pulse = { 'Scale' },
        spin = {},
        flip = {},
    },
    Finish = IN_OUT_KNOBS,
}

local PRESET_OPTIONS, UNSCALED_OPTIONS = {}, {}
for _, phase in ipairs(PHASES) do
    local all = Core.ANIMATION_PRESETS[phase]
    PRESET_OPTIONS[phase] = Core.ChoiceOptions(all, PRESET_LABELS[phase])
    -- Only the scaling presets run addon code each frame, the rest are the game's own
    for _, option in ipairs(PRESET_OPTIONS[phase]) do
        if Core:AnimationPresetScales(phase, option.value) then
            option.tooltip = L['Uses a custom animation, which costs more resources than a native Blizzard one. Use it wisely.']
        end
    end
    local unscaled = {}
    for _, preset in ipairs(all) do
        if not Core:AnimationPresetScales(phase, preset) then
            unscaled[#unscaled + 1] = preset
        end
    end
    UNSCALED_OPTIONS[phase] = Core.ChoiceOptions(unscaled, PRESET_LABELS[phase])
end
local SMOOTHING_OPTIONS = Core.ChoiceOptions(Core.ANIMATION_SMOOTHING, SMOOTHING_LABELS)

---@class NorskenCore.GUIAnimationConfig
---@field animation NorskenCore.AnimationSettings the first edited display's, whose values show
---@field set fun(path: string[], value: any, part: NorskenCore.Apply, more: boolean?)
---@field mixed fun(path: string[]): table?
---@field notices table<string, table>? a phase's notice, shown on its preset
---@field noScale boolean? only presets that don't scale, for a text or an aura

---A section per phase, its preset and the settings that preset reads
---@param card table
---@param config NorskenCore.GUIAnimationConfig
function Animations.Build(card, config)
    local Section = Core.GUIAuraLook.Section
    local set, mixed = config.set, config.mixed
    local notices = config.notices or {}
    local options = config.noScale and UNSCALED_OPTIONS or PRESET_OPTIONS

    for _, phase in ipairs(PHASES) do
        local slot = config.animation[phase]
        local preset = slot.Preset
        local mixedPreset = mixed({ phase, 'Preset' })
        -- A closed header still says which preset plays
        local summary = preset ~= 'none' and not mixedPreset and PRESET_LABELS[phase][preset] or nil
        if Section(card, 'animation:' .. phase, PHASE_TITLES[phase], { summary = summary }) then
            local presetRow = card:Row(ROW_HEIGHT)
            presetRow:Dropdown(L['Preset'], {
                width = 0.5,
                options = options[phase],
                value = preset,
                mixed = mixedPreset,
                notice = notices[phase],
                callback = function(value)
                    -- A preset brings its own defaults, written before the one apply
                    local defaults = Core:GetAnimationPresetDefaults(phase, value)
                    if defaults then
                        for key, default in pairs(defaults) do
                            set({ phase, key }, default, Apply.Animation, true)
                        end
                    end
                    set({ phase, 'Preset' }, value, Apply.Animation)
                    card:Rebuild()
                end,
            })

            if preset ~= 'none' or mixedPreset then
                presetRow:Slider(L['Duration'], {
                    width = 0.5,
                    min = 0.05,
                    max = 10,
                    step = 0.05,
                    value = slot.Duration,
                    mixed = mixed({ phase, 'Duration' }),
                    callback = function(value) set({ phase, 'Duration' }, value, Apply.Animation) end,
                    callbackOnRelease = true,
                })

                -- Easing first, then each slider the preset reads, two to a row
                local row = card:Row(ROW_HEIGHT)
                local placed = 0
                if mixedPreset or not UNEASED[phase][preset] then
                    row:Dropdown(L['Smoothing'], {
                        width = 0.5,
                        options = SMOOTHING_OPTIONS,
                        value = slot.Smoothing,
                        mixed = mixed({ phase, 'Smoothing' }),
                        callback = function(value) set({ phase, 'Smoothing' }, value, Apply.Animation) end,
                    })
                    placed = 1
                end
                for _, key in ipairs(mixedPreset and ALL_KNOBS or PRESET_KNOBS[phase][preset]) do
                    if placed == 2 then
                        row = card:Row(ROW_HEIGHT)
                        placed = 0
                    end
                    local knob = KNOBS[key]
                    row:Slider(knob.label, {
                        width = 0.5,
                        min = knob.min,
                        max = knob.max,
                        step = knob.step,
                        value = slot[key],
                        mixed = mixed({ phase, key }),
                        callback = function(value) set({ phase, key }, value, Apply.Animation) end,
                        callbackOnRelease = true,
                    })
                    placed = placed + 1
                end
            end
        end
    end
end

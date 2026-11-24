---@meta

-- The saved animations Core/Animations plays, shaped by ANIMATION_SLOT_TEMPLATE

---@class NorskenCore.AnimationSlot
---@field Preset string
---@field Duration number
---@field Smoothing SmoothingType
---@field Alpha number a share of the region's alpha, where a Start fades in from, a Finish out to, a Flash down to
---@field Scale number
---@field Distance number

---@class NorskenCore.AnimationSettings
---@field Start NorskenCore.AnimationSlot
---@field Main NorskenCore.AnimationSlot
---@field Finish NorskenCore.AnimationSlot

---@alias NorskenCore.AnimationPhase 'Start'|'Main'|'Finish'

-- What picking a preset writes over a slot, only the keys that preset reads
---@class NorskenCore.AnimationPresetDefaults
---@field Duration number?
---@field Smoothing SmoothingType?
---@field Alpha number?
---@field Scale number?
---@field Distance number?

---@class NorskenCore.AnimationPresetLists
---@field Start string[]
---@field Main string[]
---@field Finish string[]

-- A region's group for one phase and preset, in region.nuiAnimations
---@class NorskenCore.AnimationEntry
---@field group AnimationGroup
---@field parts NorskenCore.AnimationParts

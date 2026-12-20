---@class NorskenCore
local Core = select(2, ...)
---@class AuraTriggers : CallbackHandler.Target
local AuraTriggers = {}
Core.AuraTriggers = AuraTriggers
local AuraFilterCompiler = Core.AuraFilterCompiler
local L = Core.L

--[[
What an aura display matches, kept inline on the display. Every type compiles to the same branches
through AuraFilterCompiler:Compile, so a container never learns which type made them
]]

local CopyTable = CopyTable
local LibStub = LibStub
local ipairs = ipairs
local pairs = pairs
local type = type

local IsValidFilterString = AuraUtil.IsValidFilterString
local AuraFilters = AuraUtil.AuraFilters

AuraTriggers.Types = {
    SpellIDs = 'SpellIDs',
    Preset = 'Preset',
    AuraFilter = 'AuraFilter',
}

local Types = AuraTriggers.Types

-- Not a unit token, a display resolves it to the party's healer
AuraTriggers.HEALER_UNIT = 'healer'

Core:OnLanguageSet(function()
    AuraTriggers.UnitOptions = {
        { value = 'player', text = L['Player'] },
        { value = 'target', text = L['Target'] },
        { value = 'focus', text = L['Focus'] },
        { value = AuraTriggers.HEALER_UNIT, text = L['Healer'] },
    }
end)

---Whether a saved unit is one the options offer
---@param unit any
---@return boolean
function AuraTriggers:OffersUnit(unit)
    for _, option in ipairs(self.UnitOptions) do
        if option.value == unit then return true end
    end
    return false
end

local DEFAULTS = {
    Type = Types.AuraFilter,
    Unit = 'player',
    Base = AuraFilters.Harmful,
    Preset = '',
    branches = { {} },
}

---A fresh trigger, for a new display or a display that has none yet
---@param overrides NorskenCore.AuraTriggerOverrides? merged over the defaults
---@return NorskenCore.AuraTrigger trigger
function AuraTriggers:New(overrides)
    local trigger = CopyTable(DEFAULTS)

    if overrides then
        for key, value in pairs(overrides) do
            trigger[key] = value
        end
    end

    return trigger
end

---A trigger as the branches an aura container takes, one aura group each and never none
---@param trigger (NorskenCore.AuraTrigger|string)? a nil compiles to a bare HARMFUL
---@return NorskenCore.AuraCompiledBranch[] branches
function Core:GetTriggerBranches(trigger)
    -- PlayerAuras and its previews pass a bare filter string, a one-branch trigger
    if type(trigger) == 'string' then
        if not IsValidFilterString(trigger) then
            return AuraFilterCompiler:Compile(nil, AuraFilters.Harmful)
        end
        return AuraFilterCompiler:Compile({ { type = trigger } }, nil)
    end

    if type(trigger) ~= 'table' then
        return AuraFilterCompiler:Compile(nil, AuraFilters.Harmful)
    end

    if trigger.Type == Types.Preset then
        -- A preset ships its own per-branch types, so it needs no base of its own
        local branches = AuraTriggers:GetPresetBranches(trigger)
        if not branches then
            return AuraFilterCompiler:Compile(nil, AuraFilters.Harmful)
        end

        return AuraFilterCompiler:Compile(branches, nil)
    end

    if trigger.Type == Types.SpellIDs then
        local map = trigger.SpellIDs
        -- A spell list says which aura, never whose, so OnlyMine is the PLAYER token
        -- as a SpellIDs trigger has no branch of its own to put one on
        local tokens = trigger.OnlyMine and { [AuraFilters.Player] = true } or nil

        -- An old save without a list compiles as an empty one, which matches nothing
        if type(map) ~= 'table' then
            map = {}
        end

        return AuraFilterCompiler:Compile({ {
                tokens = tokens,
                candidates = {
                    includeSpellIDs = map,
                }
            } },
            trigger.Base
        )
    end

    return AuraFilterCompiler:Compile(trigger.branches, trigger.Base)
end

---How many branches GetTriggerBranches makes, without the new tables a compile makes
---@param trigger (NorskenCore.AuraTrigger|string)?
---@return number
function Core:CountTriggerBranches(trigger)
    local branches = type(trigger) == 'table' and trigger.branches
    if type(trigger) == 'table' and trigger.Type == Types.Preset then
        -- An edited preset only adds and removes spells, never branches
        local preset = Core.AuraFiltersPremade:Get(trigger.Preset)
        branches = preset and preset.branches
    end

    -- A spell list, a bare filter string or no branches at all compile to one
    if type(trigger) ~= 'table' or trigger.Type == Types.SpellIDs or type(branches) ~= 'table' or not branches[1] then
        return 1
    end

    -- Up to the first gap, as Compile walks them
    local count = 0
    for _ in ipairs(branches) do
        count = count + 1
    end
    return count
end

---A preset's branches with the trigger's added and switched-off spells applied
---@param trigger NorskenCore.AuraTrigger
---@return NorskenCore.AuraTriggerBranch[]? branches nil for an unknown preset
function AuraTriggers:GetPresetBranches(trigger)
    local preset = Core.AuraFiltersPremade:Get(trigger.Preset)
    if not preset then return nil end
    if not (preset.spells and (trigger.Added or trigger.Removed)) then
        return preset.branches
    end

    local branches = CopyTable(preset.branches)
    local map = branches[1].candidates[preset.spellField]
    if trigger.Added then
        for id, group in pairs(trigger.Added) do
            map[id] = group
        end
    end
    if trigger.Removed then
        for id in pairs(trigger.Removed) do
            map[id] = nil
        end
    end

    return branches
end

---Rewrite an old Spell IDs trigger as the one Aura Filter branch it always compiled to
---@param trigger NorskenCore.AuraTrigger
function AuraTriggers:ConvertSpellIDs(trigger)
    if trigger.Type ~= Types.SpellIDs then return end

    local ids = {}
    if trigger.SpellIDs then
        for id in pairs(trigger.SpellIDs) do
            ids[id] = 'OTHER'
        end
    end

    trigger.branches = { {
        tokens = trigger.OnlyMine and { [AuraFilters.Player] = true } or nil,
        candidates = {
            includeSpellIDs = ids,
        }
    }, }
    trigger.Type = Types.AuraFilter
    trigger.SpellIDs, trigger.OnlyMine = nil, nil
end

---Type and branches are written out so the AceDB Preset default can't revert it on load
---@param trigger NorskenCore.AuraTrigger
function AuraTriggers:ConvertPreset(trigger)
    if trigger.Type ~= Types.Preset then return end

    local converted = self:ToAuraFilter(trigger)
    trigger.Type, trigger.Base, trigger.branches = converted.Type, converted.Base, converted.branches
    trigger.Preset, trigger.Added, trigger.Removed = nil, nil, nil
end

---@param trigger NorskenCore.AuraTrigger
---@param presetKey string
function AuraTriggers:LoadPreset(trigger, presetKey)
    local loaded = self:ToAuraFilter({
        Type = Types.Preset,
        Preset = presetKey,
        Unit = trigger.Unit
    })
    trigger.Type, trigger.Base, trigger.branches = loaded.Type, loaded.Base, loaded.branches
end

---An editable preset's spell list stays linked to the shipped one rather than copied
---@param trigger NorskenCore.AuraTrigger
---@return NorskenCore.AuraTrigger trigger
function AuraTriggers:ToAuraFilter(trigger)
    self:ConvertSpellIDs(trigger)

    local branches
    if trigger.Type == Types.Preset then
        local preset = Core.AuraFiltersPremade:Get(trigger.Preset)
        branches = CopyTable(preset and preset.branches or { {} })
        if preset and preset.spells then
            branches[1].candidates[preset.spellField] = nil
            branches[1].shipped = {
                list = preset.key,
                field = preset.spellField,
                Added = trigger.Added and CopyTable(trigger.Added),
                Removed = trigger.Removed and CopyTable(trigger.Removed),
            }
        end
    else
        branches = CopyTable(trigger.branches or { {} })
    end

    local base = branches[1].type or trigger.Base or AuraFilters.Harmful
    -- Presets type each branch but the editor has one type for the trigger, so it moves up
    for _, branch in ipairs(branches) do
        if branch.type == base then
            branch.type = nil
        end
    end

    return self:New({
        Unit = trigger.Unit,
        Base = base,
        branches = branches
    })
end

---Every trigger's link to a shipped list, in trigger order
---@param trigger NorskenCore.AuraTrigger?
---@return NorskenCore.AuraShippedList[] shipped
function AuraTriggers:GetShippedLists(trigger)
    local lists = {}
    for _, branch in ipairs(trigger and trigger.branches or {}) do
        if branch.shipped then
            lists[#lists + 1] = branch.shipped
        end
    end
    return lists
end

-- Invalidated goes to every consumer, as one page can reach several live displays
-- (every unit frame sharing a unit config)
local callbacks = LibStub('CallbackHandler-1.0'):New(AuraTriggers)

---Tell every consumer a trigger changed, so live displays rebind
function AuraTriggers:Invalidate()
    callbacks:Fire('Invalidated')
end

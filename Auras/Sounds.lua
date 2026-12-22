---@class NorskenCore
local Core = select(2, ...)
local HEALER_UNIT = Core.AuraTriggers.HEALER_UNIT
local PartyHealer = Core.PartyHealer

--[[
# NewAuraSounds

Sounds the game plays itself as a spell's aura lands on a unit, stacks or goes, so no aura is read

## Example

local sounds = addon:NewAuraSounds()
sounds:Set(key, 'player', 347765, { Apply = { Sound = 'Alert', Channel = 'Master' }, Throttle = 0 })
sounds:Remove(key)
]]

local format = string.format
local wipe = table.wipe
local ipairs = ipairs
local Mixin = Mixin
local pairs = pairs
local next = next

local RemoveAuraSound = C_UnitAuras.RemoveAuraSound
local AddAuraSound = C_UnitAuras.AddAuraSound

local UnitAuraSoundTrigger = Enum.UnitAuraSoundTrigger

---@alias NorskenCore.AuraSoundEventKey 'Apply'|'Stack'|'Remove'

---@type { key: NorskenCore.AuraSoundEventKey, trigger: Enum.UnitAuraSoundTrigger }[]
local EVENTS = {
    { key = 'Apply', trigger = UnitAuraSoundTrigger.Added },
    { key = 'Stack', trigger = UnitAuraSoundTrigger.ApplicationsIncreased },
    { key = 'Remove', trigger = UnitAuraSoundTrigger.Removed },
}

local soundInfo = {} ---@type UnitAuraSoundInfo

---@class NorskenCore.AuraSoundEvent
---@field Sound string LSM name, 'None' for no sound
---@field Channel string

---@class NorskenCore.AuraSoundEntry
---@field Apply NorskenCore.AuraSoundEvent?
---@field Stack NorskenCore.AuraSoundEvent?
---@field Remove NorskenCore.AuraSoundEvent?
---@field Throttle number seconds between plays, 0 to 5

---@class NorskenCore.AuraSoundRecord
---@field unit string
---@field spellID number
---@field entry NorskenCore.AuraSoundEntry
---@field stamp string
---@field ids number[] what the game handed back for each registration
---@field token string? the unit it's registered on, the healer's token for the healer

---@class NorskenCore.AuraSounds
---@field _records table<any, NorskenCore.AuraSoundRecord>
---@field _dirty table<any, true> keys waiting to register
---@field _healerKeys table<any, true>
---@field _register fun()
local SoundsMixin = {}

-- Registrations --

-- What a registration is made from, so a Set that changes nothing is skipped
---@param unit string
---@param spellID number
---@param entry NorskenCore.AuraSoundEntry
---@return string
local function Stamp(unit, spellID, entry)
    local stamp = format('%s:%d:%s', unit, spellID, entry.Throttle)
    for _, event in ipairs(EVENTS) do
        local sound = entry[event.key]
        if sound then
            stamp = format('%s:%s=%s/%s', stamp, event.key, sound.Sound, sound.Channel)
        end
    end
    return stamp
end

---@param record NorskenCore.AuraSoundRecord
local function Unregister(record)
    for _, id in ipairs(record.ids) do
        RemoveAuraSound(id)
    end
    wipe(record.ids)
    record.token = nil
end

---@param record NorskenCore.AuraSoundRecord
local function Register(record)
    local unit = record.unit
    if unit == HEALER_UNIT then
        unit = Core:GetPartyHealer()
        if not unit then return end
    end

    local entry = record.entry
    local ids = record.ids
    soundInfo.unitToken = unit
    soundInfo.spellID = record.spellID
    soundInfo.throttleSeconds = entry.Throttle
    for _, event in ipairs(EVENTS) do
        local sound = entry[event.key]
        if sound and sound.Sound ~= 'None' then
            soundInfo.soundFileName = Core:ResolveMediaPath('sound', sound.Sound)
            soundInfo.outputChannel = sound.Channel
            local id = AddAuraSound(event.trigger, soundInfo)
            if id then
                ids[#ids + 1] = id
            end
        end
    end
    record.token = unit
end

-- Healer --

---@param sounds NorskenCore.AuraSounds
---@param unit string?
local function OnHealerChanged(sounds, _, unit)
    local records = sounds._records
    local dirty = sounds._dirty
    for key in pairs(sounds._healerKeys) do
        local record = records[key]
        if record.token ~= unit then
            Unregister(record)
            dirty[key] = true
        end
    end
    Core:RunWhenSafe(sounds._register)
end

-- Follows the roster only while a key is on the healer
---@param sounds NorskenCore.AuraSounds
---@param key any
---@param follow boolean
local function FollowHealer(sounds, key, follow)
    local healerKeys = sounds._healerKeys
    local listening = next(healerKeys) ~= nil
    healerKeys[key] = follow or nil
    local listen = next(healerKeys) ~= nil
    if listen == listening then return end

    if listen then
        PartyHealer.RegisterCallback(sounds, 'Changed', OnHealerChanged, sounds)
    else
        PartyHealer.UnregisterCallback(sounds, 'Changed')
    end
end

-- Sounds --

---What a key plays, removing what it played before at once
---@param key any the subscriber's own, one registration set per key
---@param unit string a unit token or AuraTriggers.HEALER_UNIT
---@param spellID number
---@param entry NorskenCore.AuraSoundEntry
function SoundsMixin:Set(key, unit, spellID, entry)
    local stamp = Stamp(unit, spellID, entry)
    local record = self._records[key]
    if record and record.stamp == stamp then return end

    if record then
        Unregister(record)
    else
        record = { ids = {} }
        self._records[key] = record
    end
    record.unit = unit
    record.spellID = spellID
    record.entry = entry
    record.stamp = stamp
    FollowHealer(self, key, unit == HEALER_UNIT)
    self._dirty[key] = true
    Core:RunWhenSafe(self._register)
end

---@param key any
function SoundsMixin:Remove(key)
    local record = self._records[key]
    if not record then return end

    Unregister(record)
    self._records[key] = nil
    self._dirty[key] = nil
    FollowHealer(self, key, false)
end

function SoundsMixin:Clear()
    for key in pairs(self._records) do
        self:Remove(key)
    end
end

---Sounds the game plays on an aura's changes, kept by the subscriber's own keys
---@return NorskenCore.AuraSounds
function Core:NewAuraSounds()
    local sounds = Mixin({ _records = {}, _dirty = {}, _healerKeys = {} }, SoundsMixin)
    local records = sounds._records
    local dirty = sounds._dirty

    -- AddAuraSound is restricted, so adds wait for combat to end and removes don't
    sounds._register = function()
        for key in pairs(dirty) do
            Register(records[key])
        end
        wipe(dirty)
    end
    return sounds
end

-- Exports --

-- An entry's events in the order the options list them
Core.AURA_SOUND_EVENTS = EVENTS

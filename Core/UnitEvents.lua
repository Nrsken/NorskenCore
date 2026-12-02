---@class NorskenCore
local Core = select(2, ...)

--[[
# Unit events

Unit events by owner, as AceEvent does game events. Every unit token has its own frame, as a frame keeps one
unit filter per event, and an event is registered on it while anything wants it

## Example

local Module = NRSKNUI:NewModule('FocusCastbar', 'AceEvent-3.0', 'NorskenUnitEvents')
Module:RegisterUnitEvent('UNIT_SPELLCAST_START', 'focus', 'OnCastStart')
]]

local securecallfunction = securecallfunction
local CreateFrame = CreateFrame
local format = string.format
local tostring = tostring
local LibStub = LibStub
local ipairs = ipairs
local error = error
local pairs = pairs
local next = next
local type = type

local IsEventValid = C_EventUtils.IsEventValid

---@alias NorskenUnitEventHandler string|fun(event: string, unit: string, ...: any)

---@class NorskenUnitEvents
local UnitEvents = LibStub:NewLibrary('NorskenUnitEvents', 1)
local AceEvent = LibStub('AceEvent-3.0')

local MIXINS = { 'RegisterUnitEvent', 'UnregisterUnitEvent', 'UnregisterAllUnitEvents' }

-- handlers[unit][event][owner] is the owner's handler, a method name or a function
local handlers = {} ---@type table<string, table<string, table<table, NorskenUnitEventHandler>>>
local frames = {} ---@type table<string, Frame>
local frameUnits = {} ---@type table<Frame, string>

-- What registers mid dispatch waits for its end, as adding a key during pairs is undefined
local queued ---@type table<string, table<string, table<table, NorskenUnitEventHandler>>>?
local depth = 0

---@param unit string
---@param event string
---@return table<table, NorskenUnitEventHandler>
local function OwnersOf(unit, event)
    local events = handlers[unit]
    local owners = events[event]
    if not owners then
        owners = {}
        events[event] = owners
    end
    return owners
end

---@param owner table
---@param unit string
---@param event string
---@param handler NorskenUnitEventHandler
local function Store(owner, unit, event, handler)
    local owners = OwnersOf(unit, event)
    if not next(owners) then
        frames[unit]:RegisterUnitEvent(event, unit)
    end
    owners[owner] = handler
end

---@param owner table
---@param unit string
---@param event string
local function Remove(owner, unit, event)
    local owners = handlers[unit][event]
    if owners and owners[owner] then
        owners[owner] = nil
        if not next(owners) then
            frames[unit]:UnregisterEvent(event)
        end
    end

    local waiting = queued and queued[unit] and queued[unit][event]
    if waiting then
        waiting[owner] = nil
    end
end

local function FlushQueue()
    local pending = queued
    queued = nil
    for unit, events in pairs(pending) do
        for event, owners in pairs(events) do
            for owner, handler in pairs(owners) do
                Store(owner, unit, event, handler)
            end
        end
    end
end

local function OnEvent(frame, event, ...)
    depth = depth + 1
    for owner, handler in pairs(handlers[frameUnits[frame]][event]) do
        if type(handler) == 'string' then
            securecallfunction(owner[handler], owner, event, ...)
        else
            securecallfunction(handler, event, ...)
        end
    end
    depth = depth - 1

    if depth == 0 and queued then
        FlushQueue()
    end
end

---@param unit string
local function CreateUnitFrame(unit)
    local frame = CreateFrame('Frame')
    frame:SetScript('OnEvent', OnEvent)
    frames[unit] = frame
    frameUnits[frame] = unit
    handlers[unit] = {}
end

-- Registering --

---Call handler for event on this unit only, without one the method named after it
---@param event string
---@param unit string
---@param handler? NorskenUnitEventHandler
function UnitEvents:RegisterUnitEvent(event, unit, handler)
    handler = handler or event
    if type(event) ~= 'string' or not IsEventValid(event) then
        error(format('RegisterUnitEvent: %s is not a game event', tostring(event)), 2)
    elseif not Core:IsValidUnitToken(unit) then
        error(format('RegisterUnitEvent: %s is not a unit token', tostring(unit)), 2)
    elseif type(handler) == 'string' and type(self[handler]) ~= 'function' then
        error(format('RegisterUnitEvent: the owner has no method %s', handler), 2)
    end

    if not frames[unit] then
        CreateUnitFrame(unit)
    end

    if depth == 0 or OwnersOf(unit, event)[self] then
        Store(self, unit, event, handler)
        return
    end

    queued = queued or {}
    queued[unit] = queued[unit] or {}
    queued[unit][event] = queued[unit][event] or {}
    queued[unit][event][self] = handler
end

---@param event string
---@param unit string
function UnitEvents:UnregisterUnitEvent(event, unit)
    if not frames[unit] then return end

    Remove(self, unit, event)
end

function UnitEvents:UnregisterAllUnitEvents()
    for unit, events in pairs(handlers) do
        for event in pairs(events) do
            Remove(self, unit, event)
        end
    end
end

-- Embedding --

---@param target table
---@return table target
function UnitEvents:Embed(target)
    for _, name in ipairs(MIXINS) do
        target[name] = self[name]
    end
    return target
end

-- AceAddon runs this when a module listing the library is disabled
---@param target table
function UnitEvents:OnEmbedDisable(target)
    target:UnregisterAllUnitEvents()
end

---Game events and unit events on a table that isn't a module, which lists both in NewModule
---@param target table
---@return NorskenCore.EventOwner target
function Core:EmbedEvents(target)
    AceEvent:Embed(target)
    UnitEvents:Embed(target)
    return target
end

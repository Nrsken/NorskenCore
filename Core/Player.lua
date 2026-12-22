---@class NorskenCore
local Core = select(2, ...)

local GetSpecializationInfoForClassID = GetSpecializationInfoForClassID
local GetNormalizedRealmName = GetNormalizedRealmName
local GetNumSubgroupMembers = GetNumSubgroupMembers
local GetNumGroupMembers = GetNumGroupMembers
local GetNumClasses = GetNumClasses
local GetRealmName = GetRealmName
local UnitFullName = UnitFullName
local UnitClass = UnitClass
local UnitLevel = UnitLevel
local IsInRaid = IsInRaid
local UnitGUID = UnitGUID
local UnitRace = UnitRace
local LibStub = LibStub
local ipairs = ipairs
local select = select

local GetNumSpecializationsForClassID = C_SpecializationInfo.GetNumSpecializationsForClassID
local GetClassInfo = C_CreatureInfo.GetClassInfo

Core.MyClassLocale, Core.MyClass, Core.MyClassID = UnitClass('player')
Core.MyRaceLocale, Core.MyRace, Core.MyRaceID = UnitRace('player')
Core.MyName, Core.MyRealm = UnitFullName('player')
-- The player always has one, but the stub returns string?
Core.MyGUID = UnitGUID('player') --[[@as string]]

Core.MySpec = {
    id = nil,
    role = nil,
    position = nil,
    talents = nil,
}

local function UpdateSpec()
    local spec = Core.MySpec
    ---@diagnostic disable-next-line: field-type-mismatch
    spec.id, spec.role, spec.position, spec.talents = Core.Libs.LS.MySpecialization()
    Core.Ace:SendMessage('NRSKNUI_SPEC_UPDATED')
end

-- Core enables first, so an addon's own OnEnable can read the spec
function Core.Ace:OnEnable()
    UpdateSpec()
    Core:GetCharacters()[Core.MyGUID] = {
        name = Core.MyName,
        realm = GetRealmName(),
        classFile = Core.MyClass,
        level = UnitLevel('player'),
    }
    -- Every addon that needs Core has loaded by now
    Core:CheckAddonVersions()
end

Core.Libs.LS.RegisterPlayerSpecChange(Core, UpdateSpec)

local events = Core:EmbedEvents({})

-- Whispers need it, proven to read right only once in the world
events:RegisterEvent('PLAYER_ENTERING_WORLD', function()
    events:UnregisterEvent('PLAYER_ENTERING_WORLD')
    Core:GetCharacters()[Core.MyGUID].realmKey = GetNormalizedRealmName()
end)

events:RegisterEvent('PLAYER_LEVEL_UP', function(_, level)
    Core:GetCharacters()[Core.MyGUID].level = level
end)

---The group's unit tokens, a raid's include the player and a party's don't
---@return fun(): string? iterator
function Core:IterateGroupUnits()
    local inRaid = IsInRaid()
    local prefix = inRaid and 'raid' or 'party'
    local count = inRaid and GetNumGroupMembers() or GetNumGroupMembers() - 1
    local index = 0
    return function()
        index = index + 1
        if index > count then return nil end

        return prefix .. index
    end
end

---The party's healer, never the player, so in a raid only from the player's own subgroup
---@return string? unit the first party token whose role is HEALER
function Core:GetPartyHealer()
    for i = 1, GetNumSubgroupMembers() do
        local unit = 'party' .. i
        if Core:GetSafeRole(unit) == 'HEALER' then
            return unit
        end
    end
    return nil
end

local HEALER_EVENTS = { 'GROUP_ROSTER_UPDATE', 'PLAYER_ROLES_ASSIGNED' }

---Changed(unit) on every roster change while someone listens, nil without a healer
---@class NorskenCore.PartyHealer : CallbackHandler.Target
Core.PartyHealer = {}

local healerCallbacks = LibStub('CallbackHandler-1.0'):New(Core.PartyHealer)
local healerEvents = Core:EmbedEvents({})

-- Every roster change fires, as the same token can hold someone else
local function FireHealerChanged()
    healerCallbacks:Fire('Changed', Core:GetPartyHealer())
end

function healerCallbacks.OnUsed()
    for _, event in ipairs(HEALER_EVENTS) do
        healerEvents:RegisterEvent(event, FireHealerChanged)
    end
end

function healerCallbacks.OnUnused()
    healerEvents:UnregisterAllEvents()
end

---@alias NorskenCore.ClassFile 'WARRIOR'|'HUNTER'|'ROGUE'|'MAGE'|'PRIEST'|'WARLOCK'|'DRUID'|'SHAMAN'|'PALADIN'|'DEATHKNIGHT'|'MONK'|'DEMONHUNTER'|'EVOKER'

---Whether a class is in the group, the player included and solo too
---@param classFilenameToCheck NorskenCore.ClassFile
---@return boolean
function Core:IsClassInGroup(classFilenameToCheck)
    -- A party's units leave the player out, so the player is checked first
    if Core.MyClass == classFilenameToCheck then return true end

    for unit in Core:IterateGroupUnits() do
        local classFilename = select(2, UnitClass(unit))
        ---@diagnostic disable-next-line: secret-comparison
        if classFilename == classFilenameToCheck then
            return true
        end
    end
    return false
end

---@class NorskenCore.ClassSpecs
---@field id number
---@field file NorskenCore.ClassFile
---@field name string
---@field specs { id: number, name: string, icon: number, role: string }[]

local classSpecs ---@type NorskenCore.ClassSpecs[]?

---Every class with its specs in class ID order, one shared list that no caller changes
---@return NorskenCore.ClassSpecs[]
function Core:GetClassSpecs()
    if classSpecs then
        return classSpecs
    end

    classSpecs = {}
    for classID = 1, GetNumClasses() do
        local info = GetClassInfo(classID)
        if info then
            local entry = { id = classID, file = info.classFile, name = info.className, specs = {} }
            for index = 1, GetNumSpecializationsForClassID(classID) do
                local specID, name, _, icon, role = GetSpecializationInfoForClassID(classID, index)
                if specID then
                    entry.specs[#entry.specs + 1] = { id = specID, name = name, icon = icon, role = role }
                end
            end
            classSpecs[#classSpecs + 1] = entry
        end
    end
    return classSpecs
end

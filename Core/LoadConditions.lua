---@class NorskenCore
local Core = select(2, ...)
local OPERATORS = Core.OPERATORS

local GetNumGroupMembers = GetNumGroupMembers
local UnitIsDeadOrGhost = UnitIsDeadOrGhost
local UnitHasVehicleUI = UnitHasVehicleUI
local GetInstanceInfo = GetInstanceInfo
local IsPlayerMoving = IsPlayerMoving
local GetServerTime = GetServerTime
local UnitInVehicle = UnitInVehicle
local IsInInstance = IsInInstance
local UnitExists = UnitExists
local UnitIsDead = UnitIsDead
local UnitOnTaxi = UnitOnTaxi
local IsInGroup = IsInGroup
local IsMounted = IsMounted
local IsResting = IsResting
local UnitIsPVP = UnitIsPVP
local UnitLevel = UnitLevel
local IsInRaid = IsInRaid
local tonumber = tonumber
local tostring = tostring
local UnitRace = UnitRace
local LibStub = LibStub
local wipe = table.wipe
local ipairs = ipairs
local select = select
local max = math.max
local min = math.min
local pairs = pairs
local next = next
local type = type

local GetAllSelectedPvpTalentIDs = C_SpecializationInfo.GetAllSelectedPvpTalentIDs
local IsEncounterInProgress = C_InstanceEncounter.IsEncounterInProgress
local IsSpellKnownOrInSpellBook = C_SpellBook.IsSpellKnownOrInSpellBook
local HasOverrideActionBar = C_ActionBar.HasOverrideActionBar
local HasVehicleActionBar = C_ActionBar.HasVehicleActionBar
local GetActiveConfigID = C_ClassTalents.GetActiveConfigID
local GetMapChildrenInfo = C_Map.GetMapChildrenInfo
local GetGlidingInfo = C_PlayerInfo.GetGlidingInfo
local GetBestMapForUnit = C_Map.GetBestMapForUnit
local GetSubTreeInfo = C_Traits.GetSubTreeInfo
local IsInPetBattle = C_PetBattles.IsInBattle
local IsWarModeActive = C_PvP.IsWarModeActive
local GetConfigInfo = C_Traits.GetConfigInfo
local GetEntryInfo = C_Traits.GetEntryInfo
local GetTreeNodes = C_Traits.GetTreeNodes
local GetMapGroupID = C_Map.GetMapGroupID
local GetNodeInfo = C_Traits.GetNodeInfo
local NewTimer = C_Timer.NewTimer
local After = C_Timer.After

local PET_SPELLS = Enum.SpellBookSpellBank.Pet
local TIERED_NODE = Enum.TraitNodeType.Tiered

---@class NorskenCore.LoadConditions : CallbackHandler.Target
local LoadConditions = {}

-- Changed(playerChanged) when load may have changed
-- StateChanged on every state change, the triggerOnly ones too
local callbacks = LibStub('CallbackHandler-1.0'):New(LoadConditions)
local events = Core:EmbedEvents({})
local listening = false
local OnEvent

-- Events one condition needs register once a load table asks for them
local watchedSets = {}

-- Taken talent entryIDs and selected PvP talent IDs, each read again once marked dirty
local takenTalents = {}
local talentsDirty = true
local selectedPvp = {}
local pvpDirty = true

-- Each state's last read, so an event that flips nothing fires nothing
local STATE_READS = {} ---@type table<string, fun(): boolean?> filled from STATES
local lastStates = {} ---@type table<string, boolean>
local flipped = {} ---@type table<string, true> reused, no listener keeps it

---@param types table
---@return boolean
local function HasAnyEnabled(types)
    for _, enabled in pairs(types) do
        if enabled then return true end
    end
    return false
end

---@param wanted table<string, true|string> each event to true or the unit it's registered for
local function Watch(wanted)
    if not listening or watchedSets[wanted] then return end

    watchedSets[wanted] = true
    for event, unit in pairs(wanted) do
        if unit == true then
            events:RegisterEvent(event, OnEvent)
        else
            events:RegisterUnitEvent(event, unit, OnEvent)
        end
    end
end

-- A comparison with no number typed yet holds no limit
---@param compare { Enabled: boolean, Operator: string, Count: number? }
---@param value number
---@return boolean
local function MeetsCompare(compare, value)
    if not compare.Enabled or not compare.Count then return true end
    return OPERATORS[compare.Operator](value, compare.Count)
end

local function RebuildTalents()
    talentsDirty = false
    wipe(takenTalents)

    local configID = GetActiveConfigID()
    local config = configID and GetConfigInfo(configID)
    if not config then return end

    for _, treeID in ipairs(config.treeIDs) do
        for _, nodeID in ipairs(GetTreeNodes(treeID)) do
            local node = GetNodeInfo(configID, nodeID)
            if node and node.ID ~= 0 then
                local heroInactive = node.subTreeID and not GetSubTreeInfo(configID, node.subTreeID).isActive
                -- An Apex node is one entry per tier, its ranks fill them in order
                local tierRanks = node.type == TIERED_NODE and node.currentRank or nil
                for _, entryID in ipairs(node.entryIDs) do
                    local rank = node.activeRank
                    if tierRanks then
                        rank = min(tierRanks, GetEntryInfo(configID, entryID).maxRanks)
                        tierRanks = tierRanks - rank
                    elseif node.activeEntry then
                        rank = node.activeEntry.entryID == entryID and node.activeEntry.rank or 0
                    end
                    if rank > 0 and not heroInactive then
                        takenTalents[entryID] = true
                    end
                end
            end
        end
    end
end

local function RebuildPvp()
    pvpDirty = false
    wipe(selectedPvp)
    for _, talentID in ipairs(GetAllSelectedPvpTalentIDs()) do
        selectedPvp[talentID] = true
    end
end

---@param changed table<string, true>? the states that changed, nil for anything
local function FireStateCallbacks(changed)
    callbacks:Fire('StateChanged', changed)
end

-- Which of these states read differently than last time, nil when none did
---@param keys table<string, true>
---@return table<string, true>?
local function FlippedStates(keys)
    wipe(flipped)
    local any = false
    for key in pairs(keys) do
        local value = STATE_READS[key]() == true
        if value ~= lastStates[key] then
            lastStates[key] = value
            flipped[key] = true
            any = true
        end
    end
    return any and flipped or nil
end

-- Instance --

local function CheckInstance(config)
    if not config.Types then return true end
    if not HasAnyEnabled(config.Types) then return true end

    local _, instanceType = IsInInstance()
    if not config.Types[instanceType] then return false end

    return true
end

-- Difficulty --

-- Any picked difficultyID, none picked means any
-- Starting a key turns the dungeon's difficulty into Mythic Keystone without a zone change
local DIFFICULTY_EVENTS = {
    PLAYER_DIFFICULTY_CHANGED = true,
    CHALLENGE_MODE_START = true,
    CHALLENGE_MODE_COMPLETED = true
}

local function CheckDifficulty(config)
    if not config.Types or not HasAnyEnabled(config.Types) then return true end

    Watch(DIFFICULTY_EVENTS)
    local difficultyID = select(3, GetInstanceInfo())
    return config.Types[difficultyID] == true
end

-- Group --

local function CheckGroup(config)
    -- Solo reads 0 members, a player alone counts as a group of one
    if config.Size and not MeetsCompare(config.Size, max(GetNumGroupMembers(), 1)) then return false end
    if not config.Types or not HasAnyEnabled(config.Types) then return true end

    local inGroup = IsInGroup()
    local inRaid = IsInRaid()

    local groupType
    if not inGroup then
        groupType = 'solo'
    elseif inRaid then
        groupType = 'raid'
    else
        groupType = 'party'
    end

    if not config.Types[groupType] then return false end

    return true
end

-- Level --

local LEVEL_EVENTS = {
    PLAYER_LEVEL_CHANGED = true,
}

local function CheckLevel(config)
    if not config.Enabled then return true end

    Watch(LEVEL_EVENTS)
    return MeetsCompare(config, UnitLevel('player'))
end

-- Encounter --

-- Seconds, longer than a boss pull lasts
local MAX_PULL_LENGTH = 1200
local encounterID ---@type number?

-- Comma separated encounter IDs and - to leave one out
local encounterSets = {} ---@type table<string, table> parsed per IDs string

---@param text string
---@return table
local function ParseEncounters(text)
    local encounters = { include = {}, exclude = {} }
    for negate, id in text:gmatch('(%-?)(%d+)') do
        if negate == '-' then
            encounters.exclude[tonumber(id)] = true
        else
            encounters.include[tonumber(id)] = true
            encounters.hasInclude = true
        end
    end
    return encounters
end

local function CheckEncounter(config)
    local text = config.IDs
    if not text or text == '' then return true end

    local encounters = encounterSets[text]
    if not encounters then
        encounters = ParseEncounters(text)
        encounterSets[text] = encounters
    end

    if encounterID and encounters.exclude[encounterID] then return false end
    return not encounters.hasInclude or (encounterID ~= nil and encounters.include[encounterID] == true)
end

-- Kept per character, as a reload mid pull gets no ENCOUNTER_START again
---@param id number?
local function SetEncounter(id)
    encounterID = id
    local saved = Core:GetCharacterSettings()
    saved.EncounterID = id
    saved.EncounterInstanceID = id and select(8, GetInstanceInfo()) or nil
    saved.EncounterStart = id and GetServerTime() or nil
end

-- A pull saved too long ago is one a logout cut short, not this one
local function RestoreEncounter()
    local saved = Core:GetCharacterSettings()
    if saved.EncounterInstanceID ~= select(8, GetInstanceInfo()) or not saved.EncounterStart then return end
    if GetServerTime() - saved.EncounterStart > MAX_PULL_LENGTH then return end

    encounterID = saved.EncounterID
end

-- Role --

local function CheckRole(config)
    if not config.Types then return true end
    if not HasAnyEnabled(config.Types) then return true end
    if not Core.MySpec.role then return true end

    if not config.Types[Core.MySpec.role] then return false end

    return true
end

-- Position --

local function CheckPosition(config)
    if not config.Types then return true end
    if not HasAnyEnabled(config.Types) then return true end
    if not Core.MySpec.position then return true end

    if not config.Types[Core.MySpec.position] then return false end

    return true
end

-- Zone --

-- Comma separated uiMapIDs and - to leave one out
-- A g prefix is a map group, c a map and its children, i an instance
local zoneSets = {} ---@type table<string, table> parsed per MapIDs string

---@param text string
---@return table
local function ParseZones(text)
    local zones = {
        include = { maps = {}, groups = {}, instances = {} },
        exclude = { maps = {}, groups = {}, instances = {} },
    }
    for negate, prefix, id in text:gmatch('(%-?)(%a?)(%d+)') do
        id = tonumber(id)
        prefix = prefix:lower()
        local sets = negate == '-' and zones.exclude or zones.include
        if prefix == 'g' then
            sets.groups[id] = true
        elseif prefix == 'i' then
            sets.instances[id] = true
        elseif prefix == '' or prefix == 'c' then
            sets.maps[id] = true
            if prefix == 'c' then
                for _, child in ipairs(GetMapChildrenInfo(id, nil, true)) do
                    sets.maps[child.mapID] = true
                end
            end
        end
        if negate ~= '-' and (prefix == '' or prefix == 'c' or prefix == 'g' or prefix == 'i') then
            zones.hasInclude = true
        end
    end
    return zones
end

---@param sets table
---@param mapID number?
---@param groupID number?
---@param instanceID number?
---@return boolean
local function InZones(sets, mapID, groupID, instanceID)
    return (mapID and sets.maps[mapID]) or (groupID and sets.groups[groupID]) or (instanceID and sets.instances[instanceID]) or false
end

local function CheckZone(config)
    local text = config.MapIDs
    if not text then return true end

    local zones = zoneSets[text]
    if not zones then
        zones = ParseZones(text)
        zoneSets[text] = zones
    end

    local mapID = GetBestMapForUnit('player')
    local groupID = mapID and GetMapGroupID(mapID)
    local instanceID = select(8, GetInstanceInfo())
    if InZones(zones.exclude, mapID, groupID, instanceID) then return false end
    return not zones.hasInclude or InZones(zones.include, mapID, groupID, instanceID)
end

-- Spec --

-- Any picked specID, none picked means any spec
local function CheckSpec(config)
    if not config.Types or not HasAnyEnabled(config.Types) then return true end

    local specID = Core.MySpec.id
    return specID ~= nil and config.Types[specID] == true
end

-- Talent --

---@param types table<number, boolean> the Spec condition's picks
---@return number? specID the one spec picked, which talents need
local function SingleSpec(types)
    local single
    for specID, enabled in pairs(types) do
        if enabled then
            if single then return nil end
            single = specID
        end
    end
    return single
end

-- Per spec, only with exactly one spec picked and active
-- True means must have, false must not
local function CheckTalent(config, conditions)
    local specConfig = conditions.Spec
    local spec = specConfig and specConfig.Types and SingleSpec(specConfig.Types)
    if not spec or spec ~= Core.MySpec.id then return true end

    local entries = config.Specs and config.Specs[spec]
    if entries and next(entries) ~= nil then
        if talentsDirty then
            RebuildTalents()
        end
        for entryID, wanted in pairs(entries) do
            if (takenTalents[entryID] == true) ~= wanted then return false end
        end
    end

    -- Picked in one of the three slots, War Mode or not
    local pvp = config.PvP and config.PvP[spec]
    if pvp and next(pvp) ~= nil then
        if pvpDirty then
            RebuildPvp()
        end
        for talentID, wanted in pairs(pvp) do
            if (selectedPvp[talentID] == true) ~= wanted then return false end
        end
    end
    return true
end

-- Race --

-- Any picked race by UnitRace's file name, none picked means any race
local function CheckRace(config)
    if not config.Types or not HasAnyEnabled(config.Types) then return true end

    local _, race = UnitRace('player')
    return config.Types[race] == true
end

-- Spells --

-- The player's or the pet's spellbook, overrides included
-- Answers are kept so an event can tell what changed
local knownSpells = {} ---@type table<number, boolean>
local SPELL_EVENTS = { SPELLS_CHANGED = true, UNIT_PET = 'player' }

---@param spellID number
---@return boolean
local function ReadKnown(spellID)
    return IsSpellKnownOrInSpellBook(spellID) or IsSpellKnownOrInSpellBook(spellID, PET_SPELLS)
end

---@param spellID number
---@return boolean
local function IsKnown(spellID)
    Watch(SPELL_EVENTS)
    local known = ReadKnown(spellID)
    knownSpells[spellID] = known
    return known
end

---@return boolean changed
local function SpellsChanged()
    local changed = false
    for spellID, known in pairs(knownSpells) do
        if ReadKnown(spellID) ~= known then
            changed = true
        end
    end
    return changed
end

-- Comma separated spell IDs, parsed once per text
local spellLists = {} ---@type table<string, number[]>

---@param text string
---@return number[]
local function ParseSpells(text)
    local spells = spellLists[text]
    if not spells then
        spells = {}
        for id in text:gmatch('%d+') do
            spells[#spells + 1] = tonumber(id)
        end
        spellLists[text] = spells
    end
    return spells
end

---@param text string
---@return boolean
local function KnowsAny(text)
    for _, spellID in ipairs(ParseSpells(text)) do
        if IsKnown(spellID) then return true end
    end
    return false
end

local function CheckSpells(config)
    if config.Known and not KnowsAny(config.Known) then return false end
    if config.NotKnown and KnowsAny(config.NotKnown) then return false end
    return true
end

local SPELL_KEYS = { 'Known', 'NotKnown' }

-- Spell Known held one spell ID as a number until it took a list (2026-12)
---@param block table
local function SpellsToText(block)
    local spells = block.Spells
    -- A save only holds the categories someone changed
    if not spells then return end

    for _, key in ipairs(SPELL_KEYS) do
        local value = spells[key]
        if type(value) == 'number' then
            spells[key] = tostring(value)
        elseif type(value) ~= 'string' then
            spells[key] = nil
        end
    end
end

-- State --

-- A demon swap leaves no pet for up to a third of a second
-- So a lost pet only counts for Has Pet once it stays gone
local PET_GRACE = 0.5
local PET_CHANGED = { HasPet = true }
local hasPet = false
local petTimer ---@type FunctionContainer?

-- UnitOnTaxi flips with the player's flags, a frame or more after the control events
local TAXI_EVENTS = { UNIT_FLAGS = 'player' }

local function PetIsOut()
    return UnitExists('pet') and not UnitIsDead('pet')
end

local function SettlePet()
    petTimer = nil
    hasPet = PetIsOut()
    local changed = FlippedStates(PET_CHANGED)
    if changed then
        FireStateCallbacks(changed)
    end
end

local function HasPet()
    if PetIsOut() then
        hasPet = true
        if petTimer then
            petTimer:Cancel()
            petTimer = nil
        end
    elseif hasPet and not petTimer then
        petTimer = NewTimer(PET_GRACE, SettlePet)
    end
    return hasPet
end

-- True means must be, false must not be, unset leaves it out
-- Load and the Conditions trigger list these in order
local STATES = {
    { key = 'Always',      label = 'Always Active', read = function() return true end,              triggerOnly = true },
    { key = 'InCombat',    label = 'In Combat',     read = function() return Core:InCombat() end },
    { key = 'InEncounter', label = 'In Encounter',  read = function() return Core:InEncounter() end },
    {
        key = 'Alive',
        label = 'Alive',
        read = function() return not UnitIsDeadOrGhost('player') end,
        events = { PLAYER_DEAD = true, PLAYER_ALIVE = true, PLAYER_UNGHOST = true },
    },
    { key = 'WarMode', label = 'In War Mode', read = IsWarModeActive, events = { PLAYER_FLAGS_CHANGED = 'player' } },
    {
        key = 'InPetBattle',
        label = 'In Pet Battle',
        read = IsInPetBattle,
        events = { PET_BATTLE_OPENING_START = true, PET_BATTLE_CLOSE = true },
    },
    {
        key = 'InVehicle',
        label = 'In Vehicle',
        read = function() return UnitInVehicle('player') or UnitOnTaxi('player') end,
        events = { UNIT_ENTERED_VEHICLE = 'player', UNIT_EXITED_VEHICLE = 'player' },
        taxi = true,
    },
    {
        key = 'VehicleUI',
        label = 'Has Vehicle UI',
        read = function() return UnitHasVehicleUI('player') or HasOverrideActionBar() or HasVehicleActionBar() end,
        events = { VEHICLE_UPDATE = true, UPDATE_VEHICLE_ACTIONBAR = true, UPDATE_OVERRIDE_ACTIONBAR = true },
    },
    {
        key = 'Skyriding',
        label = 'Skyriding',
        read = function()
            local _, canGlide = GetGlidingInfo()
            return canGlide and not UnitOnTaxi('player')
        end,
        events = { PLAYER_CAN_GLIDE_CHANGED = true },
        taxi = true,
    },
    { key = 'Mounted', label = 'Mounted',     read = IsMounted,       events = { PLAYER_MOUNT_DISPLAY_CHANGED = true } },
    {
        key = 'Restricted',
        label = 'Secret Restrictions Active',
        read = function() return Core:AreSecretsActive() end,
        events = { ADDON_RESTRICTION_STATE_CHANGED = true },
    },
    { key = 'Resting', label = 'Resting', read = IsResting, events = { PLAYER_UPDATE_RESTING = true }, triggerOnly = true },
    {
        key = 'HasPet',
        label = 'Has Pet',
        read = HasPet,
        events = { UNIT_PET = 'player' },
        triggerOnly = true,
    },
    {
        key = 'HasTarget',
        label = 'Has Target',
        read = function() return UnitExists('target') end,
        events = { PLAYER_TARGET_CHANGED = true },
        triggerOnly = true,
    },
    {
        key = 'Moving',
        label = 'Moving',
        read = IsPlayerMoving,
        events = { PLAYER_STARTED_MOVING = true, PLAYER_STOPPED_MOVING = true },
        triggerOnly = true,
    },
    {
        key = 'PvPFlagged',
        label = 'PvP Flagged',
        read = function() return UnitIsPVP('player') end,
        events = { PLAYER_FLAGS_CHANGED = 'player' },
        triggerOnly = true,
    },
}

local function CheckState(config)
    for _, state in ipairs(STATES) do
        local wanted = config[state.key]
        if wanted ~= nil then
            if state.events then
                Watch(state.events)
            end
            if state.taxi then
                Watch(TAXI_EVENTS)
            end
            if (state.read() == true) ~= wanted then return false end
        end
    end
    return true
end

-- Check --

local checkers = {
    Instance = CheckInstance,
    Group = CheckGroup,
    Role = CheckRole,
    Position = CheckPosition,
    Zone = CheckZone,
    Spec = CheckSpec,
    Talent = CheckTalent,
    Race = CheckRace,
    Spells = CheckSpells,
    Difficulty = CheckDifficulty,
    State = CheckState,
    Level = CheckLevel,
    Encounter = CheckEncounter,
}

-- Conditions that change during a session
local SITUATIONAL = {
    Instance = true,
    Group = true,
    Zone = true,
    Spells = true, -- The pet can change at any time
    Difficulty = true,
    State = true,
    Level = true,
    Encounter = true,
}

---@param conditions table LoadConditions config with category tables
---@param skipSituational? boolean leave out conditions a session can change
---@return boolean
---@return string? failed the category that failed
function LoadConditions:Check(conditions, skipSituational)
    for category, checker in pairs(checkers) do
        local config = conditions[category]
        if config and not (skipSituational and SITUATIONAL[category]) and not checker(config, conditions) then
            return false, category
        end
    end

    return true
end

---Whether a change can move what Check says, nil changed being a change of anything
---@param conditions table LoadConditions config with category tables
---@param changed table<string, true>? the states a Changed or StateChanged callback passed
---@return boolean
function LoadConditions:Reads(conditions, changed)
    if not changed then return true end
    local state = conditions.State
    if not state then return false end

    for key in pairs(changed) do
        if state[key] ~= nil then return true end
    end
    return false
end

---Whether the player has this talent taken, by C_Traits entryID
---@param entryID number
---@return boolean
function LoadConditions:HasTalent(entryID)
    if talentsDirty then
        RebuildTalents()
    end
    return takenTalents[entryID] == true
end

---Whether the player has this PvP talent in one of the three slots, War Mode or not
---@param talentID number
---@return boolean
function LoadConditions:HasPvpTalent(talentID)
    if pvpDirty then
        RebuildPvp()
    end
    return selectedPvp[talentID] == true
end

---An import can carry an operator nothing compares with, a count that isn't a number
---or a spell list from before lists
---@param load table
function LoadConditions:Conform(load)
    SpellsToText(load)

    local operator = self:GetDefaults().Level.Operator
    for _, compare in ipairs({ load.Group.Size, load.Level }) do
        if not OPERATORS[compare.Operator] then
            compare.Operator = operator
        end
        if type(compare.Count) ~= 'number' then
            compare.Count = nil
        end
    end
end

---@return table
function LoadConditions:GetDefaults()
    return {
        Instance = { Types = {} },
        Group = { Types = {}, Size = { Enabled = false, Operator = '>=' } },
        Role = { Types = {} },
        Position = { Types = {} },
        Zone = {},
        Spec = { Types = {} },
        Talent = { Specs = {}, PvP = {} },
        Race = { Types = {} },
        Spells = {},
        Difficulty = { Types = {} },
        State = {},
        Level = { Enabled = false, Operator = '>=' },
        Encounter = {},
    }
end

-- Events --

-- Subzone events fire constantly, only a new map ID can change a Zone condition
local ZONE_EVENTS = { ZONE_CHANGED = true, ZONE_CHANGED_INDOORS = true, ZONE_CHANGED_NEW_AREA = true }
local lastMapID

-- Only triggerOnly states read these
-- Moving flips on every step, so load leaves them alone
local STATE_ONLY_EVENTS = {
    PLAYER_STARTED_MOVING = true,
    PLAYER_STOPPED_MOVING = true,
    PLAYER_UPDATE_RESTING = true,
    PLAYER_TARGET_CHANGED = true,
}

-- The states each event can change, so a listener only redoes what reads them
-- An event missing here can change anything
local STATE_CHANGES = { NRSKNUI_COMBAT_CHANGED = { InCombat = true } }

---@param watched table<string, true|string>
---@param key string
local function AddStateChanges(watched, key)
    for event in pairs(watched) do
        local changes = STATE_CHANGES[event]
        if not changes then
            changes = {}
            STATE_CHANGES[event] = changes
        end
        changes[key] = true
    end
end

for _, state in ipairs(STATES) do
    STATE_READS[state.key] = state.read
    if state.events then
        AddStateChanges(state.events, state.key)
    end
    if state.taxi then
        AddStateChanges(TAXI_EVENTS, state.key)
    end
end

---@param playerChanged boolean spec or talents may have changed
---@param changed table<string, true>? the states that changed, nil for anything
local function FireCallbacks(playerChanged, changed)
    -- A change of anything has every listener read the states as they are now
    if not changed then
        for key in pairs(lastStates) do
            lastStates[key] = STATE_READS[key]() == true
        end
    end
    callbacks:Fire('Changed', playerChanged, changed)
    FireStateCallbacks(changed)
end

function OnEvent(event, ...)
    -- NRSKNUI_ENCOUNTER_CHANGED follows both, so the callbacks run once with the ID set
    if event == 'ENCOUNTER_START' then
        SetEncounter((...))
        return
    elseif event == 'ENCOUNTER_END' then
        SetEncounter(nil)
        return
    elseif event == 'PLAYER_ENTERING_WORLD' then
        local isInitialLogin, isReloadingUi = ...
        -- A login mid fight can be a later pull than the saved one, a reload can't
        if not IsEncounterInProgress() or isInitialLogin then
            SetEncounter(nil)
        elseif isReloadingUi then
            RestoreEncounter()
        end
        -- canGlide isn't settled yet on the first loading screen
        if isInitialLogin then
            After(2, function() FireCallbacks(false) end)
        end
    end

    -- State events often fire with nothing they watch changed, a mount set off a vehicle one
    local candidates = STATE_CHANGES[event]
    local changed = candidates and FlippedStates(candidates)
    if STATE_ONLY_EVENTS[event] or event == 'UNIT_PET' then
        if changed then
            FireStateCallbacks(changed)
        end
        if event ~= 'UNIT_PET' then return end
    elseif candidates and not changed then
        return
    end

    -- SPELLS_CHANGED comes with every combat override swap
    -- Only a spell a condition asked about matters
    if (event == 'SPELLS_CHANGED' or event == 'UNIT_PET') and not SpellsChanged() then return end

    -- The talent config can still be missing on login, so a loading screen rescans too
    local playerChanged = event == 'PLAYER_ENTERING_WORLD'
    if playerChanged then
        talentsDirty, pvpDirty = true, true
    end
    local mapID = GetBestMapForUnit('player')
    if ZONE_EVENTS[event] and mapID == lastMapID then return end
    lastMapID = mapID
    -- A pet that changed the spellbook can change a Spells condition too
    FireCallbacks(playerChanged, event ~= 'UNIT_PET' and changed or nil)
end

-- Comes after Core's MySpec has the new spec, which the swap's own events can come before
local function OnSpecUpdated()
    talentsDirty, pvpDirty = true, true
    FireCallbacks(true)
end

-- PvP talents change apart from the spec and its talents, which LibSpecialization doesn't see
local function OnPvpTalentsUpdated()
    pvpDirty = true
    FireCallbacks(true)
end

local function StartListening()
    -- A module registering after a reload's loading screen missed its restore
    if Core:InEncounter() then
        RestoreEncounter()
    end
    listening = true
    events:RegisterEvent('ENCOUNTER_START', OnEvent)
    events:RegisterEvent('ENCOUNTER_END', OnEvent)
    events:RegisterEvent('GROUP_ROSTER_UPDATE', OnEvent)
    events:RegisterEvent('PLAYER_ENTERING_WORLD', OnEvent)
    events:RegisterEvent('PLAYER_PVP_TALENT_UPDATE', OnPvpTalentsUpdated)
    for event in pairs(ZONE_EVENTS) do
        events:RegisterEvent(event, OnEvent)
    end

    events:RegisterMessage('NRSKNUI_COMBAT_CHANGED', OnEvent)
    events:RegisterMessage('NRSKNUI_ENCOUNTER_CHANGED', OnEvent)
    events:RegisterMessage('NRSKNUI_SPEC_UPDATED', OnSpecUpdated)
end

-- Pulls and zones go unseen from here, so nothing seen so far can stand for a later one
local function StopListening()
    listening = false
    SetEncounter(nil)
    lastMapID = nil
    wipe(watchedSets)
    wipe(lastStates)
    events:UnregisterAllEvents()
    events:UnregisterAllUnitEvents()
    events:UnregisterAllMessages()
end

-- Callbacks --

-- Listening only while someone listens, each of the two events counts once
local usedEvents = 0

function callbacks.OnUsed()
    usedEvents = usedEvents + 1
    if usedEvents == 1 then
        StartListening()
    end
end

function callbacks.OnUnused()
    usedEvents = usedEvents - 1
    if usedEvents == 0 then
        StopListening()
    end
end

-- Saved data --

---@param block table
---@return boolean
local function IsLoadBlock(block)
    if block.Enabled ~= nil or block.SelectedCategory ~= nil or block.Combat then return true end
    for category in pairs(checkers) do
        if block[category] then return true end
    end
    return false
end

---@param saved table any saved or imported table, searched at every depth
---@param fn fun(block: table)
local function EachLoadBlock(saved, fn)
    for key, value in pairs(saved) do
        if type(value) == 'table' then
            if (key == 'LoadConditions' or key == 'Load') and IsLoadBlock(value) then
                fn(value)
            else
                EachLoadBlock(value, fn)
            end
        end
    end
end

---Moves load tables off the old Enable toggle, dropping picks it had switched off
---AceDB strips a value equal to its default, so only true means it was on
---@param saved table
function LoadConditions:DropEnableToggle(saved)
    EachLoadBlock(saved, function(block)
        if block.Enabled == true then
            block.Enabled, block.SelectedCategory = nil, nil
        else
            wipe(block)
        end
    end)
end

---Moves the old In Combat and Out of Combat pair onto the one tri-state
---Neither or both ticked meant no limit
---@param saved table
function LoadConditions:MoveCombatToState(saved)
    EachLoadBlock(saved, function(block)
        local combat = block.Combat
        if not combat then return end

        if (combat.InCombat == true) ~= (combat.OutOfCombat == true) then
            block.State = block.State or {}
            block.State.InCombat = combat.InCombat == true
        end
        block.Combat = nil
    end)
end

---Spell Known and Not Spell Known as the text a list is saved as
---@param saved table
function LoadConditions:MoveSpellsToText(saved)
    EachLoadBlock(saved, SpellsToText)
end

-- Exports --

Core.LoadConditions = LoadConditions
LoadConditions.STATES = STATES
LoadConditions.SingleSpec = SingleSpec
-- The load card lists what a spell text resolves to
LoadConditions.ParseSpells = ParseSpells
-- The load card builds its state picker from this list

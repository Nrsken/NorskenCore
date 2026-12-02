---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
local L = Core.L

--[[
What the load conditions card lists from the game: playable races, difficulties, this season's
zones and every class with its specs
]]

local EJ_GetInstanceByIndex = EJ_GetInstanceByIndex
local EJ_GetInstanceInfo = EJ_GetInstanceInfo
local EJ_GetCurrentTier = EJ_GetCurrentTier
local EJ_SelectInstance = EJ_SelectInstance
local GetDifficultyInfo = GetDifficultyInfo
local GetInstanceInfo = GetInstanceInfo
local EJ_GetNumTiers = EJ_GetNumTiers
local EJ_SelectTier = EJ_SelectTier
local format = string.format
local tostring = tostring
local sort = table.sort
local ipairs = ipairs

local GetBestMapForUnit = C_Map.GetBestMapForUnit
local GetRaceInfo = C_CreatureInfo.GetRaceInfo
local GetMapGroupID = C_Map.GetMapGroupID
local GetMapInfo = C_Map.GetMapInfo

-- Races --

-- File names from Blizzard_CooldownBroadcaster/TrackedCooldowns.lua
-- raceIDs also cover NPC races, so the IDs are scanned for these
local PLAYABLE_RACES = {
    Human = true,
    Dwarf = true,
    NightElf = true,
    Gnome = true,
    Draenei = true,
    Worgen = true,
    Orc = true,
    Scourge = true,
    Tauren = true,
    Troll = true,
    BloodElf = true,
    Goblin = true,
    Pandaren = true,
    Dracthyr = true,
    VoidElf = true,
    LightforgedDraenei = true,
    DarkIronDwarf = true,
    KulTiran = true,
    Mechagnome = true,
    Nightborne = true,
    HighmountainTauren = true,
    MagharOrc = true,
    ZandalariTroll = true,
    Vulpera = true,
    EarthenDwarf = true,
    Harronir = true,
}
local MAX_RACE_ID = 150
local raceList ---@type { key: string, label: string }[]?

-- Every playable race by name, each once
---@return { key: string, label: string }[]
local function PlayableRaces()
    if raceList then
        return raceList
    end

    local list, seen = {}, {}
    for raceID = 1, MAX_RACE_ID do
        local info = GetRaceInfo(raceID)
        local key = info and info.clientFileString
        if key and PLAYABLE_RACES[key] and not seen[key] then
            seen[key] = true
            list[#list + 1] = { key = key, label = info.raceName }
        end
    end

    sort(list, function(a, b) return a.label < b.label end)
    raceList = list
    return list
end

-- Difficulty --

-- The game's own names, with where it's played when a dungeon and raid read the same
local DIFFICULTIES = {
    { id = 1,   place = 'Dungeon' },
    { id = 2,   place = 'Dungeon' },
    { id = 23,  place = 'Dungeon' },
    { id = 8 },
    { id = 24,  place = 'Dungeon' },
    { id = 205 },
    { id = 208 },
    { id = 17 },
    { id = 220, place = 'Raid' },
    { id = 14,  place = 'Raid' },
    { id = 15,  place = 'Raid' },
    { id = 16,  place = 'Raid' },
    { id = 33,  place = 'Raid' },
}

---@return { key: string|number, label: string }[]
local function DifficultyList()
    local list = {}
    for _, difficulty in ipairs(DIFFICULTIES) do
        local name = GetDifficultyInfo(difficulty.id)
        if name then
            list[#list + 1] = { key = difficulty.id, label = difficulty.place and format('%s (%s)', L[difficulty.place], name) or name }
        end
    end
    return list
end

-- Zones --

local seasonZones ---@type { title: string, zones: { name: string, id: string }[] }[]?

-- A map group covers every floor of a dungeon, so it is the entry worth suggesting
---@param mapID number
---@return string
local function ZoneEntry(mapID)
    local groupID = GetMapGroupID(mapID)
    return groupID and ('g' .. groupID) or tostring(mapID)
end

-- This tier's dungeons and raids from the Encounter Journal, kept once both are filled
---@return { title: string, zones: { name: string, id: string }[] }[]
local function GetSeasonZones()
    if seasonZones then
        return seasonZones
    end
    local sections, complete = {}, true

    -- Selecting a tier is shared journal state, so the one the player had open is put back after
    local previousTier = EJ_GetCurrentTier()
    EJ_SelectTier(EJ_GetNumTiers())
    for _, isRaid in ipairs({ false, true }) do
        local section = { title = isRaid and L['Current Season Raids'] or L['Current Season Dungeons'], zones = {} }
        local index = 1
        local instanceID = EJ_GetInstanceByIndex(index, isRaid)
        while instanceID do
            -- A dungeon reports map 0 until it is the selected instance, raids answer either way
            EJ_SelectInstance(instanceID)
            local name, _, _, _, _, _, mapID = EJ_GetInstanceInfo(instanceID)
            if name and mapID and mapID ~= 0 then
                section.zones[#section.zones + 1] = { name = name, id = ZoneEntry(mapID) }
            end
            index = index + 1
            instanceID = EJ_GetInstanceByIndex(index, isRaid)
        end
        if #section.zones > 0 then
            sections[#sections + 1] = section
        else
            complete = false
        end
    end
    if previousTier then
        EJ_SelectTier(previousTier)
    end

    if complete then
        seasonZones = sections
    end
    return sections
end

-- Built on every hover, so the current zone is always the one the player stands in
---@param tooltip GameTooltip
---@param theme table
local function FillZoneTooltip(tooltip, theme)
    local accent, text, muted = theme.accent, theme.textPrimary, theme.textSecondary
    local function Header(title)
        tooltip:AddLine(' ')
        tooltip:AddLine(title, accent[1], accent[2], accent[3])
    end
    local function Entry(name, id)
        tooltip:AddDoubleLine(name, id, text[1], text[2], text[3], muted[1], muted[2], muted[3])
    end

    tooltip:SetText(L['Map IDs'], accent[1], accent[2], accent[3])

    for _, section in ipairs(GetSeasonZones()) do
        Header(section.title)
        for _, zone in ipairs(section.zones) do
            Entry(zone.name, zone.id)
        end
    end

    local mapID = GetBestMapForUnit('player')
    local mapInfo = mapID and GetMapInfo(mapID)
    if mapID and mapInfo then
        Header(L['Current Zone'])
        Entry(mapInfo.name, tostring(mapID))
        local groupID = GetMapGroupID(mapID)
        if groupID then
            Entry(L['All floors'], 'g' .. groupID)
        end

        local parentInfo = mapInfo.parentMapID and mapInfo.parentMapID > 0 and GetMapInfo(mapInfo.parentMapID)
        if parentInfo then
            Header(L['Parent Zone'])
            Entry(parentInfo.name, 'c' .. mapInfo.parentMapID)
        end
    end

    local instanceName, _, _, _, _, _, _, instanceID = GetInstanceInfo()
    if instanceID and instanceID > 0 then
        Header(L['Current Instance'])
        Entry(instanceName, 'i' .. instanceID)
    end

    Header(L['How To Write Them'])
    tooltip:AddLine(L['Separate entries with commas.'], muted[1], muted[2], muted[3], true)
    local zoneSyntax = {
        { '2393',  L['A map'] },
        { 'g486',  L['Every floor of a map group'] },
        { 'c2395', L['A map and every map inside it'] },
        { 'i2912', L['An instance'] },
        { '-2393', L['Leave a map out, works with any prefix'] },
    }
    for _, syntax in ipairs(zoneSyntax) do
        tooltip:AddDoubleLine(syntax[1], syntax[2], text[1], text[2], text[3], muted[1], muted[2], muted[3])
    end
end

-- Classes --

-- Every class with its specs by name, the player's class first
---@return KajiGUIClassSpecs[]
local function ClassSpecs()
    local classes = {}
    for _, class in ipairs(Core:GetClassSpecs()) do
        classes[#classes + 1] = {
            name = class.name,
            color = Core:GetClassColor(class.file):GenerateHexColor(),
            mine = class.id == Core.MyClassID,
            specs = class.specs,
        }
    end

    sort(classes, function(a, b)
        if a.mine ~= b.mine then
            return a.mine
        end
        return a.name < b.name
    end)
    return classes
end

-- Exports --

Kaji.LoadConditionsData = {
    PlayableRaces = PlayableRaces,
    DifficultyList = DifficultyList,
    FillZoneTooltip = FillZoneTooltip,
    ClassSpecs = ClassSpecs,
}

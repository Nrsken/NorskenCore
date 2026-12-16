---@class NorskenCore
local Core = select(2, ...)
local L = Core.L

local GetNumGroupMembers = GetNumGroupMembers
local strmatch = string.match
local format = string.format
local gmatch = string.gmatch
local tconcat = table.concat
local IsInGroup = IsInGroup
local IsInGuild = IsInGuild
local IsInRaid = IsInRaid
local tonumber = tonumber
local LibStub = LibStub
local next = next

local GetAddOnMetadata = C_AddOns.GetAddOnMetadata
local IsAddOnLoaded = C_AddOns.IsAddOnLoaded
local GetAddOnInfo = C_AddOns.GetAddOnInfo
local GetNumAddOns = C_AddOns.GetNumAddOns
local After = C_Timer.After

local LE_PARTY_CATEGORY_INSTANCE = LE_PARTY_CATEGORY_INSTANCE
local LE_PARTY_CATEGORY_HOME = LE_PARTY_CATEGORY_HOME
local DEFAULT_CHAT_FRAME = DEFAULT_CHAT_FRAME

local PREFIX = '|cffDEDEDENorsken|r|cffb3b3b3Core|r: '

-- Core API --

local API_VERSION = 3
local MIN_SUPPORTED = 2

function Core:CheckAddonVersions()
    for index = 1, GetNumAddOns() do
        local minimum = IsAddOnLoaded(index) and tonumber(GetAddOnMetadata(index, 'X-NorskenCore-Minimum'))
        if minimum and minimum > API_VERSION then
            DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. format(L['%s needs a newer NorskenCore, update NorskenCore.'], (GetAddOnInfo(index))))
        elseif minimum and minimum < MIN_SUPPORTED then
            local name = GetAddOnInfo(index)
            DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. format(L['%s is too old for this NorskenCore, update %s.'], name, name))
        end
    end
end

-- Newer Releases --

local COMM_PREFIX = 'NorskenVersion'
-- Clear of the burst of addon messages every addon sends at login
local SEND_DELAY = 10
-- A release tag without its v and -alpha, a dev checkout never matches
local RELEASE_PATTERN = '%d+%.%d+%.%d+%.%d+'
local RELEASE_PARTS = '(%d+)%.(%d+)%.(%d+)%.(%d+)'
local MESSAGE_PATTERN = '(Norsken%w+)=(' .. RELEASE_PATTERN .. ')'

local releases = {}
local message
local alerted = {}
local groupSize = 0

---@class NorskenCore.VersionOwner : NorskenCore.EventOwner, AceComm-3.0
local owner = LibStub('AceComm-3.0'):Embed(Core:EmbedEvents({}))

-- Alphas and betas share the build counter, so the numbers alone order releases
---@param theirs string
---@param ours string
---@return boolean
local function IsNewer(theirs, ours)
    local their = { strmatch(theirs, RELEASE_PARTS) }
    local our = { strmatch(ours, RELEASE_PARTS) }
    for i = 1, 4 do
        local a, b = tonumber(their[i]), tonumber(our[i])
        if a ~= b then
            return a > b
        end
    end
    return false
end

---@param text string
local function OnReceived(_, text)
    for name, release in gmatch(text, MESSAGE_PATTERN) do
        local ours = releases[name]
        if ours and not alerted[name] and IsNewer(release, ours) then
            alerted[name] = true
            DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. format(L['%s %s is out, you have %s.'], name, release, ours))
        end
    end
end

local function SendToGroup()
    -- Instance chat reaches a premade's own members too
    local channel
    if IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then
        channel = 'INSTANCE_CHAT'
    elseif IsInRaid(LE_PARTY_CATEGORY_HOME) then
        channel = 'RAID'
    elseif IsInGroup(LE_PARTY_CATEGORY_HOME) then
        channel = 'PARTY'
    end
    if not channel then return end

    owner:SendCommMessage(COMM_PREFIX, message, channel)
end

local function SendToGuild()
    if not IsInGuild() then return end

    owner:SendCommMessage(COMM_PREFIX, message, 'GUILD')
end

local function OnGroupChanged()
    -- Only someone joining needs to hear ours
    local size = GetNumGroupMembers()
    if size > groupSize then
        Core:RunWhenChatAllowed(SendToGroup)
    end
    groupSize = size
end

local function OnEnteringWorld()
    owner:UnregisterEvent('PLAYER_ENTERING_WORLD')

    local parts = {}
    for index = 1, GetNumAddOns() do
        local name = GetAddOnInfo(index)
        local version = IsAddOnLoaded(index) and strmatch(name, '^Norsken%w+$') and GetAddOnMetadata(index, 'Version')
        local release = version and strmatch(version, RELEASE_PATTERN)
        if release then
            releases[name] = release
            parts[#parts + 1] = name .. '=' .. release
        end
    end
    -- A dev checkout has nothing to tell and nothing to compare
    if not next(releases) then return end

    message = tconcat(parts, ';')
    groupSize = GetNumGroupMembers()
    owner:RegisterComm(COMM_PREFIX, OnReceived)
    owner:RegisterEvent('GROUP_ROSTER_UPDATE', OnGroupChanged)
    After(SEND_DELAY, function()
        Core:RunWhenChatAllowed(SendToGuild)
        Core:RunWhenChatAllowed(SendToGroup)
    end)
end

owner:RegisterEvent('PLAYER_ENTERING_WORLD', OnEnteringWorld)

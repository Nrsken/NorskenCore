---@class NorskenCore
local Core = select(2, ...)
local L = Core.L

local format = string.format
local tonumber = tonumber

local GetAddOnMetadata = C_AddOns.GetAddOnMetadata
local IsAddOnLoaded = C_AddOns.IsAddOnLoaded
local GetAddOnInfo = C_AddOns.GetAddOnInfo
local GetNumAddOns = C_AddOns.GetNumAddOns

local DEFAULT_CHAT_FRAME = DEFAULT_CHAT_FRAME

local API_VERSION = 1
local MIN_SUPPORTED = 1

local PREFIX = '|cffe677f9Norsken|r|cffb3b3b3Core|r: '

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

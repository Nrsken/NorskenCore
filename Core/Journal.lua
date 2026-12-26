---@class NorskenCore
local Core = select(2, ...)

local EJ_GetInstanceByIndex = EJ_GetInstanceByIndex
local EJ_GetCurrentTier = EJ_GetCurrentTier
local EJ_GetNumTiers = EJ_GetNumTiers
local EJ_SelectTier = EJ_SelectTier

---Run fn with each of this season's dungeons or raids, as Encounter Journal instance IDs
---@param isRaid boolean
---@param fn fun(instanceID: number)
function Core:ForEachSeasonInstance(isRaid, fn)
    -- Selecting a tier is shared journal state, so the one the player had open is put back after
    local previousTier = EJ_GetCurrentTier()
    EJ_SelectTier(EJ_GetNumTiers())

    local index = 1
    local instanceID = EJ_GetInstanceByIndex(index, isRaid)
    while instanceID do
        fn(instanceID)
        index = index + 1
        instanceID = EJ_GetInstanceByIndex(index, isRaid)
    end

    if previousTier then
        EJ_SelectTier(previousTier)
    end
end

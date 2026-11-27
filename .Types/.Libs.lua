---@meta

---@class NorskenCore.Libraries
---@field LSM LibSharedMedia-3.0
---@field LS LibSpecialization

-- LibSpecialization --

---@alias LibSpecializationRole "TANK"|"HEALER"|"DAMAGER"
---@alias LibSpecializationPosition "MELEE"|"RANGED"
---@alias LibSpecializationCallback fun(specId: integer, role: LibSpecializationRole, position: LibSpecializationPosition, playerName: string, talents: string|nil)

---@class LibSpecialization
---@field callbackMapGroup table<table, LibSpecializationCallback>
---@field callbackMapGuild table<table, LibSpecializationCallback>
---@field callbackMapPlayerSpecChange table<table, fun()>
---@field frame Frame
---@field RegisterGroup fun(addon: table, callback: LibSpecializationCallback)
---@field UnregisterGroup fun(addon: table)
---@field RegisterGuild fun(addon: table, callback: LibSpecializationCallback)
---@field UnregisterGuild fun(addon: table)
---@field RegisterPlayerSpecChange fun(addon: table, callback: fun())
---@field UnregisterPlayerSpecChange fun(addon: table)
---@field MySpecialization fun(): integer|nil, LibSpecializationRole|nil, LibSpecializationPosition|nil, string|nil
---@field RequestGroupSpecialization fun()
---@field RequestGuildSpecialization fun()

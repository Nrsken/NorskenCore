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

-- CallbackHandler-1.0 --

-- What New hands back, the one who fires
---@class CallbackHandler.Registry
---@field events table<string, table>
---@field OnUsed? fun(registry: CallbackHandler.Registry, target: table, event: string)
---@field OnUnused? fun(registry: CallbackHandler.Registry, target: table, event: string)
---@field Fire fun(self: CallbackHandler.Registry, event: string, ...: any)

-- What New puts on its target, called with a dot and the listener as the owner
---@class CallbackHandler.Target
---@field RegisterCallback fun(owner: table|string, event: string, handler?: string|function, arg?: any)
---@field UnregisterCallback fun(owner: table|string, event: string)
---@field UnregisterAllCallbacks fun(...: table|string)

---@class CallbackHandler-1.0
---@field New fun(self: CallbackHandler-1.0, target: table, registerName?: string, unregisterName?: string, unregisterAllName?: string|false): CallbackHandler.Registry

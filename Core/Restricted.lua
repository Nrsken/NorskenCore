---@class NorskenCore
local Core = select(2, ...)
---@class RestrictedModule
local Restricted = Core.Ace:NewModule('Restricted', 'AceEvent-3.0')

local UnitGroupRolesAssigned = UnitGroupRolesAssigned
local UnitAffectingCombat = UnitAffectingCombat
local scrubsecretvalues = scrubsecretvalues
local InCombatLockdown = InCombatLockdown
local geterrorhandler = geterrorhandler
local canaccessvalue = canaccessvalue
local issecretvalue = issecretvalue
local CreateFrame = CreateFrame
local UnitExists = UnitExists
local UnitIsAFK = UnitIsAFK
local UnitIsDND = UnitIsDND
local wipe = table.wipe
local ipairs = ipairs
local xpcall = xpcall
local pairs = pairs
local pcall = pcall
local type = type

local GetAddOnRestrictionState = C_RestrictedActions.GetAddOnRestrictionState
local IsEncounterInProgress = C_InstanceEncounter.IsEncounterInProgress
local InChatMessagingLockdown = C_ChatInfo.InChatMessagingLockdown
local ShouldCooldownsBeSecret = C_Secrets.ShouldCooldownsBeSecret
local GetSpellAuraSecrecy = C_Secrets.GetSpellAuraSecrecy
local ShouldAurasBeSecret = C_Secrets.ShouldAurasBeSecret

local RestrictionInactive = Enum.AddOnRestrictionState.Inactive
local NeverSecret = Enum.SecrecyLevel.NeverSecret
local RestrictionType = Enum.AddOnRestrictionType

-- The restriction type enum the other way round
local TYPE_NAMES = {}
for name, i in pairs(RestrictionType) do
    TYPE_NAMES[i] = name
end

-- Secrets --

---Value exists and isn't a secret, so it's safe to read and compare
---@secret-guard value accessible
---@param value any
---@return boolean
function Core:IsSafeValue(value)
    if issecretvalue(value) then return false end
    return type(value) ~= 'nil'
end

---Whether the current context may touch this frame, forbidden or restricted ones say no
---Aura buttons are restricted while auras are secret
---@param object table
---@return boolean
function Core:CanAccessObject(object)
    local access = object:CanBeAccessedInContext()
    return not issecretvalue(access) and access == true
end

---Pre-flight, can this spell hand back secrets when queried as an aura?
---@param spellID number
---@return boolean
function Core:IsSpellAuraSecret(spellID)
    return GetSpellAuraSecrecy(spellID) ~= NeverSecret
end

---Do aura queries hand back secrets now? A secret answer counts as yes
---@return boolean
function Core:AreAurasSecret()
    local secret = ShouldAurasBeSecret()
    return issecretvalue(secret) or secret == true
end

---Do cooldown queries hand back secrets now? A secret answer counts as yes
---@return boolean
function Core:AreCooldownsSecret()
    local secret = ShouldCooldownsBeSecret()
    return issecretvalue(secret) or secret == true
end

---The value when it can be accessed, otherwise nil
---@param value any
---@return any|nil
function Core:SafeValue(value)
    if canaccessvalue(value) then
        return value
    end
    return nil
end

---Whether a region hangs off a nameplate, which addons can't measure
---@param region ScriptRegion
---@return boolean
function Core:IsUnmeasurable(region)
    return self:SafeValue(region:IsAnchoringRestricted()) == true
end

---A region's rect, nil while it's secret, on a nameplate or not laid out
---@param region ScriptRegion
---@return number? left
---@return number? bottom
---@return number? width
---@return number? height
function Core:GetSafeRect(region)
    if self:IsUnmeasurable(region) then return nil end

    return scrubsecretvalues(region:GetRect())
end

---@param unit string
---@return boolean|nil
function Core:UnitIsAFK(unit)
    local isAFK = UnitIsAFK(unit)

    return not issecretvalue(isAFK) and isAFK or nil
end

---@param unit string
---@return boolean|nil
function Core:UnitIsDND(unit)
    local isDND = UnitIsDND(unit)

    return not issecretvalue(isDND) and isDND or nil
end

---@param unit string
---@return string|nil
function Core:GetSafeRole(unit)
    if not UnitExists(unit) then return nil end
    local role = UnitGroupRolesAssigned(unit)

    return not issecretvalue(role) and role or nil
end

-- Unit Token Validation --

-- Its own frame, as probing registers and unregisters UNIT_HEALTH on it
local unitValidator = CreateFrame('Frame')
local validTokens = {}

---Is this a unit token the event system recognises?
---@param unit string?
---@return boolean
function Core:IsValidUnitToken(unit)
    if type(unit) ~= 'string' then return false end

    local cached = validTokens[unit]
    if cached ~= nil then
        return cached
    end

    local valid = false
    if pcall(unitValidator.RegisterUnitEvent, unitValidator, 'UNIT_HEALTH', unit) then
        local registered, registeredUnit = unitValidator:IsEventRegistered('UNIT_HEALTH')
        unitValidator:UnregisterEvent('UNIT_HEALTH')
        valid = registered and registeredUnit ~= nil
    end

    validTokens[unit] = valid
    return valid
end

-- Callbacks --

---Run fn through the game's error handler so a broken one can't stop its caller
---@param fn function?
---@return boolean? ok
---@return any ... what fn returned
function Core:SafeCall(fn, ...)
    if not fn then return end

    return xpcall(fn, geterrorhandler(), ...)
end

-- Combat Queue --

local combatQueue = {}
local queuedFns = {}
-- Lockdown only, not the Combat restriction, as a reload in combat may still do protected
-- setup until PLAYER_REGEN_DISABLED, which follows PLAYER_ENTERING_WORLD
local lockdown = false

---Run fn now unless in combat lockdown, then once it ends
---@param fn function
function Core:RunWhenSafe(fn)
    if lockdown or InCombatLockdown() then
        -- The same function queued twice would only redo the same work
        if queuedFns[fn] then return end

        queuedFns[fn] = true
        combatQueue[#combatQueue + 1] = fn
    else
        fn()
    end
end

-- Chat Queue --

local chatQueue = {}
local chatQueuedFns = {}

---Run fn now unless addon messages are locked down, then once they're allowed again
---@param fn function
function Core:RunWhenChatAllowed(fn)
    -- A message sent in lockdown is dropped, not delayed
    if InChatMessagingLockdown() then
        if chatQueuedFns[fn] then return end

        chatQueuedFns[fn] = true
        chatQueue[#chatQueue + 1] = fn
    else
        fn()
    end
end

-- Restriction State Tracking --

local active = {}
local restrictionState = 0
local pending = {}

---Could queries hand back secrets now? Read live, ours may not have run yet
---@return boolean
function Core:AreSecretsActive()
    for i, name in pairs(TYPE_NAMES) do
        -- Chat only limits addon messages, it's no restriction on what we show
        if name ~= 'Chat' and GetAddOnRestrictionState(i) ~= RestrictionInactive then return true end
    end
    return false
end

---Current restriction state, 0 none, 1 partial and 2 full
---@return integer
function Core:GetRestrictionState()
    return restrictionState
end

---Fully restricted, as in combat, an encounter, M+ or PvP
---@return boolean
function Core:IsFullyRestricted()
    return restrictionState == 2
end

---Defer fn until the restriction state is at or below targetState
---@param targetState integer 0 none, 1 partial, 2 full
---@param fn function
function Core:DeferUntilUnrestricted(targetState, fn)
    if restrictionState <= targetState then
        fn()
        return
    end
    pending[#pending + 1] = { target = targetState, fn = fn }
end

-- Work the state out from the active flags and run the callbacks it now allows
local function Recompute()
    local newState =
        (active.Combat or
            active.Encounter or
            active.ChallengeMode or
            active.PvPMatch) and 2
        or active.Map and 1
        or 0

    if newState == restrictionState then return end

    local old = restrictionState
    restrictionState = newState

    -- Run what the released restrictions now allow
    if newState < old then
        local run, keep = {}, {}
        for _, e in ipairs(pending) do
            if e.target >= newState then
                run[#run + 1] = e.fn
            else
                keep[#keep + 1] = e
            end
        end
        -- Swap first so callbacks may queue again safely
        pending = keep
        -- One erroring callback must not abandon the rest of the queue
        for i = 1, #run do
            Core:SafeCall(run[i])
        end
    end
end

-- Combat and Encounter --

local inEncounter = false

---Is the player fighting? Protected work asks InCombatLockdown, which starts a frame later
---@return boolean
function Core:InCombat()
    return UnitAffectingCombat('player')
end

---Is a boss encounter running? It stays on from its start to its end, through a combat drop
---@return boolean
function Core:InEncounter()
    return inEncounter
end

---@param running boolean
local function SetEncounter(running)
    if running == inEncounter then return end
    inEncounter = running
    Restricted:SendMessage('NRSKNUI_ENCOUNTER_CHANGED', running)
end

-- Lifecycle --

-- Taken off first so a callback may queue again
local function RunQueue(queue, queued)
    if #queue == 0 then return end

    local fns = {}
    for i = 1, #queue do
        fns[i] = queue[i]
    end
    wipe(queue)
    wipe(queued)
    -- One erroring callback must not strand the ones queued behind it
    for i = 1, #fns do
        Core:SafeCall(fns[i])
    end
end

function Restricted:PLAYER_REGEN_DISABLED()
    lockdown = true
    self:SendMessage('NRSKNUI_COMBAT_CHANGED', true)
end

function Restricted:PLAYER_REGEN_ENABLED()
    lockdown = false

    RunQueue(combatQueue, queuedFns)

    self:SendMessage('NRSKNUI_COMBAT_CHANGED', false)
end

-- IsEncounterInProgress lags ENCOUNTER_START and ENCOUNTER_END, this doesn't
function Restricted:ENCOUNTER_STATE_CHANGED(_, isInProgress)
    SetEncounter(isInProgress)
end

-- Hearthing out of a pull is the one way to leave without an ENCOUNTER_END
function Restricted:PLAYER_ENTERING_WORLD()
    SetEncounter(IsEncounterInProgress())
end

function Restricted:ADDON_RESTRICTION_STATE_CHANGED(_, restrictionType, state)
    -- Activating and Active both count as on, only Inactive is off
    active[TYPE_NAMES[restrictionType]] = state ~= RestrictionInactive
    Recompute()

    -- Chat lockdown has no event of its own, so every restriction change looks again
    if not InChatMessagingLockdown() then
        RunQueue(chatQueue, chatQueuedFns)
    end
end

function Restricted:OnEnable()
    -- Seed from the live state so an encounter or M+ already on at a reload is caught
    for i, name in pairs(TYPE_NAMES) do
        active[name] = GetAddOnRestrictionState(i) ~= RestrictionInactive
    end

    lockdown = InCombatLockdown()
    inEncounter = IsEncounterInProgress()
    Recompute()

    self:RegisterEvent('ADDON_RESTRICTION_STATE_CHANGED')
    self:RegisterEvent('ENCOUNTER_STATE_CHANGED')
    self:RegisterEvent('PLAYER_ENTERING_WORLD')
    self:RegisterEvent('PLAYER_REGEN_DISABLED')
    self:RegisterEvent('PLAYER_REGEN_ENABLED')
end

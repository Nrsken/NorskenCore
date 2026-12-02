---@class NorskenCore
local Core = select(2, ...)

local UnitIsPlayerControlledOrGroupMember = UnitIsPlayerControlledOrGroupMember
---@type fun(unit: UnitToken, target: UnitToken, canAssistImmunePC: boolean?, canAssistUninteractable: boolean?): boolean
local UnitCanAssist = UnitCanAssist
local UnitIsVisible = UnitIsVisible
local CreateFrame = CreateFrame
local CopyTable = CopyTable
local GetTime = GetTime
local huge = math.huge
local ipairs = ipairs
local Mixin = Mixin
local pairs = pairs

local After = C_Timer.After

local CustomAuraContainerAuraProcessingPolicy = CustomAuraContainerAuraProcessingPolicy
local CustomAuraContainerLayoutDefaults = CustomAuraContainerLayoutDefaults
local AuraContainerSortDirection = AuraContainerSortDirection
local AuraContainerSortMethod = AuraContainerSortMethod
local AuraFilters = AuraUtil.AuraFilters

-- An empty include map matches nothing, even on units where a filter string fails
local NEVER_MATCH_CANDIDATES = { includeDispelTypes = {} }

-- The element options a flow layout table takes
local LAYOUT_OPTIONS = {
    'elementSpacing', 'lineSpacing', 'groupSpacing', 'groupLineSpacing',
    'forceNewLine', 'elementWidth', 'elementHeight',
}

-- Every container frame:CreateAuraContainer makes gets these
local ContainerMixin = {}

---@type table<NorskenCore.AuraContainer, true>
local enchantContainers = {}

-- Defined with the watchers in the unit gate
local SampleWatcher

-- A group or enchant layout padded with the container's element-wide defaults, a copy
-- so a caller's table can be passed again after those defaults change
---@generic L : NorskenCore.AuraGroupLayout
---@param container NorskenCore.AuraContainer
---@param layout L?
---@return L
local function ResolveLayout(container, layout)
    local resolved = {}
    if layout then
        for key, value in pairs(layout) do
            resolved[key] = value
        end
    end
    for _, key in ipairs(LAYOUT_OPTIONS) do
        if resolved[key] == nil then
            resolved[key] = container._options[key]
        end
    end

    return resolved
end

-- A group or slot without its own sort takes the container's
---@param container NorskenCore.AuraContainer
---@param options NorskenCore.AuraNativeOptions
local function ResolveDisplayOptions(container, options)
    options.sortMethod = options.sortMethod or container._options.sortMethod
    options.sortDirection = options.sortDirection or container._options.sortDirection
end

-- Which identity verdict a spellID list hangs on, nil when the client never voids it
---@param filterString string
---@param candidateFilters NorskenCore.AuraCandidateFilters?
---@return boolean?
local function ResolveIdentityDependence(filterString, candidateFilters)
    if not Core.AuraFilterCompiler:HasSpellIDCandidates(candidateFilters) then return nil end

    local anySecret = false
    for spellId in pairs(candidateFilters.includeSpellIDs) do
        if Core:IsSpellAuraSecret(spellId) then
            anySecret = true
            break
        end
    end
    if not anySecret then return nil end

    for component in filterString:gmatch('[^| ]+') do
        if component == AuraFilters.Helpful then return true end
        if component == AuraFilters.Harmful then return false end
    end

    return nil
end

-- A bare base token has nothing the client can drop
---@param filterString string
---@return boolean
local function IsFilterStringNarrowing(filterString)
    local seen = false
    for _ in filterString:gmatch('[^| ]+') do
        if seen then return true end
        seen = true
    end

    return false
end

-- Mirrors CanApplyIdentityCandidateFilters in Blizzard_AuraContainerUtil.lua, which voids
-- spellID lists for debuffs on units we can help and buffs on the rest, bar group members
---@param container NorskenCore.AuraContainer
---@param identity boolean? this display's ResolveIdentityDependence verdict
---@param assistOnly boolean? the display belongs on units the player can help, whatever it matches
---@param narrowing boolean? this display's IsFilterStringNarrowing verdict
---@return boolean
local function IsGated(container, identity, assistOnly, narrowing)
    if narrowing and container._unitInvisible then return true end
    if assistOnly and container._unitCanAssist == false then return true end
    if identity == nil then return false end
    if identity == true and container._unitAlwaysHelpful then return false end
    if container._unitCanAssist == nil then return false end

    return identity ~= container._unitCanAssist
end

---@param container NorskenCore.AuraContainer
---@param slot number
---@return number
local function ResolveMaxFrameCount(container, slot)
    if container._parkedSlots[slot] then
        return 0
    end

    if IsGated(container, container._groupIdentity[slot], nil, container._groupNarrowing[slot]) then
        return 0
    end

    return container._options.maxFrameCount or huge
end

-- The one writer of a group's frame cap, so the value it caches can't go stale
---@param container NorskenCore.AuraContainer
---@param slot number
---@param key string
local function PushGroupCap(container, slot, key)
    local cap = ResolveMaxFrameCount(container, slot)
    local pushed = container._groupCaps

    if pushed[slot] == cap then return end
    pushed[slot] = cap

    container:SetAuraGroupMaxFrameCount(key, cap)
end

-- The one writer of a slot's candidates, as PushGroupCap is of a group's cap
-- Never the filter string, which the client stops honoring on units it can't see
---@param container NorskenCore.AuraContainer
---@param index number
---@param key string
local function PushSlotCandidates(container, index, key)
    local filters = NEVER_MATCH_CANDIDATES
    if container._slotShown[index] and
        not IsGated(container, container._slotIdentity[index], container._slotAssistOnly[index], container._slotNarrowing[index]) then
        -- Nil when the slot filters on tokens alone
        filters = container._slotCandidates[index]
    end

    local pushed = container._slotPushed
    if pushed[index] == filters then return end
    pushed[index] = filters

    container:SetAuraSlotCandidateFilters(key, filters)
end

-- Sticky, so it can only ever over-read
---@param container NorskenCore.AuraContainer
local function MarkNeedsAssist(container)
    if container._needsAssist then return end
    container._needsAssist = true

    local watcher = container._gateWatcher
    if not watcher then return end

    watcher.assistCount = watcher.assistCount + 1
    if watcher.canAssist == nil then -- Never sampled before now
        SampleWatcher(watcher)
    end
end

-- Sticky, as above
---@param container NorskenCore.AuraContainer
local function MarkNeedsVisible(container)
    if container._needsVisible then return end
    container._needsVisible = true

    local watcher = container._gateWatcher
    if not watcher then return end

    watcher.visibleCount = watcher.visibleCount + 1
    SampleWatcher(watcher)
end

-- Whether a spellID list here can be voided, watching canAssist if so
---@param container NorskenCore.AuraContainer
---@param identities table<number, boolean>
---@param index number
---@param filter string
---@param candidates NorskenCore.AuraCandidateFilters?
local function TrackIdentity(container, identities, index, filter, candidates)
    identities[index] = ResolveIdentityDependence(filter, candidates)
    if identities[index] ~= nil then
        MarkNeedsAssist(container)
    end
end

---@param container NorskenCore.AuraContainer
---@param narrowings table<number, true>
---@param index number
---@param filter string
local function TrackNarrowing(container, narrowings, index, filter)
    narrowings[index] = IsFilterStringNarrowing(filter) or nil
    if narrowings[index] then
        MarkNeedsVisible(container)
    end
end

-- Layout --

-- Element-wide defaults copied onto the container, a group's own options override them
local ELEMENT_OPTIONS = { 'maxFrameCount', 'sortMethod', 'sortDirection', 'hidePermanent' }
for _, key in ipairs(LAYOUT_OPTIONS) do
    ELEMENT_OPTIONS[#ELEMENT_OPTIONS + 1] = key
end

---Everything the native container lets us change, at creation and after
---@param self NorskenCore.AuraContainer
---@param config NorskenCore.AuraContainerConfig
function ContainerMixin.ApplyLayout(self, config)
    local defaults = CustomAuraContainerLayoutDefaults
    local pad = config.padding or 0
    local horizontalGrowth = config.horizontalGrowthDirection or defaults.horizontalGrowthDirection
    local verticalGrowth = config.verticalGrowthDirection or defaults.verticalGrowthDirection

    self:SetFlowLayoutAxis(config.layoutAxis or defaults.axis)
    self:SetFlowLayoutAnchorPoint(config.anchorPoint or defaults.anchorPoint)
    self:SetFlowLayoutGrowthDirection(horizontalGrowth, verticalGrowth)
    self:SetFlowLayoutPadding(config.paddingLeft or pad, config.paddingRight or pad, config.paddingTop or pad, config.paddingBottom or pad)
    self:SetFlowLayoutMaximumLineSize(config.maximumLineSize) -- Nil means unbounded

    for _, key in ipairs(ELEMENT_OPTIONS) do
        self._options[key] = config[key]
    end
    self._options.sortMethod = config.sortMethod or AuraContainerSortMethod.ExpirationOnly
    self._options.sortDirection = config.sortDirection or AuraContainerSortDirection.Normal

    for slot, key in ipairs(self._groupKeys) do
        self:SetAuraGroupLayout(key, ResolveLayout(self, nil))
        PushGroupCap(self, slot, key)
        self:SetAuraGroupSortMethod(key, self._options.sortMethod, self._options.sortDirection)
    end
end

-- Groups --

---@param container NorskenCore.AuraContainer
---@param binding NorskenCore.AuraBinding
local function SyncBinding(container, binding)
    local branches = Core:GetTriggerBranches(binding.trigger)

    for index, branch in ipairs(branches) do
        container:EnsureProcessAuraPolicy(branch.candidateFilters)

        local key = binding.keys[index]
        if key then
            container:SetAuraGroupFilterString(key, branch.filterString)
            container:SetAuraGroupCandidateFilters(key, branch.candidateFilters)
        else
            -- AddGroup mutates the options it is given, so each group gets its own copy
            local groupOptions = CopyTable(binding.options)
            groupOptions.candidateFilters = branch.candidateFilters
            -- The game hands initializeFrame only the button, so a per-trigger caller is told which
            local initializeBranch = groupOptions.initializeBranchFrame
            groupOptions.initializeBranchFrame = nil
            if initializeBranch then
                ---@param button NorskenCore.AuraButton
                groupOptions.initializeFrame = function(button) initializeBranch(button, index) end
            end
            binding.keys[index], binding.slots[index] = container:AddGroup(branch.filterString, groupOptions)
        end

        local slot = binding.slots[index]
        TrackIdentity(container, container._groupIdentity, slot, branch.filterString, branch.candidateFilters)
        TrackNarrowing(container, container._groupNarrowing, slot, branch.filterString)
        container._parkedSlots[slot] = nil
        PushGroupCap(container, slot, binding.keys[index])
    end

    for index = #branches + 1, #binding.keys do
        container._parkedSlots[binding.slots[index]] = true
        PushGroupCap(container, binding.slots[index], binding.keys[index])
    end
end

---Register a group of auras, can be called multiple times
---@param self NorskenCore.AuraContainer
---@param filter string aura filter string ('HELPFUL', 'HARMFUL', ...)
---@param options NorskenCore.AuraGroupOptions
---@return string key
---@return number slot
function ContainerMixin.AddGroup(self, filter, options)
    options.maxFrameCount = options.maxFrameCount or self._options.maxFrameCount
    options.layout = ResolveLayout(self, options.layout)
    ResolveDisplayOptions(self, options)

    local slot = #self._groupKeys + 1
    local key = self:GetDebugName() .. 'Group' .. slot
    self:AddAuraGroup(key, filter, options)

    -- Kept so ApplyLayout can re-push each group's settings without the caller's keys
    self._groupKeys[slot] = key
    TrackIdentity(self, self._groupIdentity, slot, filter, options.candidateFilters)
    TrackNarrowing(self, self._groupNarrowing, slot, filter)

    -- A group added while its gate is shut would otherwise come up live
    PushGroupCap(self, slot, key)

    return key, slot
end

---Register an inline trigger, one group per branch, can be called multiple times
---@param self NorskenCore.AuraContainer
---@param trigger (NorskenCore.AuraTrigger|string)?
---@param options NorskenCore.AuraFilteredGroupOptions copied for each branch's group
---@return string[]
function ContainerMixin.AddFilteredGroup(self, trigger, options)
    ---@class NorskenCore.AuraBinding
    ---@field trigger (NorskenCore.AuraTrigger|string)?
    ---@field keys string[]
    ---@field slots number[]
    ---@field options NorskenCore.AuraFilteredGroupOptions
    local binding = { trigger = trigger, keys = {}, slots = {}, options = options }
    self._filterBindings[#self._filterBindings + 1] = binding

    SyncBinding(self, binding)

    return binding.keys
end

---Turn on the ProcessAura policy when a filter asks to match on processedAuraType
---@param self NorskenCore.AuraContainer
---@param candidateFilters NorskenCore.AuraCandidateFilters?
function ContainerMixin.EnsureProcessAuraPolicy(self, candidateFilters)
    if not (candidateFilters and candidateFilters.processedAuraType) then return end
    if self._processAuraPolicy then return end

    self:SetAuraProcessingPolicy(CustomAuraContainerAuraProcessingPolicy.ProcessAura, self._processAuraPolicyOptions)
    self._processAuraPolicy = true
end

---Reapply every binding registered through :AddFilteredGroup
---@param self NorskenCore.AuraContainer
function ContainerMixin.ReapplyFilters(self)
    if not self._filterBindings[1] then return end

    Core:RunWhenSafe(function()
        for _, binding in ipairs(self._filterBindings) do
            SyncBinding(self, binding)
        end
        -- A spellID list new to this container has no verdict yet, so it would show unfiltered
        if self:UpdateUnitGate() then
            self:UpdateAllAuras()
        end
    end)
end

---Point every :AddFilteredGroup binding at another trigger and reapply
---Used when the GUI edits or replaces the trigger a display runs
---@param self NorskenCore.AuraContainer
---@param trigger (NorskenCore.AuraTrigger|string)?
function ContainerMixin.RebindFilteredGroups(self, trigger)
    for _, binding in ipairs(self._filterBindings) do
        binding.trigger = trigger
    end

    self:ReapplyFilters()
end

-- Slots --

---Register a single-aura slot, can be called multiple times
---@param self NorskenCore.AuraContainer
---@param filter string aura filter string
---@param options NorskenCore.AuraSlotOptions
---@return NorskenCore.SecretAuraButton? slot initializeFrame hands over the real one
---@return string key
---@return number index
function ContainerMixin.AddSlot(self, filter, options)
    -- Ours rather than the client's, so it comes back out before the table crosses over
    local assistOnly = options.assistOnly
    options.assistOnly = nil

    self:EnsureProcessAuraPolicy(options.candidateFilters)
    ResolveDisplayOptions(self, options)

    local index = #self._slotKeys + 1
    local key = self:GetDebugName() .. 'Slot' .. index

    self._slotKeys[index] = key
    self._slotFilters[index] = filter
    self._slotCandidates[index] = options.candidateFilters
    self._slotShown[index] = true
    self._slotAssistOnly[index] = assistOnly or nil
    TrackIdentity(self, self._slotIdentity, index, filter, options.candidateFilters)
    if assistOnly then
        MarkNeedsAssist(self)
    end
    TrackNarrowing(self, self._slotNarrowing, index, filter)

    local slot = self:AddAuraSlot(key, filter, options)

    -- AddAuraSlot has just installed these
    self._slotPushed[index] = options.candidateFilters

    -- A slot added while its gate is shut would otherwise come up live
    PushSlotCandidates(self, index, key)

    return slot, key, index
end

---A slot's own candidates, which the gate and SetSlotShown can still override
---@param self NorskenCore.AuraContainer
---@param index number the third return of :AddSlot
---@param candidateFilters NorskenCore.AuraCandidateFilters?
function ContainerMixin.SetSlotCandidates(self, index, candidateFilters)
    local key = self._slotKeys[index]
    if not key then return end

    self:EnsureProcessAuraPolicy(candidateFilters)
    self._slotCandidates[index] = candidateFilters
    -- New candidates can bring a spellID list the gate wasn't watching
    TrackIdentity(self, self._slotIdentity, index, self._slotFilters[index], candidateFilters)
    PushSlotCandidates(self, index, key)
end

---Point a slot at another filter string and the game keeps its button
---@param self NorskenCore.AuraContainer
---@param index number the third return of :AddSlot
---@param filter string
function ContainerMixin.SetSlotFilterString(self, index, filter)
    local key = self._slotKeys[index]
    if not key or self._slotFilters[index] == filter then return end

    self._slotFilters[index] = filter
    self:SetAuraSlotFilterString(key, filter)
    TrackNarrowing(self, self._slotNarrowing, index, filter)
    -- Whether a spellID list is voided hangs on helpful or harmful
    TrackIdentity(self, self._slotIdentity, index, filter, self._slotCandidates[index])
    PushSlotCandidates(self, index, key)
end

---Show or hide a slot, which the gate can still override
---@param self NorskenCore.AuraContainer
---@param index number the third return of :AddSlot
---@param shown boolean
function ContainerMixin.SetSlotShown(self, index, shown)
    local key = self._slotKeys[index]
    if not key then return end

    self._slotShown[index] = shown
    PushSlotCandidates(self, index, key)
end

-- Unit gate --

local UNIT_GATE_EVENTS = {
    'UNIT_FLAGS', 'UNIT_TARGETABLE_CHANGED',
    'UNIT_FACTION', -- The canAssist axis, UNIT_FLAGS alone misses reaction changes
    'UNIT_IN_RANGE_UPDATE', 'UNIT_DISTANCE_CHECK_UPDATE',
    'UNIT_PHASE', 'UNIT_AREA_CHANGED',
    'UNIT_NAME_UPDATE' -- Fires when the client learns a unit, the nearest entering-visibility signal
}

local GATE_EVENTS = {
    'PLAYER_ENTERING_WORLD', 'ZONE_CHANGED_NEW_AREA', -- Visibility
    'GROUP_ROSTER_UPDATE',                            -- UnitIsPlayerControlledOrGroupMember
    'ZONE_CHANGED', 'ZONE_CHANGED_INDOORS',
    'PARTY_MEMBER_ENABLE', 'PARTY_MEMBER_DISABLE',
    'PLAYER_FLAGS_CHANGED',
    'CINEMATIC_START', 'CINEMATIC_STOP', 'PLAY_MOVIE', 'STOP_MOVIE', -- No UNIT_* event marks either edge
    'PLAYER_DEAD', 'PLAYER_ALIVE', 'PLAYER_UNGHOST'                  -- Quieter than the UNIT_HEALTH other units need
}

-- Item enchants need a re-push after a loading screen, which outlasts a frame
local SETTLE_EVENTS = {
    PLAYER_ENTERING_WORLD = true
}

local SETTLE_DELAY = 0.5

-- A container listens to UNIT_AURA for its token only, never to who the token points at
local UNIT_CHANGED_EVENTS = {
    target = 'PLAYER_TARGET_CHANGED',
    focus = 'PLAYER_FOCUS_CHANGED',
}

---@class NorskenCore.AuraGateWatcher : Frame
---@field unit string
---@field containers table<NorskenCore.AuraContainer, true>
---@field count number
---@field assistCount number
---@field visibleCount number
---@field canAssist boolean?
---@field alwaysHelpful boolean?
---@field invisible true?
---@field sampled number?
---@field events NorskenCore.EventOwner
---@field onEvent fun(event: string)

-- One watcher per unit token, as a unit frame's four containers all want the same verdict
---@type table<string, NorskenCore.AuraGateWatcher>
local watchers = {}
local globalWatcher
local globalEvents = Core:EmbedEvents({})

---@param container NorskenCore.AuraContainer
---@param watcher NorskenCore.AuraGateWatcher
---@return boolean changed
local function ApplyGate(container, watcher)
    local canAssist, alwaysHelpful, invisible
    if container._needsAssist then
        canAssist = watcher.canAssist
        alwaysHelpful = watcher.alwaysHelpful
    end
    if container._needsVisible then
        invisible = watcher.invisible
    end

    if container._unitCanAssist == canAssist and container._unitAlwaysHelpful == alwaysHelpful
        and container._unitInvisible == invisible then
        return false
    end

    container._unitCanAssist = canAssist
    container._unitAlwaysHelpful = alwaysHelpful
    container._unitInvisible = invisible

    for slot, key in ipairs(container._groupKeys) do
        PushGroupCap(container, slot, key)
    end
    for index, key in ipairs(container._slotKeys) do
        PushSlotCandidates(container, index, key)
    end

    return true
end

---@param watcher NorskenCore.AuraGateWatcher
function SampleWatcher(watcher)
    watcher.sampled = GetTime()

    if watcher.assistCount > 0 then
        -- Both reads mirror CanApplyIdentityCandidateFilters, including its two canAssist overrides
        watcher.canAssist = UnitCanAssist('player', watcher.unit, true, true)
        watcher.alwaysHelpful = UnitIsPlayerControlledOrGroupMember(watcher.unit) or nil
    else
        watcher.canAssist = nil
        watcher.alwaysHelpful = nil
    end

    watcher.invisible = watcher.visibleCount > 0 and not UnitIsVisible(watcher.unit) or nil
end

-- Re-read the unit and push the result to every container on it
---@param watcher NorskenCore.AuraGateWatcher
local function RefreshWatcher(watcher)
    if not watcher.unit then return end
    SampleWatcher(watcher)

    -- UNIT_FLAGS and friends fire constantly in group content but almost never move the verdict
    for container in pairs(watcher.containers) do
        if ApplyGate(container, watcher) then
            container:UpdateAllAuras()
        end
    end
end

local function RefreshAll()
    for _, watcher in pairs(watchers) do
        if watcher.count > 0 then
            RefreshWatcher(watcher)
        end
    end
end

local function SettleAll()
    RefreshAll()

    -- Item enchants sit outside the gate and would stay dead after a loading screen
    for container in pairs(enchantContainers) do
        container:UpdateAllAuras()
    end
end

local settling = false

local function SettleLate()
    settling = false
    SettleAll()
end

---@param watcher NorskenCore.AuraGateWatcher
---@param event string
local function OnGateEvent(watcher, event)
    if event ~= UNIT_CHANGED_EVENTS[watcher.unit] then
        RefreshWatcher(watcher)
        return
    end

    -- Another unit now, so every container redraws whether or not the verdict moved
    SampleWatcher(watcher)
    for container in pairs(watcher.containers) do
        ApplyGate(container, watcher)
        container:UpdateAllAuras()
    end
end

---@param event string
local function OnGlobalGateEvent(event)
    RefreshAll()

    -- Next frame and again after SETTLE_DELAY, since a load screen outlasts a frame
    if SETTLE_EVENTS[event] then
        globalWatcher:NCScheduleUpdate()
        if not settling then
            settling = true
            After(SETTLE_DELAY, SettleLate)
        end
    end
end

---@param watcher NorskenCore.AuraGateWatcher
local function RegisterWatcher(watcher)
    local unit = watcher.unit

    -- A container's unit can come from a save, which the hub would error on
    if not Core:IsValidUnitToken(unit) then return end

    -- The player's own flags move another unit's verdict too
    local events = watcher.events
    for _, event in ipairs(UNIT_GATE_EVENTS) do
        events:RegisterUnitEvent(event, unit, watcher.onEvent)
        if unit ~= 'player' then
            events:RegisterUnitEvent(event, 'player', watcher.onEvent)
        end
    end

    local changed = UNIT_CHANGED_EVENTS[unit]
    if changed then
        events:RegisterEvent(changed, watcher.onEvent)
    end
end

-- Built on first use
---@param unit string
---@return NorskenCore.AuraGateWatcher watcher
local function GetWatcher(unit)
    local existing = watchers[unit]
    if existing then
        return existing
    end

    ---@type NorskenCore.AuraGateWatcher
    local watcher = CreateFrame('Frame')
    watcher.unit = unit
    watcher.containers = {}
    watcher.count = 0
    watcher.assistCount = 0
    watcher.visibleCount = 0
    watcher.events = Core:EmbedEvents({})
    watcher.onEvent = function(event) OnGateEvent(watcher, event) end
    watcher:NCSetScheduledUpdate(RefreshWatcher)
    watchers[unit] = watcher

    if not globalWatcher then
        globalWatcher = CreateFrame('Frame')
        globalWatcher:NCSetScheduledUpdate(RefreshAll)
        for _, event in ipairs(GATE_EVENTS) do
            globalEvents:RegisterEvent(event, OnGlobalGateEvent)
        end
    end

    return watcher
end

---@param container NorskenCore.AuraContainer
local function UnwatchUnit(container)
    local current = container._gateWatcher
    if not current then return end

    container._gateWatcher = nil
    current.containers[container] = nil
    current.count = current.count - 1
    if container._needsAssist then
        current.assistCount = current.assistCount - 1
    end
    if container._needsVisible then
        current.visibleCount = current.visibleCount - 1
    end

    -- Frames cannot be destroyed, so an idle watcher is kept for reuse but stops listening
    if current.count == 0 then
        current.events:UnregisterAllUnitEvents()
        current.events:UnregisterAllEvents()
    end
end

-- Drops the watcher the container was on
---@param container NorskenCore.AuraContainer
---@param unit string
---@return NorskenCore.AuraGateWatcher watcher
local function WatchUnit(container, unit)
    UnwatchUnit(container)

    local watcher = GetWatcher(unit)
    if watcher.count == 0 then
        RegisterWatcher(watcher)
    end

    watcher.containers[container] = true
    watcher.count = watcher.count + 1
    if container._needsAssist then
        watcher.assistCount = watcher.assistCount + 1
    end
    if container._needsVisible then
        watcher.visibleCount = watcher.visibleCount + 1
    end
    container._gateWatcher = watcher

    SampleWatcher(watcher)

    return watcher
end

---Reapply this container's gate for its current unit
---@param self NorskenCore.AuraContainer
---@return boolean changed true when the verdict moved and the filters were reapplied
function ContainerMixin.UpdateUnitGate(self)
    local unit = self:GetUnit()
    if not unit then return false end

    local watcher = self._gateWatcher
    if not watcher or watcher.unit ~= unit then
        watcher = WatchUnit(self, unit)
    elseif watcher.sampled ~= GetTime() then
        -- Once per frame, however many containers on the unit ask
        SampleWatcher(watcher)
    end

    return ApplyGate(self, watcher)
end

---Stop gating a parked container until the next UpdateUnitGate
---@param self NorskenCore.AuraContainer
function ContainerMixin.StopUnitGate(self)
    UnwatchUnit(self)
end

-- Item enchants --

---Register a temporary weapon-enchant frame (main/off-hand)
---@param self NorskenCore.AuraContainer
---@param slot number an AuraContainerItemEnchantmentSlot
---@param options NorskenCore.AuraEnchantOptions
---@return NorskenCore.SecretAuraButton? enchant
function ContainerMixin.AddItemEnchant(self, slot, options)
    if options.hidePermanent == nil then
        options.hidePermanent = self._options.hidePermanent
    end

    enchantContainers[self] = true

    return self:AddItemEnchantment(slot, options)
end

---The item-enchant group's flow layout, padded with the container's layout defaults
---@param self NorskenCore.AuraContainer
---@param options NorskenCore.AuraEnchantLayout? layout overrides
function ContainerMixin.SetItemEnchantLayout(self, options)
    self:SetItemEnchantmentLayout(ResolveLayout(self, options))
end

-- Container --

---@param self Frame
---@param config NorskenCore.AuraContainerConfig
---@return NorskenCore.AuraContainer container
local function CreateAuraContainer(self, config)
    local container = Mixin(CreateFrame('AuraContainer', nil, self, 'CustomAuraContainerTemplate'), ContainerMixin)

    -- Kept addon-side, the container's own copy lives in the restricted environment
    container._processAuraPolicyOptions = config.processAuraPolicyOptions

    -- The last values PushGroupCap and PushSlotCandidates pushed, so a repeat stays addon-side
    container._groupCaps = {}
    container._slotPushed = {}

    container._options = {}
    container._filterBindings = {}
    container._groupKeys = {}
    container._groupIdentity = {}
    container._groupNarrowing = {}
    container._parkedSlots = {}
    container._slotKeys = {}
    container._slotFilters = {}
    container._slotCandidates = {}
    container._slotShown = {}
    container._slotIdentity = {}
    container._slotNarrowing = {}
    container._slotAssistOnly = {}

    container:ApplyLayout(config)

    local policy = config.auraProcessingPolicy
    if policy then
        local isProcessAura = policy == CustomAuraContainerAuraProcessingPolicy.ProcessAura
        container:SetAuraProcessingPolicy(policy, isProcessAura and config.processAuraPolicyOptions or nil)
        container._processAuraPolicy = isProcessAura
    end

    if config.itemEnchantmentSortMethod then
        container:SetItemEnchantmentSortMethod(config.itemEnchantmentSortMethod, config.itemEnchantmentSortDirection or AuraContainerSortDirection.Normal)
    end

    return container
end

Core:InjectAPI(CreateFrame('Frame'), { CreateAuraContainer = CreateAuraContainer })
Core:InjectAPI(CreateFrame('Button'), { CreateAuraContainer = CreateAuraContainer })

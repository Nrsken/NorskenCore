---@class NorskenCore
local Core = select(2, ...)

--[[
# NewAuraCounter

How many enemy nameplates have a debuff out of how many there are, whose count is secret but can be shown

## Example

local counter = addon:NewAuraCounter(textHost, function(counter)
    local total, dotted = counter:GetCount()
    if total > 0 then text:SetFormattedText('%.0f/%d', dotted, total) else text:SetText('') end
end)
counter:SetCount({ [703] = true }, true, 'group')
counter:Prepare()
]]

local UnitPlayerOrPetInParty = UnitPlayerOrPetInParty
local UnitPlayerOrPetInRaid = UnitPlayerOrPetInRaid
local UnitAffectingCombat = UnitAffectingCombat
local UnitThreatSituation = UnitThreatSituation
local debugprofilestop = debugprofilestop
local InCombatLockdown = InCombatLockdown
local issecretvalue = issecretvalue
local UnitCanAttack = UnitCanAttack
local CreateFrame = CreateFrame
local strmatch = string.match
local UnitExists = UnitExists
local tconcat = table.concat
local tremove = table.remove
local IsInGroup = IsInGroup
local tonumber = tonumber
local UIParent = UIParent
local sort = table.sort
local ipairs = ipairs
local abs = math.abs
local Mixin = Mixin
local pairs = pairs
local next = next

local FlowDirection = AnchorUtil.FlowDirection
local AuraFilters = AuraUtil.AuraFilters

local UNIT_COUNT = 40

-- How much wider a nameplate's container gets with the debuff on it
local STRIDE = 200

---@alias NorskenCore.AuraCountMode 'all'|'player'|'group'

---@class NorskenCore.AuraCountSpan : Frame
---@field block Frame

-- A container per nameplate side by side, so the row's width is the count
---@class NorskenCore.AuraCountRow
---@field key string
---@field mode NorskenCore.AuraCountMode
---@field filter string
---@field candidates NorskenCore.AuraCandidateFilters
---@field sensors NorskenCore.AuraContainer[] by nameplate number
---@field step number how far its build is
---@field ready boolean
---@field holders number the counters set to it
---@field total number the enemies its frames were last placed for
---@field count Frame? as wide as the count
---@field span NorskenCore.AuraCountSpan? grows once every enemy has the debuff

---@class NorskenCore.AuraCounter : Frame
---@field _onUpdate fun(counter: NorskenCore.AuraCounter)
---@field _key string?
---@field _mode NorskenCore.AuraCountMode
---@field _filter string
---@field _spellIDs table<number, true>
---@field _row NorskenCore.AuraCountRow?
---@field _color number[]
---@field _fullColor number[]?
---@field _channels Frame[]? as wide as the red, green and blue
---@field _placedTotal number? what its channels were last placed for
local CounterMixin = {}

-- The visible counters on each row, a row without any is parked
local active = {} ---@type table<NorskenCore.AuraCountRow, table<NorskenCore.AuraCounter, true>>

-- Enemies --

local MODES = { 'all', 'player', 'group' } ---@type NorskenCore.AuraCountMode[]

local events = Core:EmbedEvents({})
local listening = false
local followed = false -- Someone listens to NameplateEnemies

local driver = CreateFrame('Frame')
driver:Hide()

local counted = { all = {}, player = {}, group = {} } ---@type table<NorskenCore.AuraCountMode, table<number, boolean>>
local totals = { all = 0, player = 0, group = 0 } ---@type table<NorskenCore.AuraCountMode, number>

-- The nameplates up by number, true until one that can hold another enemy is read
-- All are read every update, as no event is sure to come when the group's enemies change
local plates = {} ---@type table<number, boolean>

for index = 1, UNIT_COUNT do
    for _, mode in ipairs(MODES) do
        counted[mode][index] = false
    end
end

---@param member string
---@param unit string
---@return boolean
local function HasThreat(member, unit)
    local threat = UnitThreatSituation(member, unit)
    return not issecretvalue(threat) and threat ~= nil
end

---@param unit string
---@return boolean all, boolean player, boolean group
local function ReadEnemy(unit)
    if not UnitCanAttack('player', unit) then
        return false, false, false
    end
    if not UnitAffectingCombat(unit) then
        return true, false, false
    end

    -- Threat tells our enemies from the ones someone else is fighting
    if HasThreat('player', unit) then
        return true, true, true
    end
    if not IsInGroup() then
        return true, false, false
    end

    -- The group's threat reads nil until the player fights the enemy too
    local target = unit .. 'target'
    if UnitPlayerOrPetInParty(target) or UnitPlayerOrPetInRaid(target) then
        return true, false, true
    end
    for member in Core:IterateGroupUnits() do
        if HasThreat(member, unit) then
            return true, false, true
        end
    end
    return true, false, false
end

local verdict = {} ---@type table<NorskenCore.AuraCountMode, boolean>

---@return boolean changed a container has to lay out again
---@return boolean moved a total isn't what it was
local function ReadEnemies()
    local changed, moved = false, false
    for index, renewed in pairs(plates) do
        local unit = 'nameplate' .. index
        if UnitExists(unit) then
            plates[index] = false
            verdict.all, verdict.player, verdict.group = ReadEnemy(unit)
        else
            plates[index] = nil
            verdict.all, verdict.player, verdict.group = false, false, false
        end

        for row in pairs(active) do
            local counts, did = verdict[row.mode], counted[row.mode][index]
            if row.ready and counts ~= did then
                row.sensors[index]:SetEnabled(counts)
                changed = true
            elseif row.ready and counts and renewed then
                row.sensors[index]:UpdateAllAuras()
                changed = true
            end
        end

        for _, mode in ipairs(MODES) do
            local counts, did = verdict[mode], counted[mode][index]
            if counts ~= did then
                counted[mode][index] = counts
                totals[mode] = totals[mode] + (counts and 1 or -1)
                moved = true
            end
        end
    end
    return changed, moved
end

---@param unit string
local function OnPlateAdded(_, unit)
    local index = tonumber(strmatch(unit, '^nameplate(%d+)$'))
    if not index then return end

    plates[index] = true
    driver:Show()
end

local function StartListening()
    if listening then return end

    listening = true
    events:RegisterEvent('NAME_PLATE_UNIT_ADDED', OnPlateAdded)
    for index = 1, UNIT_COUNT do
        plates[index] = true
    end
    driver:Show()
    ReadEnemies()
end

local function StopListening()
    if followed or next(active) ~= nil then return end

    listening = false
    events:UnregisterAllEvents()
    driver:Hide()
end

---Changed() once any mode's total isn't what it was, while someone listens
---@class NorskenCore.NameplateEnemies : CallbackHandler.Target
Core.NameplateEnemies = {}

local enemyCallbacks = LibStub('CallbackHandler-1.0'):New(Core.NameplateEnemies)

function enemyCallbacks.OnUsed()
    followed = true
    StartListening()
end

function enemyCallbacks.OnUnused()
    followed = false
    StopListening()
end

---How many enemy nameplates there are, kept up while someone listens to NameplateEnemies
---@param mode NorskenCore.AuraCountMode
---@return number
function Core:GetNameplateEnemies(mode)
    return totals[mode]
end

-- Measure --

-- Added to every width so a float just under a whole number still shows it
local ROUNDING = 0.25

local host ---@type Frame

-- Anchoring to an aura container needs the template
---@param parent Frame
---@return Frame
local function NewMeasure(parent)
    local frame = CreateFrame('Frame', nil, parent, 'DisableUntrustedLayoutScriptsTemplate')
    frame:SetHeight(1)
    return frame
end

---@param row NorskenCore.AuraCountRow
local function AddMeasures(row)
    local first, last = row.sensors[1], row.sensors[UNIT_COUNT]

    -- Each container is 1 wide without the debuff, which the left offset takes off again
    local count = NewMeasure(host)
    count:SetScale(STRIDE)
    count:SetPoint('LEFT', first, 'LEFT', UNIT_COUNT / STRIDE - ROUNDING, 0)
    count:SetPoint('RIGHT', last, 'RIGHT')
    row.count = count

    -- As wide as the row or one enemy short of all, whichever is wider
    local span = NewMeasure(host) --[[@as NorskenCore.AuraCountSpan]]
    span:SetPoint('LEFT', first, 'LEFT')
    span.block = NewMeasure(span)
    span.block:SetPoint('LEFT', first, 'LEFT')
    local reach = NewMeasure(span)
    reach:SetPoint('LEFT', first, 'LEFT')
    reach:SetPoint('RIGHT', last, 'RIGHT')
    row.span = span
end

-- The width of a row one enemy short of all
---@param total number
---@return number
local function ShortOfAll(total)
    return UNIT_COUNT + (total - 1) * STRIDE
end

-- A channel is its color's value wide until the span grows and the full color's after
---@param counter NorskenCore.AuraCounter
---@param row NorskenCore.AuraCountRow
local function PlaceChannels(counter, row)
    local span, short = row.span, ShortOfAll(row.total)
    counter._placedTotal = row.total
    for i, channel in ipairs(counter._channels) do
        local normal, full = counter._color[i] * 255, counter._fullColor[i] * 255
        channel:ClearAllPoints()
        if full == normal then
            channel:SetScale(1)
            channel:SetPoint('LEFT', host, 'LEFT')
            channel:SetWidth(normal + ROUNDING)
        else
            local scale = STRIDE / abs(full - normal)
            channel:SetScale(scale)
            if full > normal then
                channel:SetPoint('LEFT', span, 'LEFT', short / scale - normal - ROUNDING, 0)
                channel:SetPoint('RIGHT', span, 'RIGHT')
            else
                channel:SetPoint('LEFT', span, 'RIGHT')
                channel:SetPoint('RIGHT', span, 'LEFT', (short + STRIDE) / scale + full + ROUNDING, 0)
            end
        end
    end
end

---@param row NorskenCore.AuraCountRow
---@param counters table<NorskenCore.AuraCounter, true>
local function UpdateRow(row, counters)
    local total = totals[row.mode]
    if row.total ~= total then
        row.total = total
        if total > 0 then
            row.span.block:SetWidth(ShortOfAll(total))
        end
    end

    local measured = total == 0
    for counter in pairs(counters) do
        if counter._fullColor and not measured then
            local span = row.span
            span:SetIgnoringChildrenForBounds(false)
            span:SetSize(0.001, 0.001)
            span:ResizeToBoundsRect()
            span:SetIgnoringChildrenForBounds(true)
            measured = true
        end
        counter:_onUpdate()
    end
end

-- Update --

-- Nothing tells us a secret width changed, so shown counts are written this often
local INTERVAL = 0.1

-- A container lays out on its own next update, a count read before that is the old one
local SETTLE_FRAMES = 2

local sinceUpdate = 0
local settleFrames = 0

---@param self Frame
---@param elapsed number
local function OnUpdate(self, elapsed)
    if settleFrames > 0 then
        settleFrames = settleFrames - 1
        if settleFrames > 0 then return end
    else
        sinceUpdate = sinceUpdate + elapsed
        if sinceUpdate < INTERVAL then return end

        sinceUpdate = 0
        local changed, moved = ReadEnemies()
        if moved then
            enemyCallbacks:Fire('Changed')
        end
        if changed then
            settleFrames = SETTLE_FRAMES
            return
        end
    end

    local counting = false
    for row, counters in pairs(active) do
        if row.ready and (row.total > 0 or totals[row.mode] > 0) then
            UpdateRow(row, counters)
            counting = counting or row.total > 0
        end
    end
    -- The next nameplate shows it again
    if not counting and next(plates) == nil then
        self:Hide()
    end
end

driver:SetScript('OnUpdate', OnUpdate)

-- Parked rows follow no enemy
---@param row NorskenCore.AuraCountRow
---@param on boolean
local function SyncSensors(row, on)
    if not row.ready then return end

    local counts = counted[row.mode]
    for index, sensor in ipairs(row.sensors) do
        sensor:SetEnabled(on and counts[index])
    end
    settleFrames = SETTLE_FRAMES
    driver:Show()
end

-- Build --

-- Milliseconds a frame, a whole row at once takes over 20
local BUILD_BUDGET = 1
local GROUP_KEY = 'count'

local builder ---@type Frame
local builds = {} ---@type NorskenCore.AuraCountRow[]

---@param button NorskenCore.AuraButton
local function InitializeButton(button)
    button:SetMouseMotionEnabled(false)
end

---@param row NorskenCore.AuraCountRow
---@return boolean done
local function BuildStep(row)
    local step, sensors = row.step + 1, row.sensors
    row.step = step

    -- A row taken over from other settings has everything but their auras
    if row.count then
        sensors[step]:SetAuraGroupFilterString(GROUP_KEY, row.filter)
        sensors[step]:SetAuraGroupCandidateFilters(GROUP_KEY, row.candidates)
        return step == UNIT_COUNT
    end

    if step <= UNIT_COUNT then
        local sensor = CreateFrame('AuraContainer', nil, host, 'CustomAuraContainerTemplate')
        sensor:SetSize(1, 1)
        sensor:SetPoint('LEFT', sensors[step - 1] or host, step == 1 and 'LEFT' or 'RIGHT')
        sensor:SetFlowLayoutAnchorPoint('TOPLEFT')
        sensor:SetFlowLayoutGrowthDirection(FlowDirection.Right, FlowDirection.Down)
        sensor:SetEnabled(false)
        sensor:SetUnit('nameplate' .. step)
        sensors[step] = sensor
        return false
    end

    -- Last one first, as a container with a group can't be anchored to another any more
    sensors[UNIT_COUNT * 2 + 1 - step]:AddAuraGroup(GROUP_KEY, row.filter, {
        maxFrameCount = 1,
        candidateFilters = row.candidates,
        initializeFrame = InitializeButton,
        layout = { elementWidth = STRIDE + 1, elementHeight = 1 },
    })
    if step < UNIT_COUNT * 2 then
        return false
    end
    AddMeasures(row)
    return true
end

local function ResumeBuilds()
    builder:Show()
end

---@param self Frame
local function OnBuildUpdate(self)
    -- Aura containers are only made out of combat
    if InCombatLockdown() then
        self:Hide()
        Core:RunWhenSafe(ResumeBuilds)
        return
    end

    local start = debugprofilestop()
    while builds[1] do
        local row = builds[1]
        if row.holders == 0 or row.ready then
            tremove(builds, 1)
        elseif BuildStep(row) then
            tremove(builds, 1)
            row.ready = true
            SyncSensors(row, active[row] ~= nil)
        end
        if debugprofilestop() - start >= BUILD_BUDGET then return end
    end
    self:Hide()
end

-- Rows --

local rows = {} ---@type table<string, NorskenCore.AuraCountRow>

-- Built rows no counter is set to, kept as the game can't remove a container
local spares = {} ---@type table<NorskenCore.AuraCountRow, true>

---@param counter NorskenCore.AuraCounter
---@return NorskenCore.AuraCountRow
local function HoldRow(counter)
    if not host then
        -- See-through, never hidden, as a container only follows auras while it's visible
        host = CreateFrame('Frame', nil, UIParent, 'DisableUntrustedLayoutScriptsTemplate')
        host:SetSize(1, 1)
        host:SetPoint('CENTER')
        host:SetAlpha(0)
        builder = CreateFrame('Frame')
        builder:SetScript('OnUpdate', OnBuildUpdate)
    end

    local key = counter._key
    local row = rows[key]
    if not row then
        local mode, filter = counter._mode, counter._filter
        local candidates = { includeSpellIDs = counter._spellIDs }
        row = next(spares)
        if row then
            rows[row.key] = nil
            row.key, row.mode, row.filter, row.candidates = key, mode, filter, candidates
            row.step, row.ready = 0, false
        else
            row = {
                key = key, mode = mode, filter = filter, candidates = candidates,
                sensors = {}, step = 0, ready = false, holders = 0, total = 0,
            }
        end
        rows[key] = row
    end
    spares[row] = nil
    row.holders = row.holders + 1
    if not row.ready then
        builds[#builds + 1] = row
        builder:Show()
    end
    return row
end

-- Counter --

---@param counter NorskenCore.AuraCounter
local function OnShow(counter)
    if not counter._key then return end

    counter:Prepare()
    local row = counter._row
    ---@cast row -nil
    local counters = active[row]
    if counters then
        counters[counter] = true
    else
        StartListening()
        active[row] = { [counter] = true }
        SyncSensors(row, true)
    end
    -- What it showed before it was hidden is outdated
    counter:_onUpdate()
end

---@param counter NorskenCore.AuraCounter
local function OnHide(counter)
    local row = counter._row
    local counters = row and active[row]
    if not (counters and counters[counter]) then return end

    counters[counter] = nil
    if next(counters) ~= nil then return end
    active[row], row.total = nil, 0
    SyncSensors(row, false)
    StopListening()
end

---Which debuffs it counts and on whose enemies, any one of the spells on an enemy is one
---@param spellIDs table<number, true>
---@param ownOnly boolean? only the player's own
---@param mode NorskenCore.AuraCountMode see Core.AURA_COUNT_MODES
function CounterMixin:SetCount(spellIDs, ownOnly, mode)
    local ids = {}
    for spellID in pairs(spellIDs) do
        ids[#ids + 1] = spellID
    end
    sort(ids)
    local filter = AuraFilters.Harmful .. (ownOnly and '|' .. AuraFilters.Player or '')
    local key = mode .. ':' .. filter .. ':' .. tconcat(ids, ',')
    if key == self._key then return end

    self:Clear()
    self._key, self._mode, self._filter, self._spellIDs = key, mode, filter, spellIDs
    if self:IsVisible() then
        OnShow(self)
    end
end

---Count nothing until the next SetCount
function CounterMixin:Clear()
    local row = self._row
    if row then
        OnHide(self)
        row.holders = row.holders - 1
        if row.holders == 0 and row.ready then
            spares[row] = true
        end
    end
    self._row, self._key, self._placedTotal = nil, nil, nil
end

---Build what it counts with before it shows, as that has to wait for combat to end
function CounterMixin:Prepare()
    if self._key and not self._row then
        self._row = HoldRow(self)
    end
end

---The color GetColor gives and the one it turns into once every enemy has the debuff
---@param color number[]
---@param fullColor number[]? nil keeps the first
function CounterMixin:SetColors(color, fullColor)
    self._color, self._fullColor, self._placedTotal = color, fullColor, nil
end

---@return number total the enemies counted, 0 while there's nothing to show
---@return number? dotted secret, for a %.0f in SetFormattedText
function CounterMixin:GetCount()
    local row = self._row
    if not (row and row.ready and active[row] and row.total > 0) then
        return 0
    end
    return row.total, row.count:GetWidth()
end

---@return number red secret as all three are, 0 to 255 for a %02x in SetFormattedText
---@return number green
---@return number blue
function CounterMixin:GetColor()
    local row = self._row
    if not self._channels then
        self._channels = { NewMeasure(host), NewMeasure(host), NewMeasure(host) }
    end
    ---@cast row -nil
    if self._placedTotal ~= row.total then
        PlaceChannels(self, row)
    end
    local channels = self._channels
    return channels[1]:GetWidth(), channels[2]:GetWidth(), channels[3]:GetWidth()
end

---Counts the enemies with a debuff while it and its parent are visible
---@param parent Frame
---@param onUpdate fun(counter: NorskenCore.AuraCounter) called whenever its count may have changed
---@return NorskenCore.AuraCounter
function Core:NewAuraCounter(parent, onUpdate)
    -- A plain frame until the mixin and the fields below are on it
    local counter = Mixin(CreateFrame('Frame', nil, parent), CounterMixin) --[[@as NorskenCore.AuraCounter]]
    counter._onUpdate = onUpdate
    counter:SetScript('OnShow', OnShow)
    counter:SetScript('OnHide', OnHide)
    return counter
end

-- Exports --

-- All nameplates, those in combat with the player or with the player's group
Core.AURA_COUNT_MODES = MODES

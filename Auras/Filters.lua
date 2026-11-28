---@class NorskenCore
local Core = select(2, ...)
---@class AuraFilterCompiler
local AuraFilterCompiler = {}
Core.AuraFilterCompiler = AuraFilterCompiler

local tinsert = table.insert
local CopyTable = CopyTable
local ipairs = ipairs
local unpack = unpack
local pairs = pairs
local next = next
local type = type

local AuraFilterNegationPrefix = AuraUtil.AuraFilterNegationPrefix
local AuraUpdateChangedType = AuraUtil.AuraUpdateChangedType
local IsValidFilterString = AuraUtil.IsValidFilterString
local CreateFilterString = AuraUtil.CreateFilterString
local AuraFilters = AuraUtil.AuraFilters

-- These two ignore negation, so we never emit '!' for them
local NON_NEGATABLE = {
    [AuraFilters.IncludeNameplateOnly] = true,
    [AuraFilters.Maw] = true,
}

-- Candidate fields that can be true, false or nil
local BOOL_CANDIDATE_FIELDS = {
    'isBossAura',
    'isBossOrRoleAura',
    'isRoleAura',
    'isPriorityAura',
    'isStealable',
    'isFromPlayerOrPlayerPet',
    'canApplyAura',
    'nameplateShowAll',
    'nameplateShowPersonal',
}

-- Candidate fields holding a table or nil, the spell ID fields are handled on their own
local TABLE_CANDIDATE_FIELDS = {
    'includeDispelTypes',
    'excludeDispelTypes',
}

local SPELLID_CANDIDATE_FIELDS = {
    'includeSpellIDs',
    'excludeSpellIDs',
}

---@param branch NorskenCore.AuraTriggerBranch
---@param base string
---@return string
local function BuildFilterString(branch, base)
    local parts = { base }

    if branch.tokens then
        for token, state in pairs(branch.tokens) do
            if state == true then
                tinsert(parts, token)
            elseif state == false and not NON_NEGATABLE[token] then
                tinsert(parts, AuraFilterNegationPrefix .. token)
            end
        end
    end

    -- A token set the game refuses falls back to the bare base
    local filterString = CreateFilterString(unpack(parts))
    if not IsValidFilterString(filterString) then
        return base
    end
    return filterString
end

-- The preset's shipped spells, plus Added, minus Removed
---@param shipped NorskenCore.AuraShippedList
---@return table<number, true> map
local function ShippedSpells(shipped)
    local map = {}

    -- A preset that stopped shipping its list leaves only what was added
    local spells = Core.AuraFiltersPremade:GetShippedSpells(shipped.list)
    if spells then
        for id in pairs(spells) do
            map[id] = true
        end
    end

    if shipped.Added then
        for id in pairs(shipped.Added) do
            map[id] = true
        end
    end

    if shipped.Removed then
        for id in pairs(shipped.Removed) do
            map[id] = nil
        end
    end

    return map
end

-- Nil when the branch defines none
---@param branch NorskenCore.AuraTriggerBranch
---@return NorskenCore.AuraCandidateFilters?
local function BuildCandidateFilters(branch)
    local candidates = branch.candidates
    local shipped = branch.shipped
    if not candidates and not shipped then return nil end

    local cFilter

    -- Spell lists store their group as the value, the client gets plain true
    for _, field in ipairs(SPELLID_CANDIDATE_FIELDS) do
        local map = candidates and candidates[field]
        if shipped and shipped.field == field then
            map = ShippedSpells(shipped)
        end
        if type(map) == 'table' then
            local ids = {}
            for id, value in pairs(map) do
                if value then
                    ids[id] = true
                end
            end
            if next(ids) ~= nil then
                cFilter = cFilter or {}
                cFilter[field] = ids
            elseif field == 'includeSpellIDs' then
                -- An empty "only these" list is no filter to the client, so it matches nothing instead
                cFilter = cFilter or {}
                cFilter[field] = { [0] = true }
            end
        end
    end

    if not candidates then
        return cFilter
    end

    for _, field in ipairs(BOOL_CANDIDATE_FIELDS) do
        local value = candidates[field]
        if value == true then
            cFilter = cFilter or {}
            cFilter[field] = true
        elseif value == false then
            cFilter = cFilter or {}
            cFilter[field] = false
        end
    end

    for _, field in ipairs(TABLE_CANDIDATE_FIELDS) do
        local map = candidates[field]
        if type(map) == 'table' and next(map) ~= nil then
            -- Copied so the native side never changes the stored trigger
            cFilter = cFilter or {}
            cFilter[field] = CopyTable(map)
        end
    end

    if type(candidates.maxDuration) == 'number' and candidates.maxDuration > 0 then
        cFilter = cFilter or {}
        cFilter.maxDuration = candidates.maxDuration
    end

    -- Matches on AuraUtil.ProcessAura's classification, which needs the ProcessAura policy
    -- A container turns that on when a group or slot it adds has this field
    local processedAuraType = candidates.processedAuraType
    if type(processedAuraType) == 'number' and processedAuraType ~= AuraUpdateChangedType.None then
        cFilter = cFilter or {}
        cFilter.processedAuraType = processedAuraType
    end

    return cFilter
end

---Compile a stored branch list into the groups a container adds, one per branch
---@param branches NorskenCore.AuraTriggerBranch[]?
---@param baseType string? HELPFUL or HARMFUL for every branch without its own
---@return NorskenCore.AuraCompiledBranch[] compiled
function AuraFilterCompiler:Compile(branches, baseType)
    local compiled = {}
    local triggerBase = baseType or AuraFilters.Harmful

    if branches then
        for index, branch in ipairs(branches) do
            -- A branch carries its own type only when a preset gave it one
            local base = branch.type or triggerBase
            compiled[index] = {
                filterString = BuildFilterString(branch, base),
                candidateFilters = BuildCandidateFilters(branch),
                -- Only the summary reads it, to say which way round a spellID restriction bites
                type = base,
            }
        end
    end

    if not compiled[1] then
        compiled[1] = { filterString = triggerBase, type = triggerBase }
    end

    return compiled
end

---Does this branch decide what to show from a spellID include list?
---@param candidates NorskenCore.AuraCandidateFilters? compiled
---@return boolean
function AuraFilterCompiler:HasSpellIDCandidates(candidates)
    if not candidates then return false end

    local ids = candidates.includeSpellIDs
    return ids ~= nil and next(ids) ~= nil
end

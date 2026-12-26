---@class NorskenCore
local Core = _G.NorskenCore
---@class NorskenCore.IconSearch
local IconSearch = {}
local Kaji = Core.Kaji
local L = Core.L

--[[
# Icon search

Every icon the game names, found by spell name, icon file name or ID. Core:LoadIconSearch() loads it

## Example

local thread = coroutine.create(function() IconSearch:Load() end)
-- Every frame until it's done, progress is there only while the list is built
local done, progress = IconSearch.Continue(thread)
local icons = IconSearch:Find('frost')
]]

local GetLooseMacroItemIcons = GetLooseMacroItemIcons
local GetLooseMacroIcons = GetLooseMacroIcons
local GetFileIDFromPath = GetFileIDFromPath
local debugprofilestop = debugprofilestop
local cocreate = coroutine.create
local coresume = coroutine.resume
local costatus = coroutine.status
local GetBuildInfo = GetBuildInfo
local coyield = coroutine.yield
local GameTooltip = GameTooltip
local strlower = string.lower
local strmatch = string.match
local format = string.format
local tconcat = table.concat
local GetLocale = GetLocale
local strfind = string.find
local tContains = tContains
local tonumber = tonumber
local tostring = tostring
local floor = math.floor
local ipairs = ipairs
local error = error
local pairs = pairs
local type = type

local GetNumSpellBookSkillLines = C_SpellBook.GetNumSpellBookSkillLines
local GetSpellBookSkillLineInfo = C_SpellBook.GetSpellBookSkillLineInfo
local GetSpellBookItemInfo = C_SpellBook.GetSpellBookItemInfo
local GetSpellTexture = C_Spell.GetSpellTexture
local GetItemIconByID = C_Item.GetItemIconByID
local GetItemNameByID = C_Item.GetItemNameByID
local GetSpellName = C_Spell.GetSpellName

local SpellBookSpellBank = Enum.SpellBookSpellBank
local SpellBookItemType = Enum.SpellBookItemType

IconSearch.DELAY = 0.15 -- After the last key

local ICON_PATH = 'Interface\\Icons\\'

local cache ---@type NorskenCore.IconCache?

---An icon's file ID, its path stays when the game doesn't know it
---@param texture number|string
---@return number|string
function IconSearch.ToFileID(texture)
    if type(texture) == 'number' then
        return texture
    end

    local fileID = GetFileIDFromPath(texture)
    return (fileID and fileID > 0) and fileID or texture
end

-- Load --

local LOAD_BUDGET = 6 -- Milliseconds a frame
local CHUNK = 2000
local SPELL_CHUNK = 250
-- Empty IDs in a row before the walk ends, the widest gap is about 180k
local SPELL_MISS_LIMIT = 500000
-- The last spell's ID and the empty ones walked after it, only the loading bar reads it
local SPELL_WALK_COUNT = 1850000
local MAX_NAMES_PER_ICON = 32
local GEAR_ICON = 136243 -- The placeholder on internal spells

-- Only the loose lists have icon names, the other two Blizzard reads are bare file IDs
local ICON_FILE_LISTS = { GetLooseMacroIcons, GetLooseMacroItemIcons }

---@return NorskenCore.IconEntry[]
local function ReadSpellBook()
    local list = {}
    local bank = SpellBookSpellBank.Player
    for line = 1, GetNumSpellBookSkillLines() do
        local info = GetSpellBookSkillLineInfo(line)
        if info and not info.shouldHide then
            for slot = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
                local item = GetSpellBookItemInfo(slot, bank)
                if item and item.itemType == SpellBookItemType.Spell then
                    list[#list + 1] = { texture = item.iconID, name = item.name, search = strlower(item.name) }
                end
            end
        end
    end
    return list
end

-- One entry per icon with up to 32 of its spell names, yielding how far it is
---@param build string
---@param locale string
---@return NorskenCore.SpellIcons
local function WalkSpells(build, locale)
    local icons, names, texts, byIcon = {}, {}, {}, {}
    -- The names after an icon's first, joined once the walk ends
    local extra = {} ---@type table<number, string[]>
    local id, misses = 0, 0
    while misses < SPELL_MISS_LIMIT do
        id = id + 1
        local name = GetSpellName(id)
        if name and name ~= '' then
            misses = 0
            local icon = GetSpellTexture(id)
            if icon and icon ~= GEAR_ICON then
                local lower = strlower(name)
                local index = byIcon[icon]
                if not index then
                    index = #icons + 1
                    byIcon[icon] = index
                    icons[index], names[index], texts[index] = icon, name, lower
                elseif lower ~= texts[index] then
                    local others = extra[index]
                    if not others then
                        others = {}
                        extra[index] = others
                    end
                    if #others < MAX_NAMES_PER_ICON - 1 and not tContains(others, lower) then
                        others[#others + 1] = lower
                    end
                end
            end
        else
            misses = misses + 1
        end
        if id % SPELL_CHUNK == 0 then
            coyield(id / SPELL_WALK_COUNT)
        end
    end

    local joined = 0
    for index, others in pairs(extra) do
        texts[index] = texts[index] .. '\n' .. tconcat(others, '\n')
        joined = joined + 1
        if joined % CHUNK == 0 then
            coyield(1)
        end
    end
    return { build = build, locale = locale, icons = icons, names = names, texts = texts }
end

-- Yields as it goes, only the spell walk says how far it is
local function ReadLists()
    local spellBook = ReadSpellBook()
    coyield()

    local files, fileIDs, seen = {}, {}, {}
    for _, fill in ipairs(ICON_FILE_LISTS) do
        local list = {}
        fill(list)
        coyield()
        for i, value in ipairs(list) do
            if not tonumber(value) then
                -- Texture paths aren't case sensitive, so one copy serves both
                local name = strlower(value)
                if not seen[name] then
                    seen[name] = true
                    local index = #files + 1
                    files[index], fileIDs[index] = name, IconSearch.ToFileID(ICON_PATH .. name)
                end
            end
            if i % CHUNK == 0 then
                coyield()
            end
        end
    end

    local _, build = GetBuildInfo()
    local locale = GetLocale()
    local spells = _G.NorskenCoreIconsDB ---@type NorskenCore.SpellIcons?
    if not spells or spells.build ~= build or spells.locale ~= locale then
        spells = WalkSpells(build, locale)
        _G.NorskenCoreIconsDB = spells
    end
    cache = { spellBook = spellBook, files = files, fileIDs = fileIDs, spells = spells }
end

local reading ---@type thread?

---Fill the lists from a coroutine, going on where the last caller stopped
function IconSearch:Load()
    while not cache do
        reading = reading or cocreate(ReadLists)
        local ok, progress = coresume(reading)
        if not ok then
            reading = nil
            error(progress, 0)
        end
        coyield(progress)
    end
end

---Run a load for one frame's budget, raising what it raises
---@param thread thread
---@return boolean done
---@return number? progress 0 to 1, from a load that says how far it is
function IconSearch.Continue(thread)
    local start = debugprofilestop()
    local ok, progress
    repeat
        ok, progress = coresume(thread)
        if not ok then
            error(progress, 0)
        end
        if costatus(thread) == 'dead' then return true end
    until debugprofilestop() - start >= LOAD_BUDGET
    return false, progress
end

-- Search --

local MAX_RESULTS = 500 -- Keeps a broad search responsive
-- IDs are 32 bit and a typed inf reads as a number too
local MAX_ID = 2 ^ 31 - 1

---Words match spell and icon file names, a number is tried as a file, spell and item ID
---@param text string trimmed and lowercase
---@param extra NorskenCore.IconEntry[]? the caller's own entries, found right after the spellbook's
---@param allowed table<number|string, boolean>? only these file IDs
---@return NorskenCore.IconEntry[]
function IconSearch:Find(text, extra, allowed)
    local results, seen = {}, {}
    if text == '' or not cache then
        return results
    end

    ---@param texture number|string
    ---@param name string
    local function Add(texture, name)
        if #results < MAX_RESULTS and not seen[texture] and (not allowed or allowed[texture]) then
            seen[texture] = true
            results[#results + 1] = { texture = texture, name = name }
        end
    end

    ---@param entries NorskenCore.IconEntry[]
    local function AddMatches(entries)
        for _, entry in ipairs(entries) do
            if strfind(entry.search, text, 1, true) then
                Add(entry.texture, entry.name)
            end
        end
    end

    local number = tonumber(text)
    if number and number > 0 and number <= MAX_ID and number == floor(number) then
        Add(number, format(L['File ID %d'], number))
        local spellIcon = GetSpellTexture(number)
        if spellIcon then
            Add(spellIcon, format('%s (%s %d)', GetSpellName(number) or '?', L['Spell'], number))
        end
        local itemIcon = GetItemIconByID(number)
        if itemIcon then
            Add(itemIcon, format('%s (%s %d)', GetItemNameByID(number) or '?', L['Item'], number))
        end
    end

    AddMatches(cache.spellBook)
    if extra then
        AddMatches(extra)
    end

    local spells = cache.spells
    for i, names in ipairs(spells.texts) do
        if #results >= MAX_RESULTS then break end
        if strfind(names, text, 1, true) then
            Add(spells.icons[i], spells.names[i])
        end
    end

    for i, name in ipairs(cache.files) do
        if #results >= MAX_RESULTS then break end
        if strfind(name, text, 1, true) then
            Add(cache.fileIDs[i], name)
        end
    end
    return results
end

-- Names --

local spellNames ---@type table<number, string>?

---@return boolean
function IconSearch:IsLoaded()
    return cache ~= nil
end

---The first spell with this icon, else the icon's file name when it was given as a path
---@param texture number|string
---@return string? name none before the lists are loaded
function IconSearch:GetName(texture)
    if not cache then return end

    if not spellNames then
        spellNames = {}
        for i, icon in ipairs(cache.spells.icons) do
            spellNames[icon] = cache.spells.names[i]
        end
        -- Hundreds of unfinished spells share it, so the first one says nothing
        spellNames[Core.QuestionMarkTexture] = nil
    end

    local name = spellNames[IconSearch.ToFileID(texture)]
    if not name and type(texture) == 'string' then
        name = strlower(strmatch(texture, '[^\\]+$'))
    end
    return name
end

---An icon's name with its file ID or path under it, in the addon's theme
---@param owner Frame
---@param name string? leaves only the ID without one
---@param texture number|string
function Core:ShowIconTooltip(owner, name, texture)
    local accent, secondary = self.Theme.accent, self.Theme.textSecondary
    Kaji.AnchorTooltip(owner, 'above')
    -- Unwrapped, so the tooltip widens to the name
    GameTooltip:SetText(name or tostring(texture), accent[1], accent[2], accent[3], 1, false)
    if name then
        GameTooltip:AddLine(tostring(texture), secondary[1], secondary[2], secondary[3], false)
    end
    GameTooltip:Show()
end

-- Exports --

Core.IconSearch = IconSearch

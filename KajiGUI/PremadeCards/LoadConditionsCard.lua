---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
local FillZoneTooltip = Kaji.LoadConditionsData.FillZoneTooltip
local DifficultyList = Kaji.LoadConditionsData.DifficultyList
local PlayableRaces = Kaji.LoadConditionsData.PlayableRaces
local ClassSpecs = Kaji.LoadConditionsData.ClassSpecs
local ParseSpells = Core.LoadConditions.ParseSpells
local SingleSpec = Core.LoadConditions.SingleSpec
local L = Core.L

--[[
# LoadConditionsCard

A module's load conditions, General then Player and Location with a folding section per category
and each header summing up what's picked. A change repaints its widget and the summaries, only a
change to the rows rebuilds the card

## Example

page:PremadeCard('LoadConditionsCard', {
    db = db.LoadConditions,
    onChangeCallback = Apply,
    specs = true, -- Adds Spec and Talent
    general = function(row) end, -- A widget of the caller's at General's top right
    mixed = function(path) return entries end, -- What the things edited together have, when they differ
})
]]

local format = string.format
local tconcat = table.concat
local strtrim = string.trim
local tonumber = tonumber
local tostring = tostring
local wipe = table.wipe
local ipairs = ipairs
local unpack = unpack
local pairs = pairs

local GetBestMapForUnit = C_Map.GetBestMapForUnit
local GetSpellInfo = C_Spell.GetSpellInfo
local GetSpellName = C_Spell.GetSpellName
local GetMapInfo = C_Map.GetMapInfo
local After = C_Timer.After

local SPEC_NAME_HEIGHT = 18
local SPEC_ROW_HEIGHT = 30
local SPEC_COLUMNS, SPEC_COLUMNS_WIDE = 3, 4
local SPEC_WIDE_AT = 560 -- Four columns fit from this content width
local SPEC_ICON_SIZE = 24
local SPEC_ICON_CELL = 30 -- Fixed, so a wider window doesn't spread the icons apart
local SPEC_DIMMED_ALPHA = 0.7
local STATE_ROW_HEIGHT = 24

-- Open sections, kept across displays so going through them shows the same part of each
local openSections = {}

-- Summaries --

---@param target table
---@param list { key: string|number, label: string }[]
---@return string?
local function PickedLabels(target, list)
    local picked = {}
    for _, entry in ipairs(list) do
        if target[entry.key] then
            picked[#picked + 1] = entry.label
        end
    end
    return #picked > 0 and tconcat(picked, ', ') or nil
end

-- Names up to two specs, past that a count reads better than a line that runs out of room
---@param db table
---@return string?
local function SpecSummary(db)
    local names, count = {}, 0
    for specID, enabled in pairs(db.Spec.Types) do
        if enabled then
            local _, name = GetSpecializationInfoByID(specID)
            count = count + 1
            names[#names + 1] = name
        end
    end

    if count > 2 then
        return format(L['%d picked'], count)
    end
    table.sort(names)
    return count > 0 and tconcat(names, ', ') or nil
end

---@param db table
---@return string?
local function TalentSummary(db)
    local spec = SingleSpec(db.Spec.Types)
    if not spec then return nil end

    -- Talent holds Specs and PvP, each by spec
    local count = 0
    for _, bySpec in pairs(db.Talent) do
        if bySpec[spec] then
            for _ in pairs(bySpec[spec]) do
                count = count + 1
            end
        end
    end
    return count > 0 and format(L['%d picked'], count) or nil
end

-- Nothing until the text holds an ID
---@param text string?
---@return string?
local function IDListSummary(text)
    return text and text:find('%d') and text or nil
end

-- What a turned on comparison reads, as >= 5
---@param compare { Enabled: boolean, Operator: string, Count: number? }
---@return string?
local function CompareSummary(compare)
    if not compare.Enabled or not compare.Count then return nil end
    for _, option in ipairs(Core.OPERATOR_OPTIONS) do
        if option.value == compare.Operator then
            return format('%s %s', option.text, compare.Count)
        end
    end
end

---@param db table
---@param list { key: string|number, label: string }[]
---@return string?
local function GroupSummary(db, list)
    local types = PickedLabels(db.Group.Types, list)
    local size = CompareSummary(db.Group.Size)
    if size then
        size = format(L['Size %s'], size)
    end
    if types and size then
        return types .. ', ' .. size
    end
    return types or size
end

---@param db table
---@return string?
local function RaceSummary(db)
    local picked = {}
    for _, race in ipairs(PlayableRaces()) do
        if db.Race.Types[race.key] then
            picked[#picked + 1] = race.label
        end
    end

    if #picked > 2 then
        return format(L['%d picked'], #picked)
    end
    return #picked > 0 and tconcat(picked, ', ') or nil
end

-- An ID with no spell behind it reads as itself
---@param text string
---@return string
local function SpellNames(text)
    local names = {}
    for i, spellID in ipairs(ParseSpells(text)) do
        names[i] = GetSpellName(spellID) or tostring(spellID)
    end
    return tconcat(names, ', ')
end

---@param db table
---@return string?
local function SpellsSummary(db)
    local known, notKnown = db.Spells.Known, db.Spells.NotKnown
    local parts = {}
    if known then
        parts[#parts + 1] = SpellNames(known)
    end
    if notKnown then
        parts[#parts + 1] = format(L['Not %s'], SpellNames(notKnown))
    end
    return #parts > 0 and tconcat(parts, ', ') or nil
end

-- Adds a plain map ID unless that exact entry is there, a g486 or c486 is another entry
---@param text string
---@param mapID number
---@return string
local function AddMapID(text, mapID)
    local entry = tostring(mapID)
    for token in text:gmatch('[^,%s]+') do
        if token == entry then
            return text
        end
    end
    return text:find('%d') and (text .. ', ' .. entry) or entry
end

Kaji.premadeCards.LoadConditionsCard = {
    title = 'Load Conditions',

    ---@param card KajiGUIFluentCard
    ---@param config table
    ---@param gui KajiGUIInstance
    build = function(card, config, gui)
        local theme = gui.theme
        local db = config.db
        local onChange = config.onChangeCallback

        db.Instance = db.Instance or { Types = {} }
        db.Group = db.Group or { Types = {} }
        db.Role = db.Role or { Types = {} }
        db.Position = db.Position or { Types = {} }
        db.Zone = db.Zone or {}
        db.Race = db.Race or { Types = {} }
        db.Spells = db.Spells or {}
        db.Difficulty = db.Difficulty or { Types = {} }
        db.State = db.State or {}
        -- Saves from before these existed, the comparisons need every key to draw
        local defaults = Core.LoadConditions:GetDefaults()
        db.Group.Types = db.Group.Types or {}
        db.Group.Size = db.Group.Size or defaults.Group.Size
        db.Level = db.Level or defaults.Level
        db.Encounter = db.Encounter or defaults.Encounter
        if config.specs then
            db.Spec = db.Spec or { Types = {} }
            db.Talent = db.Talent or { Specs = {} }
            db.Talent.PvP = db.Talent.PvP or {}
        end

        -- The setting that changed, so a caller editing several things writes only that
        -- Nil after a bulk change
        local function fireChange(path, value)
            if onChange then
                onChange(path, value)
            end
        end

        -- What each of the things edited together has at a path, when they disagree (config.mixed)
        local function Mixed(path)
            return config.mixed and config.mixed(path) or nil
        end

        -- Rebuild hides the row owning the clicked widget, so it waits a frame
        -- The guard on the card stops a doubled rebuild
        local function ScheduleRebuild()
            if card._rebuildPending then return end
            card._rebuildPending = true
            After(0, function()
                card._rebuildPending = false
                card:Rebuild()
            end)
        end

        local categories, headers = {}, {}

        -- What a section's header says
        -- A category the things edited disagree on takes the mixed color
        ---@param category table
        ---@return string? summary
        ---@return number[]? color
        local function Describe(category)
            if Mixed({ category.key }) then
                return L['Differs'], theme.mixed
            end
            return category.summary()
        end

        -- A change can reach beyond its own section, Spec decides what Talent reads
        local function Summarize()
            for _, category in ipairs(categories) do
                local header = headers[category.key]
                if header then
                    header:SetSummary(Describe(category))
                end
            end
        end

        -- One or two checkboxes for { key, label } entries bound to the table at prefix in db
        local function AddCheckRow(target, prefix, entry1, entry2, isLast)
            local height = isLast and theme.rowHeightLast or theme.rowHeight
            local row = card:Row(height, isLast and 0 or nil)

            for _, entry in ipairs({ entry1, entry2 }) do
                local path = { unpack(prefix) }
                path[#path + 1] = entry.key
                row:Checkbox(entry.label, {
                    width = entry2 and 0.5 or 1,
                    value = target[entry.key] == true,
                    mixed = Mixed(path),
                    callback = function(checked)
                        target[entry.key] = checked or nil
                        fireChange(path, checked or nil)
                        Summarize()
                    end,
                })
            end
        end

        -- A category of plain checkboxes, two to a row
        ---@param key string
        ---@param nested? string the subtable the checkboxes write to
        ---@param list { key: string|number, label: string }[]
        ---@return table category
        local function CheckCategory(key, nested, list)
            local target, prefix = db[key], { key }
            if nested then
                target[nested] = target[nested] or {}
                target = target[nested]
                prefix[2] = nested
            end

            return {
                key = key,
                summary = function() return PickedLabels(target, list) end,
                body = function()
                    for i = 1, #list, 2 do
                        AddCheckRow(target, prefix, list[i], list[i + 1], i + 2 > #list)
                    end
                end,
            }
        end

        -- A toggle, an operator and a number on one row, for a count the player is compared on
        ---@param compare { Enabled: boolean, Operator: string, Count: number? }
        ---@param prefix string[] where compare sits in db
        ---@param label string
        local function AddCompareRow(compare, prefix, label)
            local function Path(key)
                local path = { unpack(prefix) }
                path[#path + 1] = key
                return path
            end

            local row = card:Row(theme.rowHeightLast, 0)
            row:Checkbox(label, {
                width = 0.5,
                value = compare.Enabled == true,
                mixed = Mixed(Path('Enabled')),
                callback = function(checked)
                    compare.Enabled = checked
                    fireChange(Path('Enabled'), checked)
                    ScheduleRebuild()
                end,
            })
            -- A multi-edit where some have it on shows them too
            if not compare.Enabled and not Mixed(Path('Enabled')) then return end

            row:Dropdown(nil, {
                width = 0.25,
                options = Core.OPERATOR_OPTIONS,
                value = compare.Operator,
                mixed = Mixed(Path('Operator')),
                callback = function(value)
                    compare.Operator = value
                    fireChange(Path('Operator'), value)
                    Summarize()
                end,
            })
            row:EditBox(nil, {
                width = 0.25,
                value = compare.Count and tostring(compare.Count) or '',
                mixed = Mixed(Path('Count')),
                callback = function(text)
                    local count = tonumber(text)
                    if not count and text ~= '' then return end
                    compare.Count = count
                    fireChange(Path('Count'), count)
                    Summarize()
                end,
            })
        end

        ---@return number width a section's rows have, 400 before the card has been laid out
        local function ContentWidth()
            local width = card.real and card.real.content and card.real.content:GetWidth() or 0
            return (width > 0 and width or 400) - theme.sectionIndent
        end

        local function SelectMyClass()
            for _, class in ipairs(Core:GetClassSpecs()) do
                if class.id == Core.MyClassID then
                    for _, spec in ipairs(class.specs) do
                        db.Spec.Types[spec.id] = true
                    end
                end
            end
            fireChange()
            ScheduleRebuild()
        end

        local function ClearSpecs()
            wipe(db.Spec.Types)
            fireChange()
            ScheduleRebuild()
        end

        local function BuildSpec()
            local types = db.Spec.Types
            local shortcuts = card:Row(30)
            shortcuts:Button(L['Select My Class'], { width = 0.5, height = 24, callback = SelectMyClass })
            shortcuts:Button(L['Clear'], { width = 0.5, height = 24, callback = ClearSpecs })

            -- A block per class, name over icons, picked ones in full color on an accent border
            local classes = ClassSpecs()
            local pickedTip, unpickedTip = L['Loads in this spec. Click to remove it.'], L['Click to load in this spec.']
            local columns = ContentWidth() >= SPEC_WIDE_AT and SPEC_COLUMNS_WIDE or SPEC_COLUMNS
            for first = 1, #classes, columns do
                local nameRow, iconRow = card:Row(SPEC_NAME_HEIGHT, 0), card:Row(SPEC_ROW_HEIGHT, 0)

                for column = 1, columns do
                    local class = classes[first + column - 1]
                    local at = (column - 1) / columns
                    if class then
                        nameRow:Text(nil, {
                            width = 1 / columns,
                            columnAt = at,
                            height = SPEC_NAME_HEIGHT,
                            text = format('|c%s%s|r', class.color, class.name),
                            bgMode = 'hide',
                        })
                    end

                    for specIndex, spec in ipairs(class and class.specs or {}) do
                        local path = { 'Spec', 'Types', spec.id }
                        local mixed = Mixed(path)
                        -- Mixed reads as unpicked, so a click turns it on for them all, as a mixed checkbox does
                        local picked = types[spec.id] == true and not mixed
                        local title = format('|c%s%s|r', class.color, spec.name)
                        local icon
                        icon = iconRow:Icon({
                            fixedWidth = SPEC_ICON_CELL,
                            columnAt = specIndex == 1 and at or nil,
                            spacing = 0,
                            size = SPEC_ICON_SIZE,
                            texture = spec.icon,
                            dimmed = not picked,
                            dimmedAlpha = SPEC_DIMMED_ALPHA,
                            hover = true,
                            borderColor = mixed and theme.mixed or picked and theme.accent or nil,
                            mixed = mixed,
                            tooltipTitle = title,
                            tooltip = picked and pickedTip or unpickedTip,
                            onClick = function()
                                local talentSpec = SingleSpec(db.Spec.Types)
                                picked = not picked
                                types[spec.id] = picked or nil
                                fireChange(path, picked or nil)

                                Kaji.ClearMixed(icon)
                                icon:SetToggleState(not picked, picked and theme.accent or nil)
                                gui:SetTooltip(icon, title, picked and pickedTip or unpickedTip)
                                Kaji.ShowTooltip(icon)
                                Summarize()

                                -- An open Talent section draws the one picked spec's tree
                                if openSections.Talent and SingleSpec(db.Spec.Types) ~= talentSpec then
                                    ScheduleRebuild()
                                end
                            end,
                        })
                    end
                end
            end
        end

        local function BuildTalent()
            local spec = SingleSpec(db.Spec.Types)
            if not spec then
                card:Row(theme.rowHeightLast, 0):Text(nil, { width = 1, text = L['Pick exactly one spec under Spec to filter by talents.'], bgMode = 'hide' })
                return
            end

            db.Talent.Specs[spec] = db.Talent.Specs[spec] or {}
            db.Talent.PvP[spec] = db.Talent.PvP[spec] or {}
            local picks = db.Talent.Specs[spec]
            local pvpPicks = db.Talent.PvP[spec]
            local width = ContentWidth()
            local sectionTitles = {
                main = L['Class & Spec Talents'], apex = L['Apex Talents'], hero = L['Hero Talents'], pvp = L['PvP Talents'],
            }
            for _, section in ipairs(Kaji.TalentTreeSections(spec)) do
                card:Separator(sectionTitles[section], { useLabel = true, centered = true, height = 20, spacing = 10, inSection = true })
                card:Row(Kaji.TalentTreeHeight(spec, width, section)):Widget('TalentTree', nil, {
                    width = 1,
                    specID = spec,
                    section = section,
                    entries = section == 'pvp' and pvpPicks or picks,
                    onChange = function()
                        fireChange()
                        Summarize()
                    end,
                })
            end

            card:Separator(nil, { inSection = true })
            card:Row(30, 0):Button(L['Clear'], {
                width = 1,
                height = 24,
                callback = function()
                    wipe(picks)
                    wipe(pvpPicks)
                    fireChange()
                    ScheduleRebuild()
                end,
            })
        end

        -- One spell box with what it resolved to under it
        ---@param key string
        ---@param label string
        local function AddSpellField(key, label)
            local spells = db.Spells
            local path = { 'Spells', key }
            local text = spells[key]
            card:Row(theme.rowHeight):EditBox(label, {
                width = 1,
                value = text or '',
                mixed = Mixed(path),
                tooltip = L['Spell IDs or names of spells you know, separated by commas. Any one of them counts, pet spells too.'],
                callback = function(typed)
                    -- Saved as IDs, as a name only finds a spell the player knows
                    local ids = {}
                    for entry in typed:gmatch('[^,]+') do
                        entry = strtrim(entry)
                        local info = entry ~= '' and GetSpellInfo(tonumber(entry) or entry) or nil
                        if info then
                            ids[#ids + 1] = info.spellID
                        end
                    end
                    spells[key] = #ids > 0 and tconcat(ids, ', ') or nil
                    fireChange(path, spells[key])
                    ScheduleRebuild()
                end,
            })

            if not text then return end

            for _, spellID in ipairs(ParseSpells(text)) do
                local info = GetSpellInfo(spellID)
                if info then
                    card:Row(24):Icon({
                        width = 1,
                        size = 20,
                        texture = info.iconID,
                        tooltip = function(tooltip) tooltip:SetSpellByID(spellID) end,
                        text = { text = info.name, position = 'RIGHT' },
                    })
                end
            end
        end

        local function BuildSpells()
            AddSpellField('Known', L['Spell Known'])
            AddSpellField('NotKnown', L['Not Spell Known'])
        end

        local function BuildRace()
            local types = db.Race.Types
            local options = {}
            local picked = {}
            for i, race in ipairs(PlayableRaces()) do
                options[i] = { key = race.key, text = race.label }
                if types[race.key] then
                    picked[#picked + 1] = race.key
                end
            end

            -- The dropdown reads a list of picks where the save keeps a set
            local mixed = Mixed({ 'Race', 'Types' })
            for _, entry in ipairs(mixed or {}) do
                local list = {}
                for raceKey in pairs(entry.value or {}) do
                    list[#list + 1] = raceKey
                end
                table.sort(list)
                entry.value = list
            end

            card:Row(theme.rowHeightLast, 0):Dropdown(L['Race'], {
                width = 1,
                multiSelect = true,
                options = options,
                value = mixed and {} or picked,
                mixed = mixed,
                callback = function(values)
                    wipe(types)
                    for _, raceKey in ipairs(values) do
                        types[raceKey] = true
                    end
                    fireChange({ 'Race', 'Types' }, types)
                    Summarize()
                end,
            })
        end

        local function BuildEncounter()
            local encounterDb = db.Encounter
            card:Row(theme.rowHeightLast, 0):EditBox(L['Encounter IDs'], {
                width = 1,
                value = encounterDb.IDs or '',
                mixed = Mixed({ 'Encounter', 'IDs' }),
                tooltip = L['Encounter IDs separated by commas, a - in front leaves one out.'],
                callback = function(text)
                    encounterDb.IDs = text
                    fireChange({ 'Encounter', 'IDs' }, text)
                    Summarize()
                end,
            })
        end

        local function BuildZone()
            local zoneDb = db.Zone
            card:Row(theme.rowHeight):EditBox(L['Map IDs'], {
                width = 1,
                value = zoneDb.MapIDs or '',
                mixed = Mixed({ 'Zone', 'MapIDs' }),
                tooltip = function(tooltip) FillZoneTooltip(tooltip, theme) end,
                callback = function(text)
                    zoneDb.MapIDs = text
                    fireChange({ 'Zone', 'MapIDs' }, text)
                    Summarize()
                end,
            })

            local mapID = GetBestMapForUnit('player')
            local mapInfo = mapID and GetMapInfo(mapID)
            if mapID and mapInfo then
                card:Row(24):Button(format(L['Add Current Zone: %s (%d)'], mapInfo.name, mapID), {
                    width = 1,
                    callback = function()
                        zoneDb.MapIDs = AddMapID(zoneDb.MapIDs or '', mapID)
                        fireChange()
                        ScheduleRebuild()
                    end,
                })
            end
        end

        local function Add(group, category)
            category.group = group
            categories[#categories + 1] = category
        end

        local player, location = L['Player'], L['Location']
        if config.specs then
            Add(player, { key = 'Spec', summary = function() return SpecSummary(db) end, body = BuildSpec })
            Add(player, { key = 'Talent', summary = function() return TalentSummary(db) end, body = BuildTalent })
        end
        Add(player, { key = 'Spells', summary = function() return SpellsSummary(db) end, body = BuildSpells })
        Add(player, { key = 'Race', summary = function() return RaceSummary(db) end, body = BuildRace })
        Add(player, CheckCategory('Role', 'Types', {
            { key = 'TANK',    label = L['Tank'] },
            { key = 'HEALER',  label = L['Healer'] },
            { key = 'DAMAGER', label = L['DPS'] },
        }))
        Add(player, CheckCategory('Position', 'Types', {
            { key = 'MELEE',  label = L['Melee'] },
            { key = 'RANGED', label = L['Ranged'] },
        }))
        Add(player, {
            key = 'Level',
            summary = function() return CompareSummary(db.Level) end,
            body = function() AddCompareRow(db.Level, { 'Level' }, L['Player Level']) end,
        })
        local groupTypes = {
            { key = 'solo',  label = L['Solo'] },
            { key = 'party', label = L['Party'] },
            { key = 'raid',  label = L['Raid'] },
        }
        Add(player, {
            key = 'Group',
            summary = function() return GroupSummary(db, groupTypes) end,
            body = function()
                for i = 1, #groupTypes, 2 do
                    AddCheckRow(db.Group.Types, { 'Group', 'Types' }, groupTypes[i], groupTypes[i + 1])
                end
                AddCompareRow(db.Group.Size, { 'Group', 'Size' }, L['Group Size'])
            end,
        })
        Add(location, CheckCategory('Instance', 'Types', {
            { key = 'none',     label = L['Open World'] },
            { key = 'party',    label = L['Dungeon'] },
            { key = 'raid',     label = L['Raid'] },
            { key = 'pvp',      label = L['Battleground'] },
            { key = 'arena',    label = L['Arena'] },
            { key = 'scenario', label = L['Scenario'] },
        }))
        Add(location, CheckCategory('Difficulty', 'Types', DifficultyList()))
        Add(location, { key = 'Zone', summary = function() return IDListSummary(db.Zone.MapIDs) end, body = BuildZone })
        Add(location, { key = 'Encounter', summary = function() return IDListSummary(db.Encounter.IDs) end, body = BuildEncounter })

        -- General --

        card:Separator(L['General'], { useLabel = true, height = 20, centered = true })

        local cells = {}
        for _, state in ipairs(Core.LoadConditions.STATES) do
            if not state.triggerOnly then
                local path = { 'State', state.key }
                cells[#cells + 1] = function(row)
                    row:SlimCheckbox(L[state.label], {
                        width = 0.5,
                        tristate = true,
                        value = db.State[state.key],
                        mixed = Mixed(path),
                        callback = function(value)
                            db.State[state.key] = value
                            fireChange(path, value)
                        end,
                    })
                end
            end
        end

        -- The caller's own toggle takes the top right
        if config.general then
            table.insert(cells, 2, config.general)
        end

        for i = 1, #cells, 2 do
            local row = card:Row(STATE_ROW_HEIGHT, 0)
            cells[i](row)
            if cells[i + 1] then
                cells[i + 1](row)
            end
        end

        -- Sections --

        local group
        for index, category in ipairs(categories) do
            if category.group ~= group then
                group = category.group
                card:Separator(group, { useLabel = true, centered = true })
            end

            local key = category.key
            local summary, color = Describe(category)
            local expanded, header = card:Section(L[key], {
                key = 'load:' .. key,
                collapsed = not openSections[key],
                summary = summary,
                summaryColor = color,
                onToggle = function()
                    openSections[key] = not openSections[key] or nil
                    card:Rebuild()
                end,
            })
            headers[key] = header
            if expanded then
                category.body()
            end
        end
    end,
}

---@class NorskenCore
local Core = _G.NorskenCore
---@class NorskenCore.GUIAuraLook
local AuraLook = {}
Core.GUIAuraLook = AuraLook
local L = Core.L
local ROW_HEIGHT_LAST = Core.Kaji.ROW_HEIGHT_LAST
local ROW_HEIGHT = Core.Kaji.ROW_HEIGHT
local Apply = Core.Enum.Apply
local SharedPages = Core.GUISharedPages
local ANCHOR_POINTS = Core.AnchorOptions
local UNIT_NAME_PATTERN = Core.UNIT_NAME_PATTERN
local RaidMarkerTexture = Core.RaidMarkerTexture
local CASTER_PATTERN = Core.CASTER_PATTERN
local TRIGGER_TOKEN_PATTERN = Core.TRIGGER_TOKEN_PATTERN

local strmatch = string.match
local format = string.format
local gmatch = string.gmatch
local tinsert = table.insert
local tremove = table.remove
local CopyTable = CopyTable
local strfind = string.find
local tonumber = tonumber
local tostring = tostring
local floor = math.floor
local ipairs = ipairs
local pairs = pairs
local type = type

local HEADING_HEIGHT = 26

AuraLook.sectionOpen = {
    icon = true,
    text = true,
    ['size:icon'] = true,
    groupLayout = true,
    groupEnchants = true,
    groupPosition = true,
}
local sectionOpen = AuraLook.sectionOpen
local subOpen = {}

AuraLook.AuraGroupAdds = {
    { 'text',     L['Add Text'] },
    { 'border',   L['Add Border'] },
    { 'auratype', L['Add Aura Type Texture'] },
}

local TEXT_JUSTIFY = {
    { value = 'AUTO',   text = L['Automatic'] },
    { value = 'LEFT',   text = L['Left'] },
    { value = 'CENTER', text = L['Center'] },
    { value = 'RIGHT',  text = L['Right'] },
}

-- why a text stays empty, by the slot an earlier text took
local DROPPED_NOTES = {
    time = L['An aura shows one timer. An earlier text already shows it, so this one stays empty.'],
    count = L['An aura shows one stack count. An earlier text already shows it, so this one stays empty.'],
    caster = L['An aura shows one caster name. An earlier text already shows it, so this one stays empty.'],
    name = L['An aura shows one spell name. An earlier text already shows it, so this one stays empty.'],
}

local SUBREGION_NAMES = {
    text = L['Text'],
    border = L['Border'],
    glow = L['Glow'],
    tick = L['Tick'],
    tint = L['Tint'],
    auratype = L['Aura Type Texture'],
}

local TEXT_SELF_POINTS = {
    { value = 'AUTO', text = L['Automatic'] },
}
for _, point in ipairs(ANCHOR_POINTS) do
    TEXT_SELF_POINTS[#TEXT_SELF_POINTS + 1] = point
end

local TIME_FORMATS = {
    { value = 'global', text = L['Global'] },
    { value = 'custom', text = L['Custom'] },
}

local NUMBER_FORMATS = {
    { value = 'auto',       text = L['Automatic'] },
    { value = 'decimals',   text = L['Decimals'] },
    { value = 'abbreviate', text = L['Short'] },
    { value = 'large',      text = L['Short (Large)'] },
    { value = 'breakup',    text = L['Separated (12,345)'] },
}
-- a power's %p can also read as a percent of its max
local POWER_NUMBER_FORMATS = CopyTable(NUMBER_FORMATS)
POWER_NUMBER_FORMATS[#POWER_NUMBER_FORMATS + 1] = { value = 'percent', text = L['Percent'] }

local NAME_FORMATS = {
    { value = 'full',    text = L['Full'] },
    { value = 'initial', text = L['First Letter'] },
    { value = 'upper',   text = L['Uppercase'] },
}

local PRECISIONS = {
    { value = 1, text = '12.3' },
    { value = 2, text = '12.34' },
}

local TEXT_ROTATIONS = {
    { value = 'NONE',  text = L['None'] },
    { value = 'LEFT',  text = L['Left'] },
    { value = 'RIGHT', text = L['Right'] },
}

local TEXT_ALIGNMENTS = { TEXT_JUSTIFY[2], TEXT_JUSTIFY[3], TEXT_JUSTIFY[4] } -- a text display has no anchor to follow

local WIDTH_MODES = {
    { value = 'auto',  text = L['Automatic'] },
    { value = 'fixed', text = L['Fixed'] },
}

-- Structure --

---The centred heading between a Display card's sections.
---@param card table
---@param title string
function AuraLook.Heading(card, title)
    card:Separator(title, { useLabel = true, centered = true, height = HEADING_HEIGHT })
end

---Write a value at a path, copying nested tables first so two displays never share one.
---@param target table
---@param path string[]
---@param value any
function AuraLook.Assign(target, path, value)
    local node = target
    for i = 1, #path - 1 do
        local key = path[i]
        node[key] = CopyTable(node[key] or {})
        node = node[key]
    end
    node[path[#path]] = type(value) == 'table' and CopyTable(value) or value
end

---Two settings read the same: numbers to 2 decimals, tables key by key, unset as false.
---@param a any
---@param b any
---@return boolean
local function Same(a, b)
    if type(a) == 'table' or type(b) == 'table' then
        if type(a) ~= 'table' or type(b) ~= 'table' then return false end
        for key, value in pairs(a) do
            if not Same(value, b[key]) then return false end
        end
        for key, value in pairs(b) do
            if a[key] == nil and not Same(nil, value) then return false end
        end
        return true
    end
    if type(a) == 'number' and type(b) == 'number' then
        return floor(a * 100 + 0.5) == floor(b * 100 + 0.5)
    end
    return (a or false) == (b or false)
end

---`mixed(path)` for displays edited together: their values if they differ, nil if not.
---A setting read as `x or default` passes that default, so unset compares as what it draws.
---@param displays table[]
---@param read fun(display: table): table? where the path starts: its style, a sub element, the display itself
---@return fun(path: (string|number)[], default: any?): KajiGUIMixedEntry[]?
function AuraLook.Differ(displays, read)
    if not displays[2] then
        return function() return nil end
    end

    local function At(display, path, default)
        local node = read(display)
        for _, key in ipairs(path) do
            if node == nil then
                return default
            end
            node = node[key]
        end
        if node == nil then
            return default
        end
        return node
    end

    return function(path, default)
        local base = At(displays[1], path, default)
        local differs = false
        for i = 2, #displays do
            differs = differs or not Same(base, At(displays[i], path, default))
        end
        if not differs then return nil end

        local entries = {}
        for i, display in ipairs(displays) do
            entries[i] = { name = display.name, value = At(display, path, default) }
        end
        return entries
    end
end

---A collapsible section, closed until opened; its rows only exist while it's open.
---@param card table
---@param key string
---@param title string
---@param actions table?
---@return boolean expanded
function AuraLook.Section(card, key, title, actions)
    local config = {
        key = key,
        collapsed = not sectionOpen[key],
        onToggle = function()
            sectionOpen[key] = not sectionOpen[key] or nil
            card:Rebuild()
        end,
    }
    for name, handler in pairs(actions or {}) do
        config[name] = handler
    end
    return card:Section(title, config)
end

local Section = AuraLook.Section

---An animated header for the less used settings inside a section, closed until opened.
---@param card table
---@param key string
---@param title string
---@param summary string? what the closed header says about its settings
---@return boolean open
---@return KajiGUISectionHeader header
local function SubSection(card, key, title, summary)
    return card:SubSection(title, {
        key = key,
        summary = summary,
        collapsed = not subOpen[key],
        onToggle = function()
            subOpen[key] = not subOpen[key] or nil
            card:Rebuild()
        end,
    })
end

-- Icon --

---@alias AuraLookRows fun(card: table, page: table, style: table, set: fun(path: string[], value: any, part: NorskenCore.Apply), mixed: fun(path: (string|number)[], default: any?): KajiGUIMixedEntry[]?)

---An aura group's dispel type icon, where an icon picks its source.
---@type AuraLookRows
function AuraLook.DispelIconRows(card, page, style, set, mixed)
    page:SetCondition('cdm:dispelIcon', function() return style.DispelIcon == true or mixed({ 'DispelIcon' }) end)
    local dispelRow = card:Row(ROW_HEIGHT)
    dispelRow:Checkbox(L['Show Dispel Icon'], {
        width = 0.5,
        value = style.DispelIcon,
        mixed = mixed({ 'DispelIcon' }),
        callback = function(checked)
            set({ 'DispelIcon' }, checked, Apply.Visibility)
            page:Refresh()
        end,
    })
    dispelRow:Slider(L['Dispel Icon Size'], {
        width = 0.5,
        conditions = { 'cdm:dispelIcon' },
        min = 6,
        max = 40,
        step = 1,
        value = style.DispelIconSize,
        mixed = mixed({ 'DispelIconSize' }),
        callback = function(value) set({ 'DispelIconSize' }, value, Apply.Layout) end,
    })
end

---An icon's zoom under its Use Global Zoom toggle, for an icon display and a bar's icon
---@param card table
---@param page table
---@param style table read side
---@param set fun(path: string[], value: any, part: NorskenCore.Apply)
---@param mixed fun(path: (string|number)[], default: any?): KajiGUIMixedEntry[]?
---@param shown string the page condition for the icon being shown
function AuraLook.ZoomRow(card, page, style, set, mixed, shown)
    page:SetCondition('cdm:customZoom', function() return style.UseGlobalZoom == false or mixed({ 'UseGlobalZoom' }) end)

    local zoomRow = card:Row(ROW_HEIGHT)
    zoomRow:Checkbox(L['Use Global Zoom'], {
        width = 0.5,
        conditions = { shown },
        tooltip = L['The icon zoom from the General page.'],
        value = style.UseGlobalZoom,
        mixed = mixed({ 'UseGlobalZoom' }),
        callback = function(checked)
            set({ 'UseGlobalZoom' }, checked, Apply.Look)
            page:Refresh()
        end,
    })
    zoomRow:Slider(L['Zoom'], {
        width = 0.5,
        conditions = { shown, 'cdm:customZoom' },
        min = 0,
        max = 1,
        step = 0.01,
        value = style.Zoom,
        mixed = mixed({ 'Zoom' }),
        callback = function(value) set({ 'Zoom' }, value, Apply.Look) end,
    })
end

---@param card table
---@param page table
---@param style table read side
---@param set fun(path: string[], value: any, part: NorskenCore.Apply)
---@param mixed fun(path: (string|number)[], default: any?): KajiGUIMixedEntry[]?
---@param sourceRows AuraLookRows where the icon comes from: an icon's source, an aura group's DispelIconRows
function AuraLook.IconSettings(card, page, style, set, mixed, sourceRows)
    page:SetCondition('cdm:icon', function() return style.IconShow or mixed({ 'IconShow' }) end)

    local showRow = card:Row(ROW_HEIGHT)
    showRow:Checkbox(L['Show Icon'], {
        width = 0.5,
        tooltip = L['Off leaves only the texts, borders and glows, such as an aura shown as just its stacks.'],
        value = style.IconShow,
        mixed = mixed({ 'IconShow' }),
        callback = function(checked)
            set({ 'IconShow' }, checked, Apply.Visibility)
            page:Refresh()
        end,
    })
    showRow:ColorPicker(L['Color'], {
        width = 0.5,
        conditions = { 'cdm:icon' },
        value = style.Color,
        mixed = mixed({ 'Color' }),
        callback = function(r, g, b, a) set({ 'Color' }, { r, g, b, a }, Apply.Color) end,
    })

    sourceRows(card, page, style, set, mixed)

    local lookRow = card:Row(ROW_HEIGHT)
    lookRow:Checkbox(L['Desaturate'], {
        width = 0.5,
        conditions = { 'cdm:icon' },
        value = style.Desaturate,
        mixed = mixed({ 'Desaturate' }),
        callback = function(checked) set({ 'Desaturate' }, checked, Apply.Color) end,
    })
    lookRow:Checkbox(L['Keep Aspect Ratio'], {
        width = 0.5,
        conditions = { 'cdm:icon' },
        tooltip = L['Crop the icon to the frame shape instead of stretching it.'],
        value = style.KeepAspectRatio,
        mixed = mixed({ 'KeepAspectRatio' }),
        callback = function(checked) set({ 'KeepAspectRatio' }, checked, Apply.Look) end,
    })
    AuraLook.ZoomRow(card, page, style, set, mixed, 'cdm:icon')
end

---@param card table
---@param page table
---@param style table
---@param set fun(path: string[], value: any, part: NorskenCore.Apply)
---@param mixed fun(path: (string|number)[], default: any?): KajiGUIMixedEntry[]?
---@param auraGroup boolean? an aura's swipe has no global cooldown to show
function AuraLook.SwipeSettings(card, page, style, set, mixed, auraGroup)
    page:SetCondition('cdm:swipe', function() return style.DrawSwipe == true or mixed({ 'DrawSwipe' }) end)
    local row1 = card:Row(ROW_HEIGHT)
    row1:Checkbox(L['Enable Swipe'], {
        width = 0.5,
        value = style.DrawSwipe,
        mixed = mixed({ 'DrawSwipe' }),
        callback = function(checked)
            set({ 'DrawSwipe' }, checked, Apply.Visibility)
            page:Refresh()
        end,
    })
    row1:Checkbox(L['Inverse'], {
        width = 0.5,
        conditions = { 'cdm:swipe' },
        value = style.Reverse,
        mixed = mixed({ 'Reverse' }),
        callback = function(checked) set({ 'Reverse' }, checked, Apply.Look) end,
    })

    local row2 = card:Row(ROW_HEIGHT)
    row2:Checkbox(L['Show Edge'], {
        width = 0.5,
        conditions = { 'cdm:swipe' },
        value = style.DrawEdge,
        mixed = mixed({ 'DrawEdge' }),
        callback = function(checked) set({ 'DrawEdge' }, checked, Apply.Look) end,
    })
    if not auraGroup then
        row2:Checkbox(L['Show Global Cooldown'], {
            width = 0.5,
            conditions = { 'cdm:swipe' },
            tooltip = L['Run the swipe for the global cooldown too.'],
            value = style.ShowGCD,
            mixed = mixed({ 'ShowGCD' }),
            callback = function(checked) set({ 'ShowGCD' }, checked, Apply.Visibility) end,
        })
    end

    card:Row(ROW_HEIGHT):ColorPicker(L['Swipe Color'], {
        width = 0.5,
        conditions = { 'cdm:swipe' },
        value = style.SwipeColor,
        mixed = mixed({ 'SwipeColor' }),
        callback = function(r, g, b, a) set({ 'SwipeColor' }, { r, g, b, a }, Apply.Color) end,
    })
end

---The cooldown frame's own number, styled like a text.
---@param card table
---@param page table
---@param style table
---@param set fun(path: string[], value: any, part: NorskenCore.Apply)
---@param mixed fun(path: (string|number)[], default: any?): KajiGUIMixedEntry[]?
---@param triggers table[] the longest list among the displays, for the trigger picker
function AuraLook.TimerTextSettings(card, page, style, set, mixed, triggers)
    local function counts() return not style.HideCountdown or mixed({ 'HideCountdown' }) end
    page:SetCondition('cdm:timerText', counts)
    -- the whole table is written, so an icon saved before Timer Text never holds half of one
    local function setTimer(key, value, part)
        local timer = CopyTable(style.TimerText)
        timer[key] = value
        set({ 'TimerText' }, timer, part)
    end
    local timer = style.TimerText

    local showRow = card:Row(ROW_HEIGHT)
    showRow:Checkbox(L['Show Timer Text'], {
        width = 0.5,
        tooltip = L["The cooldown's own countdown, as the action bar shows it; unlike %p it speeds up with recovery-rate buffs."],
        value = not style.HideCountdown,
        mixed = mixed({ 'HideCountdown' }),
        callback = function(checked)
            set({ 'HideCountdown' }, not checked, Apply.Visibility)
            page:Refresh()
        end,
    })
    showRow:ColorPicker(L['Color'], {
        width = 0.5,
        conditions = { 'cdm:timerText' },
        value = timer.Color,
        mixed = mixed({ 'TimerText', 'Color' }),
        callback = function(r, g, b, a) setTimer('Color', { r, g, b, a }, Apply.Color) end,
    })

    local fontRow = card:Row(ROW_HEIGHT)
    fontRow:Dropdown(L['Font'], {
        width = 0.5,
        media = 'font',
        conditions = { 'cdm:timerText' },
        options = { Core:GetFollowOption('font') },
        value = timer.FontFace,
        mixed = mixed({ 'TimerText', 'FontFace' }),
        callback = function(value) setTimer('FontFace', value, Apply.Text) end,
    })
    fontRow:Dropdown(L['Outline'], {
        width = 0.5,
        conditions = { 'cdm:timerText' },
        options = Core:GetOutlineOptions(Core:GetFollowOption('outline')),
        value = timer.FontOutline,
        mixed = mixed({ 'TimerText', 'FontOutline' }),
        callback = function(value) setTimer('FontOutline', value, Apply.Text) end,
    })

    card:Row(ROW_HEIGHT):Slider(L['Size'], {
        width = 1,
        conditions = { 'cdm:timerText' },
        min = 6,
        max = 40,
        step = 1,
        value = timer.FontSize,
        mixed = mixed({ 'TimerText', 'FontSize' }),
        callback = function(value) setTimer('FontSize', value, Apply.Text) end,
    })

    local sources = { { value = 0, text = L['Automatic'] } }
    for i in ipairs(triggers) do
        sources[#sources + 1] = { value = i, text = format(L['Trigger %d'], i) }
    end
    local sourceRow = card:Row(ROW_HEIGHT)
    sourceRow:Dropdown(L['Trigger'], {
        width = 0.5,
        conditions = { 'cdm:timerText' },
        tooltip = L["Whose countdown shows: Automatic is the icon's own, never an aura overlay's; a picked trigger's shows only while its layer does."],
        options = sources,
        value = timer.Trigger or 0,
        mixed = mixed({ 'TimerText', 'Trigger' }, 0),
        callback = function(value) setTimer('Trigger', value ~= 0 and value or nil, Apply.Visibility) end,
    })
    sourceRow:Dropdown(L['Anchor'], {
        width = 0.5,
        conditions = { 'cdm:timerText' },
        options = ANCHOR_POINTS,
        value = timer.AnchorTo,
        mixed = mixed({ 'TimerText', 'AnchorTo' }),
        callback = function(point) setTimer('AnchorTo', point, Apply.Position) end,
    })
    local offsetRow = card:Row(ROW_HEIGHT)
    offsetRow:Slider(L['X Offset'], {
        width = 0.5,
        conditions = { 'cdm:timerText' },
        min = -40,
        max = 40,
        step = 1,
        value = timer.XOffset,
        mixed = mixed({ 'TimerText', 'XOffset' }),
        callback = function(value) setTimer('XOffset', value, Apply.Position) end,
    })
    offsetRow:Slider(L['Y Offset'], {
        width = 0.5,
        conditions = { 'cdm:timerText' },
        min = -40,
        max = 40,
        step = 1,
        value = timer.YOffset,
        mixed = mixed({ 'TimerText', 'YOffset' }),
        callback = function(value) setTimer('YOffset', value, Apply.Position) end,
    })
end

-- Layout --

---@param card table
---@param page table
---@param style table
---@param set fun(path: string[], value: any, part: NorskenCore.Apply)
---@param mixed fun(path: (string|number)[], default: any?): KajiGUIMixedEntry[]?
---@param isBar boolean? a bar's tooltip is its spell or item
---@param auraGroup boolean? an aura group's buttons can hide their tooltips in combat
function AuraLook.GeneralSettings(card, page, style, set, mixed, isBar, auraGroup)
    local row = card:Row(ROW_HEIGHT)
    row:Slider(L['Alpha'], {
        width = 0.5,
        min = 0,
        max = 1,
        step = 0.05,
        value = style.Alpha,
        mixed = mixed({ 'Alpha' }),
        callback = function(value) set({ 'Alpha' }, value, Apply.Color) end,
    })
    row:Checkbox(L['Tooltip on Mouseover'], {
        width = 0.5,
        tooltip = isBar and L["The bar's spell or item; power bars have none."] or nil,
        value = style.Tooltip,
        mixed = mixed({ 'Tooltip' }),
        callback = function(checked)
            set({ 'Tooltip' }, checked, Apply.Visibility)
            page:Refresh()
        end,
    })
    if auraGroup then
        page:SetCondition('cdm:tooltip', function() return style.Tooltip == true or mixed({ 'Tooltip' }) end)
        card:Row(ROW_HEIGHT):Checkbox(L['Hide Tooltip In Combat'], {
            width = 0.5,
            conditions = { 'cdm:tooltip' },
            value = style.TooltipHideInCombat,
            mixed = mixed({ 'TooltipHideInCombat' }),
            callback = function(checked) set({ 'TooltipHideInCombat' }, checked, Apply.Visibility) end,
        })
    end
end

---@param card table
---@param style table
---@param set fun(path: string[], value: any, part: NorskenCore.Apply)
---@param mixed fun(path: (string|number)[], default: any?): KajiGUIMixedEntry[]?
---@param maxSize number
---@param widthConditions string[]? a matched bar takes its group's width
function AuraLook.SizeRows(card, style, set, mixed, maxSize, widthConditions)
    local sizeRow = card:Row(ROW_HEIGHT)
    sizeRow:Slider(L['Width'], {
        width = 0.5,
        conditions = widthConditions,
        min = 8,
        max = maxSize,
        step = 1,
        value = style.Width,
        mixed = mixed({ 'Width' }),
        callback = function(value) set({ 'Width' }, value, Apply.Layout) end,
    })
    sizeRow:Slider(L['Height'], {
        width = 0.5,
        min = 2,
        max = maxSize,
        step = 1,
        value = style.Height,
        mixed = mixed({ 'Height' }),
        callback = function(value) set({ 'Height' }, value, Apply.Layout) end,
    })
end

-- Text --

-- Whether a text writes a unit's name, which Class Color and Show Realm format
---@param text string?
---@return boolean
local function ReadsUnit(text)
    return strfind(text or '', CASTER_PATTERN) ~= nil or strfind(text or '', UNIT_NAME_PATTERN) ~= nil
end

---What a text's %p/%t stand for: a time on most triggers, a value on Power and Stat.
---@param text string?
---@param triggers table[]
---@param isValue (fun(trigger: table): boolean)?
---@return boolean readsTime
---@return boolean readsValue
---@return boolean readsPower
---@return boolean readsCount
---@return number? source the trigger its %N. token names
local function Reads(text, triggers, isValue)
    local hasDuration, hasCharges, source = Core:ClassifyText(text or '')
    -- an aura group's buttons read their own auras
    if not triggers[1] then
        return hasDuration, false, false, hasCharges, source
    end

    local readsTime, readsValue, readsPower, readsCount = false, false, false, false
    for index, trigger in ipairs(triggers) do
        if not source or index == source then
            if isValue and isValue(trigger) then
                readsValue = hasDuration or hasCharges
                readsPower = readsPower or (readsValue and trigger.Type == 'power')
            else
                readsTime = readsTime or hasDuration
                readsCount = readsCount or hasCharges
            end
        end
    end
    return readsTime, readsValue, readsPower, readsCount, source
end

-- What a text can't show, for its marker and its sub element's header
---@param text string
---@param display table the first display the text is on
---@param isValue (fun(trigger: table): boolean)?
---@param dropped string? see AuraLookTextContext
---@param checkCount (fun(text: string, display: table): boolean, string?)? see AuraLookTextContext
---@return string[] notes
---@return string level
local function TextNotes(text, display, isValue, dropped, checkCount)
    local triggers = display.Triggers
    local readsTime, _, _, readsCount, source = Reads(text, triggers, isValue)
    local sourceTrigger = source and triggers[source]
    local notes, level = {}, 'info'
    -- A time's binding has no slot for a count, but a Power or Stat value text mixes them fine
    if readsTime and readsCount then
        notes[#notes + 1] = L["%s is dropped here: a time and a charge count can't share one text. Add a second text for it."]
        level = 'warning'
    end

    -- Any %N. token counts, %2.n and %2.casterName as much as %2.p
    local groupTrigger = not triggers[1] and display.Trigger
    local count = groupTrigger and Core:CountTriggerBranches(groupTrigger) or #triggers
    local missing
    if triggers[1] or groupTrigger then
        for token in gmatch(text, TRIGGER_TOKEN_PATTERN) do
            local n = tonumber(token)
            if not missing and (n < 1 or n > count) then
                missing = n
            end
        end
    end

    -- An aura group text naming a trigger shows only on that trigger's buttons
    local named = groupTrigger and tonumber(strmatch(text, TRIGGER_TOKEN_PATTERN))
    if missing then
        notes[#notes + 1] = format(L["There's no Trigger %d, so this text stays empty."], missing)
        level = 'warning'
    elseif named then
        notes[#notes + 1] = format(L["Only shows on Trigger %d's auras."], named)
    elseif sourceTrigger and (sourceTrigger.Type == 'aura' or sourceTrigger.Type == 'auraoverlay') then
        notes[#notes + 1] = format(L['Only shows on the Trigger %d overlay.'], source)
    end
    if dropped then
        notes[#notes + 1] = DROPPED_NOTES[dropped]
        level = 'warning'
    end
    if checkCount then
        local _, problem = checkCount(text, display)
        if problem then
            notes[#notes + 1] = problem
            level = 'warning'
        end
    end
    return notes, level
end

-- Text codes --

local CHIP_HEIGHT = 24
local CODE_ROW_HEIGHT = 20
local MARKER_SIZE = 16

-- What every text can use, reading the trigger it shows
local GLOBAL_CODES = {
    { '%p', L['Time left, or the value'] },
    { '%t', L['Total time, or the max'] },
    { '%n', L['Name'] },
    { '%i', L['Icon'] },
    { '%s', L['Charges or stacks'] },
    { '%%', L['A percent sign'] },
}

---@class AuraLookCodeSection
---@field title string
---@field codes { [1]: string, [2]: string, [3]: string? }[] each code, what it shows and a tooltip for more

-- An aura group's own triggers, whose buttons are auras alone
---@param trigger table
---@return AuraLookCodeSection[]
local function AuraGroupCodes(trigger)
    local sections = {}
    for n = 1, Core:CountTriggerBranches(trigger) do
        local prefix = '%' .. n .. '.'
        sections[n] = {
            title = format(L['Trigger %d'], n),
            codes = {
                { prefix .. 'p', L['Time left'] },
                { prefix .. 't', L['Total time'] },
                { prefix .. 's', L['Stacks'] },
                { prefix .. 'n', L['Spell name'] },
                { prefix .. 'i', L['Spell icon'] },
                { prefix .. 'casterName', L['Who cast the aura'], L['Only works as a text of its own.'] },
            },
        }
    end
    return sections
end

---@param page table
---@param insert fun(code: string)
---@param sections AuraLookCodeSection[]
local function BuildCodes(page, insert, sections)
    local card = page:Card(nil, 'all')
    AuraLook.Heading(card, L['Global'])
    local chips = card:Row(CHIP_HEIGHT)
    for _, entry in ipairs(GLOBAL_CODES) do
        chips:Button(entry[1], { width = 1 / #GLOBAL_CODES, tooltip = entry[2], callback = function() insert(entry[1]) end })
    end
    local markers = card:Row(CHIP_HEIGHT)
    for i = 1, 8 do
        local code = '{rt' .. i .. '}'
        markers:Button('', {
            width = 1 / 8,
            image = RaidMarkerTexture .. i,
            imageSize = MARKER_SIZE,
            tooltip = code,
            callback = function() insert(code) end,
        })
    end

    for _, section in ipairs(sections) do
        AuraLook.Heading(card, section.title)
        for i, entry in ipairs(section.codes) do
            card:Row(CODE_ROW_HEIGHT, 0):Stripe(i % 2 == 0):ListRow(entry[1], {
                width = 1,
                text = entry[2],
                tooltip = entry[3],
                callback = function() insert(entry[1]) end,
            })
        end
    end
end

---The code panel of a text box, for any text a display's triggers fill
---@param key string the box's identity in its view
---@param triggers table[]? nil on an aura group, which has one trigger of branches
---@param codes (fun(triggers: table[]): AuraLookCodeSection[])? a section per trigger
---@param groupTrigger table? an aura group's trigger, whose branches are its triggers
---@return KajiGUISidePanelConfig
function AuraLook.TextPanel(key, triggers, codes, groupTrigger)
    return {
        key = key,
        title = L['Dynamic Text Replacements'],
        tooltip = L['Codes that fill the text in as it shows. Click for the list.'],
        build = function(page, insert)
            local sections = {}
            if groupTrigger then
                sections = AuraGroupCodes(groupTrigger)
            elseif codes and triggers then
                sections = codes(triggers)
            end
            BuildCodes(page, insert, sections)
        end,
    }
end

-- Nothing, the frame's edge or another text in the same list
---@param siblings table[]?
---@param slot number the text's own place in it
---@return KajiGUIDropdownOption[]
local function BoundOptions(siblings, slot)
    local options = {
        { value = 'none',  text = L['None'] },
        { value = 'frame', text = L['Frame Edge'] },
    }
    local count = 0
    for index, element in ipairs(siblings or {}) do
        if element.type == 'text' then
            count = count + 1
            if index ~= slot then
                options[#options + 1] = { value = tostring(index), text = format('%s %d', L['Text'], count), tooltip = element.Text }
            end
        end
    end
    return options
end

---@param element table
---@param siblings table[]?
---@param slot number
---@return table?
local function BoundNotice(element, siblings, slot)
    if not Core:CanBindText(element) then
        return { level = 'info', text = L['Needs a text inside the frame, anchored to its left or right and not rotated.'] }
    end
    if siblings and tonumber(element.BoundTo) and not Core:GetBoundText(siblings, slot) then
        return { level = 'warning', text = L['These texts are bound to each other, so they stop at the frame edge.'] }
    end
end

---@class AuraLookTextContext
---@field displays table[] the displays this text is on; the first one's triggers are what %N.p tokens point into
---@field slot number where the text sits in each one's SubRegions
---@field siblings table[]? the list this text is in, whose other texts it can be bound to
---@field pipName string? a split power bar's "Rune", whose texts can repeat on each one
---@field main boolean? a text display's own text: always shown, pinned at its alignment, no rotation
---@field dropped string? the aura button slot an earlier text already took: time, count, caster or name
---@field isValue (fun(trigger: table): boolean)? a trigger whose %p is a value, not a time
---@field codes (fun(triggers: table[]): AuraLookCodeSection[])? the text panel's section per trigger
---@field noColor boolean? the caller colours it, so it has no Color row
---@field checkCount (fun(text: string, display: table): boolean, string?)? whether it holds %dotted and why it can't count

---@param card table
---@param page table
---@param element table read side
---@param set fun(path: string[], value: any, part: NorskenCore.Apply)
---@param mixed fun(path: (string|number)[], default: any?): KajiGUIMixedEntry[]?
---@param key string unique per element, for its conditions and sub-sections
---@param ctx AuraLookTextContext
function AuraLook.TextRows(card, page, element, set, mixed, key, ctx)
    local displays, main, pipName = ctx.displays, ctx.main, ctx.pipName
    local shown, shadow = key .. ':shown', key .. ':shadow'
    local customTime, decimals, fixedWidth = key .. ':time', key .. ':decimals', key .. ':fixed'
    local canBind, unbound = key .. ':canBind', key .. ':unbound'
    page:SetCondition(shown, function() return element.Enabled == true or mixed({ 'Enabled' }) end)
    page:SetCondition(shadow, function() return element.FontShadow.Enabled == true or mixed({ 'FontShadow', 'Enabled' }) end)
    page:SetCondition(customTime, function() return element.TimeFormat == 'custom' or mixed({ 'TimeFormat' }) end)
    page:SetCondition(decimals, function()
        return (element.TimeFormat == 'custom' or mixed({ 'TimeFormat' })) and (element.PrecisionBelow > 0 or mixed({ 'PrecisionBelow' }))
    end)
    page:SetCondition(canBind, function()
        return Core:CanBindText(element) or mixed({ 'Rotation' }) or mixed({ 'Position', 'AnchorFrom' }) or mixed({ 'Position', 'AnchorTo' })
    end)
    page:SetCondition(unbound, function()
        return element.BoundTo == 'none' or not Core:CanBindText(element) or mixed({ 'BoundTo' })
    end)
    page:SetCondition(fixedWidth, function() return element.WidthMode == 'fixed' or mixed({ 'WidthMode' }) end)

    local triggers = displays[1].Triggers
    local readsTime, readsValue, readsPower, readsCount = Reads(element.Text, triggers, ctx.isValue)
    local groupTrigger = not triggers[1] and displays[1].Trigger
    local notes, level = TextNotes(element.Text, displays[1], ctx.isValue, ctx.dropped, ctx.checkCount)

    local textRow = card:Row(ROW_HEIGHT)
    if not main then
        textRow:Checkbox(L['Show Text'], {
            width = 0.5,
            value = element.Enabled,
            mixed = mixed({ 'Enabled' }),
            callback = function(checked)
                set({ 'Enabled' }, checked, Apply.Visibility)
                page:Refresh()
            end,
        })
    end
    textRow:EditBox(L['Display Text'], {
        width = main and 1 or 0.5,
        conditions = { shown },
        panel = AuraLook.TextPanel(key, triggers, ctx.codes, groupTrigger),
        notice = notes[1] and { level = level, text = notes } or nil,
        value = element.Text,
        mixed = mixed({ 'Text' }),
        callback = function(text)
            set({ 'Text' }, text, Apply.Text)
            card:Rebuild()
        end,
    })
    if pipName then
        card:Row(ROW_HEIGHT):Checkbox(format(L['Each %s'], pipName), {
            width = 0.5,
            conditions = { shown },
            tooltip = format(L['Repeat the text on every %s.'], pipName),
            value = element.EachPip,
            mixed = mixed({ 'EachPip' }),
            callback = function(checked) set({ 'EachPip' }, checked or nil, Apply.Visibility) end,
        })
    end

    local fontRow = card:Row(ROW_HEIGHT)
    fontRow:Dropdown(L['Font'], {
        width = 0.5,
        media = 'font',
        conditions = { shown },
        options = { Core:GetFollowOption('font') },
        value = element.FontFace,
        mixed = mixed({ 'FontFace' }),
        callback = function(value) set({ 'FontFace' }, value, Apply.Text) end,
    })
    fontRow:Dropdown(L['Outline'], {
        width = 0.5,
        conditions = { shown },
        options = Core:GetOutlineOptions(Core:GetFollowOption('outline')),
        value = element.FontOutline,
        mixed = mixed({ 'FontOutline' }),
        callback = function(value) set({ 'FontOutline' }, value, Apply.Text) end,
    })

    card:Row(ROW_HEIGHT):Slider(L['Size'], {
        width = 1,
        conditions = { shown },
        min = 6,
        max = main and 72 or 40,
        step = 1,
        value = element.FontSize,
        mixed = mixed({ 'FontSize' }),
        callback = function(value) set({ 'FontSize' }, value, Apply.Text) end,
    })

    page:SetCondition(key .. ':numberDecimals', function() return element.NumberFormat == 'decimals' or mixed({ 'NumberFormat' }, 'auto') end)

    -- only a text with a time, value, count or name has anything to format
    local readsName = strfind(element.Text, '%%%d*%.?n') ~= nil
    local readsCaster = ReadsUnit(element.Text)
    for i = 2, #displays do
        local other = displays[i].SubRegions[ctx.slot].Text
        local time, value, power, count = Reads(other, displays[i].Triggers, ctx.isValue)
        readsTime = readsTime or time
        readsValue = readsValue or value
        readsPower = readsPower or power
        readsCount = readsCount or count
        readsName = readsName or strfind(other or '', '%%%d*%.?n') ~= nil
        readsCaster = readsCaster or ReadsUnit(other)
    end

    if not ctx.noColor then
        local ownColor = key .. ':ownColor'
        page:SetCondition(ownColor, function()
            return not (readsTime and element.GlobalTimeColor) or mixed({ 'GlobalTimeColor' }) ~= nil
        end)
        local colorRow = card:Row(ROW_HEIGHT)
        colorRow:ColorPicker(L['Color'], {
            width = 0.5,
            conditions = { shown, ownColor },
            value = element.Color,
            mixed = mixed({ 'Color' }),
            callback = function(r, g, b, a) set({ 'Color' }, { r, g, b, a }, Apply.Color) end,
        })
        if readsTime then
            colorRow:Checkbox(L['Global Duration Color'], {
                width = 0.5,
                conditions = { shown },
                tooltip = L['Colors the time like Global Settings > Duration Text.'],
                link = SharedPages:GlobalLink(page.gui, SharedPages.DURATION_TEXT_ITEM, L['Open Duration Text']),
                value = element.GlobalTimeColor,
                mixed = mixed({ 'GlobalTimeColor' }),
                callback = function(checked)
                    set({ 'GlobalTimeColor' }, checked, Apply.Color)
                    page:Refresh()
                end,
            })
        end
        local readsDotted = false
        if ctx.checkCount then
            for _, display in ipairs(displays) do
                readsDotted = readsDotted or ctx.checkCount(display.SubRegions[ctx.slot].Text, display)
            end
        end
        if readsDotted then
            local allDotted = key .. ':allDotted'
            page:SetCondition(allDotted, function() return element.UseAllDottedColor or mixed({ 'UseAllDottedColor' }) end)
            local dottedRow = card:Row(ROW_HEIGHT)
            dottedRow:Checkbox(L['Use All Dotted Color'], {
                width = 0.5,
                conditions = { shown },
                tooltip = L['Colors the text once every counted enemy has the debuff.'],
                value = element.UseAllDottedColor,
                mixed = mixed({ 'UseAllDottedColor' }),
                callback = function(checked)
                    set({ 'UseAllDottedColor' }, checked, Apply.Color)
                    page:Refresh()
                end,
            })
            dottedRow:ColorPicker(L['All Dotted Color'], {
                width = 0.5,
                conditions = { shown, allDotted },
                value = element.AllDottedColor,
                mixed = mixed({ 'AllDottedColor' }),
                callback = function(r, g, b, a) set({ 'AllDottedColor' }, { r, g, b, a }, Apply.Color) end,
            })
        end
    end
    local formatOpen = (readsTime or readsValue or readsCount or readsName or readsCaster) and SubSection(card, key .. ':format', L['Format Options'])
    if formatOpen and readsCaster then
        local casterRow = card:Row(ROW_HEIGHT)
        casterRow:Checkbox(L['Class Color'], {
            width = 0.5,
            conditions = { shown },
            tooltip = L["Colors %casterName and %unitName by class, in the game's class colors."],
            value = element.CasterClassColor,
            mixed = mixed({ 'CasterClassColor' }),
            callback = function(checked) set({ 'CasterClassColor' }, checked or nil, Apply.Color) end,
        })
        casterRow:Checkbox(L['Show Realm'], {
            width = 0.5,
            conditions = { shown },
            value = element.CasterRealm,
            mixed = mixed({ 'CasterRealm' }),
            callback = function(checked) set({ 'CasterRealm' }, checked or nil, Apply.Text) end,
        })
    end
    if formatOpen and readsName then
        local nameRow = card:Row(ROW_HEIGHT)
        nameRow:Dropdown(L['Name Format'], {
            width = 0.5,
            conditions = { shown },
            tooltip = L['How %n reads. First Letter turns Mastery into M, Uppercase into MASTERY.'],
            options = NAME_FORMATS,
            value = element.NameFormat,
            mixed = mixed({ 'NameFormat' }, 'full'),
            callback = function(value) set({ 'NameFormat' }, value, Apply.Text) end,
        })
        nameRow:Dropdown(L['Name Color'], {
            width = 0.5,
            conditions = { shown },
            tooltip = L["The colour of %n. Custom uses the text's Color."],
            options = Core.ColorModeOptions,
            value = element.NameColor,
            mixed = mixed({ 'NameColor' }, 'custom'),
            callback = function(value) set({ 'NameColor' }, value, Apply.Color) end,
        })
    end
    if formatOpen and readsValue then
        local numberRow = card:Row(ROW_HEIGHT)
        numberRow:Dropdown(L['Number Format'], {
            width = 0.5,
            conditions = { shown },
            tooltip = readsPower and L['How a Power value reads. Automatic: whole numbers. Percent: %p as a share of the max, like Stagger against your health.']
                or L['How a Power or Stat value reads. Automatic: whole numbers, as the character sheet shows them.'],
            options = readsPower and POWER_NUMBER_FORMATS or NUMBER_FORMATS,
            value = element.NumberFormat,
            mixed = mixed({ 'NumberFormat' }, 'auto'),
            callback = function(value)
                set({ 'NumberFormat' }, value, Apply.Text)
                page:Refresh()
            end,
        })
        numberRow:Slider(L['Decimals'], {
            width = 0.5,
            conditions = { shown, key .. ':numberDecimals' },
            min = 0,
            max = 3,
            step = 1,
            value = element.Decimals,
            mixed = mixed({ 'Decimals' }, 1),
            callback = function(value) set({ 'Decimals' }, value, Apply.Text) end,
        })
    end
    if formatOpen and readsCount then
        card:Row(ROW_HEIGHT):Checkbox(L['Hide Zero'], {
            width = 0.5,
            conditions = { shown },
            tooltip = L['%s shows nothing instead of 0.'],
            value = element.HideZero,
            mixed = mixed({ 'HideZero' }),
            callback = function(checked) set({ 'HideZero' }, checked or nil, Apply.Visibility) end,
        })
    end
    if formatOpen and readsTime then
        card:Row(ROW_HEIGHT):Dropdown(L['Time Format'], {
            width = 0.5,
            conditions = { shown },
            tooltip = L['Global uses the duration breakpoints from the global settings.'],
            options = TIME_FORMATS,
            value = element.TimeFormat,
            mixed = mixed({ 'TimeFormat' }),
            callback = function(value)
                set({ 'TimeFormat' }, value, Apply.Text)
                page:Refresh()
            end,
        })

        local precisionRow = card:Row(ROW_HEIGHT)
        precisionRow:Slider(L['Increase Precision Below'], {
            width = 0.5,
            conditions = { shown, customTime },
            tooltip = L['Seconds left at which the time shows decimals. 0 never shows them.'],
            min = 0,
            max = 60,
            step = 1,
            value = element.PrecisionBelow,
            mixed = mixed({ 'PrecisionBelow' }),
            callback = function(value)
                set({ 'PrecisionBelow' }, value, Apply.Text)
                page:Refresh()
            end,
        })
        precisionRow:Dropdown(L['Precision'], {
            width = 0.5,
            conditions = { shown, decimals },
            options = PRECISIONS,
            value = element.Precision,
            mixed = mixed({ 'Precision' }),
            callback = function(value) set({ 'Precision' }, value, Apply.Text) end,
        })
    end

    local fontShadow = element.FontShadow
    local function FlagsSummary()
        if not fontShadow.Enabled then
            return L['None']
        end
        local c = fontShadow.Color
        local swatch = format('|cff%02x%02x%02x%s|r', c[1] * 255, c[2] * 255, c[3] * 255, L['Color'])
        return format(L['Shadow %s with offset %d/%d'], swatch, fontShadow.OffsetX, fontShadow.OffsetY)
    end
    local flagsOpen, flagsHeader = SubSection(card, key .. ':shadow', L['Font Flags'], FlagsSummary())
    local function setShadow(path, value)
        set(path, value, Apply.Text)
        flagsHeader:SetSummary(FlagsSummary())
    end
    if flagsOpen then
        local toggleRow = card:Row(ROW_HEIGHT)
        toggleRow:Checkbox(L['Shadow'], {
            width = 0.5,
            conditions = { shown },
            value = fontShadow.Enabled,
            mixed = mixed({ 'FontShadow', 'Enabled' }),
            callback = function(checked)
                setShadow({ 'FontShadow', 'Enabled' }, checked)
                page:Refresh()
            end,
        })
        toggleRow:ColorPicker(L['Shadow Color'], {
            width = 0.5,
            conditions = { shown, shadow },
            value = fontShadow.Color,
            mixed = mixed({ 'FontShadow', 'Color' }),
            callback = function(r, g, b, a) setShadow({ 'FontShadow', 'Color' }, { r, g, b, a }) end,
        })

        local offsetRow = card:Row(ROW_HEIGHT)
        offsetRow:Slider(L['Shadow X'], {
            width = 0.5,
            conditions = { shown, shadow },
            min = -5,
            max = 5,
            step = 1,
            value = fontShadow.OffsetX,
            mixed = mixed({ 'FontShadow', 'OffsetX' }),
            callback = function(value) setShadow({ 'FontShadow', 'OffsetX' }, value) end,
        })
        offsetRow:Slider(L['Shadow Y'], {
            width = 0.5,
            conditions = { shown, shadow },
            min = -5,
            max = 5,
            step = 1,
            value = fontShadow.OffsetY,
            mixed = mixed({ 'FontShadow', 'OffsetY' }),
            callback = function(value) setShadow({ 'FontShadow', 'OffsetY' }, value) end,
        })

        local alignRow = card:Row(ROW_HEIGHT)
        if not main then
            alignRow:Dropdown(L['Rotate Text'], {
                width = 0.5,
                conditions = { shown },
                options = TEXT_ROTATIONS,
                value = element.Rotation,
                mixed = mixed({ 'Rotation' }),
                callback = function(value)
                    set({ 'Rotation' }, value, Apply.Text)
                    card:Rebuild() -- Bound To can't cut a rotated text short
                end,
            })
        end
        alignRow:Dropdown(L['Alignment'], {
            width = 0.5,
            conditions = { shown },
            tooltip = main and L['The side the text grows from, and how its lines line up.'] or L['Automatic aligns the text to the side it is anchored on.'],
            options = main and TEXT_ALIGNMENTS or TEXT_JUSTIFY,
            value = element.Justify,
            mixed = mixed({ 'Justify' }),
            callback = function(value) set({ 'Justify' }, value, Apply.Text) end,
        })

        local widthRow = card:Row(ROW_HEIGHT)
        widthRow:Dropdown(L['Width'], {
            width = 0.5,
            conditions = { shown, unbound },
            options = WIDTH_MODES,
            value = element.WidthMode,
            mixed = mixed({ 'WidthMode' }),
            callback = function(value)
                set({ 'WidthMode' }, value, Apply.Layout)
                page:Refresh()
            end,
        })
        widthRow:Slider(L['Fixed Width'], {
            width = 0.5,
            conditions = { shown, unbound, fixedWidth },
            min = 8,
            max = 256,
            step = 1,
            value = element.FixedWidth,
            mixed = mixed({ 'FixedWidth' }),
            callback = function(value) set({ 'FixedWidth' }, value, Apply.Layout) end,
        })
        card:Row(ROW_HEIGHT):Checkbox(L['Word Wrap'], {
            width = 0.5,
            conditions = { shown, unbound, fixedWidth },
            tooltip = L['Off cuts a text longer than the width short instead of wrapping it.'],
            value = element.WordWrap,
            mixed = mixed({ 'WordWrap' }),
            callback = function(checked) set({ 'WordWrap' }, checked, Apply.Text) end,
        })
    end
    if main then return end

    local position = element.Position
    local function AnchorSummary()
        local pointName = position.AnchorTo
        for _, point in ipairs(ANCHOR_POINTS) do
            if point.value == position.AnchorTo then
                pointName = point.text
            end
        end
        local summary = format(L["Anchored to frame's %s"], pointName)
        if position.XOffset == 0 and position.YOffset == 0 then
            return summary
        end
        return format(L['%s with offset %d/%d'], summary, position.XOffset, position.YOffset)
    end
    local anchorOpen, anchorHeader = SubSection(card, key .. ':anchor', L['Anchors'], AnchorSummary())
    local function setPosition(path, value)
        set(path, value, Apply.Position)
        anchorHeader:SetSummary(AnchorSummary())
    end
    if anchorOpen then
        local pointRow = card:Row(ROW_HEIGHT)
        pointRow:Dropdown(L['Anchor'], {
            width = 0.5,
            conditions = { shown },
            tooltip = L["The text's own point. Automatic keeps the text inside the icon at the frame's point."],
            options = TEXT_SELF_POINTS,
            value = position.AnchorFrom,
            mixed = mixed({ 'Position', 'AnchorFrom' }),
            callback = function(point)
                setPosition({ 'Position', 'AnchorFrom' }, point)
                card:Rebuild()
            end,
        })
        pointRow:Dropdown(L["To Frame's"], {
            width = 0.5,
            conditions = { shown },
            options = ANCHOR_POINTS,
            value = position.AnchorTo,
            mixed = mixed({ 'Position', 'AnchorTo' }),
            callback = function(point)
                setPosition({ 'Position', 'AnchorTo' }, point)
                card:Rebuild()
            end,
        })

        local offsetRow = card:Row(ROW_HEIGHT)
        offsetRow:Slider(L['X Offset'], {
            width = 0.5,
            conditions = { shown },
            min = -40,
            max = 40,
            step = 1,
            value = position.XOffset,
            mixed = mixed({ 'Position', 'XOffset' }),
            callback = function(value) setPosition({ 'Position', 'XOffset' }, value) end,
        })
        offsetRow:Slider(L['Y Offset'], {
            width = 0.5,
            conditions = { shown },
            min = -40,
            max = 40,
            step = 1,
            value = position.YOffset,
            mixed = mixed({ 'Position', 'YOffset' }),
            callback = function(value) setPosition({ 'Position', 'YOffset' }, value) end,
        })

        local siblings = ctx.siblings
        card:Row(ROW_HEIGHT):Dropdown(L['Bound To'], {
            width = 0.5,
            conditions = { shown, canBind },
            tooltip = L['Cuts a long text short there, with the X Offset as the gap.'],
            notice = BoundNotice(element, siblings, ctx.slot),
            options = BoundOptions(siblings, ctx.slot),
            value = element.BoundTo,
            mixed = mixed({ 'BoundTo' }),
            callback = function(value)
                set({ 'BoundTo' }, value, Apply.Text)
                card:Rebuild()
            end,
        })
    end
end

-- Border --

---@param card table
---@param page table
---@param element table
---@param set fun(path: string[], value: any, part: NorskenCore.Apply)
---@param mixed fun(path: (string|number)[], default: any?): KajiGUIMixedEntry[]?
---@param key string
---@param pipName string? a split power bar's "Rune", whose borders can repeat on each one
local function BorderRows(card, page, element, set, mixed, key, pipName)
    local shown = key .. ':shown'
    page:SetCondition(shown, function() return element.Enabled == true or mixed({ 'Enabled' }) end)

    local showRow = card:Row(ROW_HEIGHT)
    showRow:Checkbox(L['Show Border'], {
        width = pipName and 0.5 or 1,
        value = element.Enabled,
        mixed = mixed({ 'Enabled' }),
        callback = function(checked)
            set({ 'Enabled' }, checked, Apply.Visibility)
            page:Refresh()
        end,
    })
    if pipName then
        showRow:Checkbox(format(L['Each %s'], pipName), {
            width = 0.5,
            conditions = { shown },
            tooltip = format(L['Outline every %s instead of the whole bar.'], pipName),
            value = element.EachPip,
            mixed = mixed({ 'EachPip' }),
            callback = function(checked) set({ 'EachPip' }, checked or nil, Apply.Visibility) end,
        })
    end

    card:Row(ROW_HEIGHT):ColorPicker(L['Border Color'], {
        width = 1,
        conditions = { shown },
        value = element.Color,
        mixed = mixed({ 'Color' }),
        callback = function(r, g, b, a) set({ 'Color' }, { r, g, b, a }, Apply.Color) end,
    })

    local sizeRow = card:Row(ROW_HEIGHT)
    sizeRow:Slider(L['Border Size'], {
        width = 0.5,
        conditions = { shown },
        min = 1,
        max = 16,
        step = 1,
        value = element.Size,
        mixed = mixed({ 'Size' }),
        callback = function(value) set({ 'Size' }, value, Apply.Look) end,
    })
    sizeRow:Slider(L['Border Offset'], {
        width = 0.5,
        conditions = { shown },
        min = -10,
        max = 10,
        step = 1,
        value = element.Offset,
        mixed = mixed({ 'Offset' }),
        callback = function(value) set({ 'Offset' }, value, Apply.Look) end,
    })
end

-- Aura type texture --

local SHOW_ON = {
    { value = 'both',    text = L['Buffs & Debuffs'] },
    { value = 'helpful', text = L['Buffs'] },
    { value = 'harmful', text = L['Debuffs'] },
}
-- only a group with weapon enchants can leave its auras uncoloured and still draw something
local SHOW_ON_ENCHANTS = CopyTable(SHOW_ON)
SHOW_ON_ENCHANTS[#SHOW_ON_ENCHANTS + 1] = { value = 'enchants', text = L['None (Enchants Only)'] }

---The aura border art in its dispel type colour; on a weapon enchant, the enchant colour.
---@param card table
---@param page table
---@param element table read side
---@param set fun(path: (string|number)[], value: any, part: NorskenCore.Apply)
---@param mixed fun(path: (string|number)[], default: any?): KajiGUIMixedEntry[]?
---@param key string unique per element, for its conditions
---@param enchants boolean? the group shows weapon enchants, which always take the enchant colour
local function AuraTypeRows(card, page, element, set, mixed, key, enchants)
    local shown, typed = key .. ':shown', key .. ':typed'
    page:SetCondition(shown, function() return element.Enabled == true or mixed({ 'Enabled' }) end)
    page:SetCondition(typed, function()
        return element.ShowHelpful or element.ShowHarmful or mixed({ 'ShowHelpful' }) or mixed({ 'ShowHarmful' })
    end)

    local first = card:Row(ROW_HEIGHT)
    first:Checkbox(L['Show Aura Type Texture'], {
        width = 0.5,
        tooltip = L['The aura border art in the color of the aura\'s dispel type, or the enchant color on a weapon enchant.'],
        value = element.Enabled,
        mixed = mixed({ 'Enabled' }),
        callback = function(checked)
            set({ 'Enabled' }, checked, Apply.Visibility)
            page:Refresh()
        end,
    })
    -- the game's dispel palette has no alpha, so the texture's own goes on top
    first:Slider(L['Opacity'], {
        width = 0.5,
        conditions = { shown },
        min = 0,
        max = 1,
        step = 0.05,
        value = element.Alpha,
        mixed = mixed({ 'Alpha' }),
        callback = function(value) set({ 'Alpha' }, value, Apply.Color) end,
    })

    -- stored as the two flags the game takes; neither leaves only the enchants
    local options = enchants and SHOW_ON_ENCHANTS or SHOW_ON
    local helpful, harmful = element.ShowHelpful, element.ShowHarmful
    local showOn = helpful and harmful and 'both' or helpful and 'helpful' or harmful and 'harmful' or 'enchants'
    local kinds = card:Row(ROW_HEIGHT)
    kinds:Dropdown(L['Show On'], {
        width = 0.5,
        conditions = { shown },
        options = options,
        value = showOn,
        mixed = mixed({ 'ShowHelpful' }) or mixed({ 'ShowHarmful' }),
        callback = function(value)
            set({ 'ShowHelpful' }, value == 'both' or value == 'helpful', Apply.Visibility)
            set({ 'ShowHarmful' }, value == 'both' or value == 'harmful', Apply.Visibility)
            page:Refresh()
        end,
    })
    kinds:Checkbox(L['Show Without Dispel Type'], {
        width = 0.5,
        conditions = { shown, typed },
        value = element.DispelUntyped,
        mixed = mixed({ 'DispelUntyped' }),
        callback = function(checked) set({ 'DispelUntyped' }, checked, Apply.Visibility) end,
    })
end

-- Tint --

---A tint: a flat colour or a texture over the icon, coloured the way its Color Mode says.
---@param card table
---@param page table
---@param element table read side
---@param set fun(path: (string|number)[], value: any, part: NorskenCore.Apply)
---@param mixed fun(path: (string|number)[], default: any?): KajiGUIMixedEntry[]?
---@param key string unique per element, for its conditions
---@param modes { value: string, text: string }[] the colour modes this caller offers
function AuraLook.TintRows(card, page, element, set, mixed, key, modes)
    local shown, custom, typed = key .. ':shown', key .. ':custom', key .. ':typed'
    page:SetCondition(shown, function() return element.Enabled == true or mixed({ 'Enabled' }) end)
    page:SetCondition(custom, function() return element.ColorMode == 'custom' or mixed({ 'ColorMode' }) end)
    page:SetCondition(typed, function() return element.ColorMode == 'dispel' or mixed({ 'ColorMode' }) end)

    local first = card:Row(ROW_HEIGHT)
    first:Checkbox(L['Show Tint'], {
        width = 0.5,
        value = element.Enabled,
        mixed = mixed({ 'Enabled' }),
        callback = function(checked)
            set({ 'Enabled' }, checked, Apply.Visibility)
            page:Refresh()
        end,
    })
    first:Dropdown(L['Color Mode'], {
        width = 0.5,
        conditions = { shown },
        options = modes,
        value = element.ColorMode,
        mixed = mixed({ 'ColorMode' }),
        callback = function(value)
            set({ 'ColorMode' }, value, Apply.Color)
            page:Refresh()
        end,
    })

    local look = card:Row(ROW_HEIGHT)
    look:Dropdown(L['Texture'], {
        width = 0.5,
        conditions = { shown },
        media = 'statusbar',
        searchable = true,
        value = element.Texture,
        mixed = mixed({ 'Texture' }),
        tooltip = L['Leave empty for a flat color.'],
        callback = function(value) set({ 'Texture' }, value, Apply.Look) end,
    })
    look:Checkbox(L['Solid'], {
        width = 0.5,
        conditions = { shown },
        value = element.Solid,
        mixed = mixed({ 'Solid' }),
        tooltip = L['Draw the tint over the bar instead of adding to it, so alpha reads as real opacity.'],
        callback = function(checked) set({ 'Solid' }, checked, Apply.Look) end,
    })

    card:Row(ROW_HEIGHT):ColorPicker(L['Tint Color'], {
        width = 1,
        conditions = { shown, custom },
        value = element.Color,
        mixed = mixed({ 'Color' }),
        callback = function(r, g, b, a) set({ 'Color' }, { r, g, b, a }, Apply.Color) end,
    })
    -- the game's dispel palette has no alpha, so the tint's own goes on top
    local dispelRow = card:Row(ROW_HEIGHT)
    dispelRow:Slider(L['Opacity'], {
        width = 0.5,
        conditions = { shown, typed },
        min = 0,
        max = 1,
        step = 0.05,
        value = element.Color[4],
        mixed = mixed({ 'Color', 4 }),
        callback = function(value) set({ 'Color', 4 }, value, Apply.Color) end,
    })
    dispelRow:Checkbox(L['Show Without Dispel Type'], {
        width = 0.5,
        conditions = { shown, typed },
        value = element.DispelUntyped,
        mixed = mixed({ 'DispelUntyped' }),
        callback = function(checked) set({ 'DispelUntyped' }, checked or nil, Apply.Visibility) end,
    })
end

-- Sub elements --

---Rows standing between the sub elements, which a move crosses instead of swapping.
---@class AuraLookOverlays
---@field rows fun(slot: number) draws the rows sitting under element `slot`, 0 for under every element
---@field adjacent fun(slot: number, closestFirst: boolean): number? the row right at `slot`
---@field move fun(row: number, by: number) moves that row one element along

---@class AuraLookSubElements
---@field adds { [1]: string, [2]: string }[] the sub element kinds the Add buttons offer, with their labels
---@field tintModes { value: string, text: string }[]? the colour modes a tint offers, when `adds` has one
---@field enchants boolean? the group shows weapon enchants, see AuraTypeRows
---@field pipName string? a split power bar's "Rune"
---@field isValue (fun(trigger: table): boolean)? see TextRows
---@field codes (fun(triggers: table[]): AuraLookCodeSection[])? see TextRows
---@field checkCount (fun(text: string, display: table): boolean, string?)? see TextRows
---@field dropped table<table, string>? texts an aura button leaves empty, see Core:DroppedAuraTexts
---@field auraGroup boolean? an aura group's button, whose dropped texts are found here
---@field rows fun(card: table, page: table, element: table, set: function, mixed: function, key: string)? kinds this file doesn't draw
---@field remap fun(display: table, remap: fun(n: number): number?, index: number, by: number?)? `by` 1 copied, -1 removed
---@field overlays AuraLookOverlays?

---The sub element list: a section per element, then the Add buttons.
---@param card table
---@param page table
---@param displays table[] edited together; writes reach every one
---@param apply fun(part: NorskenCore.Apply)
---@param opts AuraLookSubElements
function AuraLook.SubElements(card, page, displays, apply, opts)
    local first = displays[1]
    first.SubRegions = first.SubRegions or {}

    -- every display must hold the same kinds of element in the same order
    for i = 2, #displays do
        local other = displays[i].SubRegions or {}
        local differs = #other ~= #first.SubRegions
        for index, element in ipairs(first.SubRegions) do
            differs = differs or not other[index] or other[index].type ~= element.type
        end
        if differs then
            card:Row(ROW_HEIGHT):Text(nil, { width = 1, text = L['These icons have different sub elements; edit them per icon.'], bgMode = 'hide' })
            return
        end
    end

    local function Each(fn)
        for _, display in ipairs(displays) do
            display.SubRegions = display.SubRegions or {}
            fn(display.SubRegions, display)
        end
        apply(Apply.Look)
        card:Rebuild()
    end
    local function Remap(display, remap, index, by)
        Core:RemapBoundTexts(display.SubRegions, remap)
        if opts.remap then
            opts.remap(display, remap, index, by)
        end
    end

    local overlays = opts.overlays
    local function OverlayRows(slot)
        if overlays then
            overlays.rows(slot)
        end
    end
    local function Adjacent(slot, closestFirst)
        return overlays and overlays.adjacent(slot, closestFirst)
    end

    -- texts an aura button leaves empty, as an earlier one took the game's slot for them
    local dropped = opts.dropped or opts.auraGroup and Core:DroppedGroupTexts(first.SubRegions, first.Trigger)

    local counts = {}
    local elements = first.SubRegions
    OverlayRows(0)
    for index, element in ipairs(elements) do
        counts[element.type] = (counts[element.type] or 0) + 1
        local title = format('%s %d', SUBREGION_NAMES[element.type] or element.type, counts[element.type])
        local key = 'cdm:sub:' .. first.type .. ':' .. index .. ':' .. element.type -- a mixed selection has a list per type

        local function set(path, value, part)
            for _, display in ipairs(displays) do
                AuraLook.Assign(display.SubRegions[index], path, value)
            end
            apply(part)
        end
        -- the same layout on all of them, so this is each one's element at this index
        local mixed = AuraLook.Differ(displays, function(display) return display.SubRegions[index] end)

        local above, below = Adjacent(index - 1, false), Adjacent(index, true)
        local slot = dropped and dropped[element] or nil
        local notice
        if element.type == 'text' then
            local notes, level = TextNotes(element.Text, first, opts.isValue, slot, opts.checkCount)
            notice = level == 'warning' and { text = notes } or nil
        end
        local expanded = Section(card, key, title, {
            -- Seen without opening the section
            notice = notice,
            onMoveUp = above and function() overlays.move(above, 1) end or index > 1 and function()
                Each(function(list, display)
                    list[index], list[index - 1] = list[index - 1], list[index]
                    Remap(display, function(n) return n == index and index - 1 or n == index - 1 and index or n end, index)
                end)
            end or nil,
            onMoveDown = below and function() overlays.move(below, -1) end or index < #elements and function()
                Each(function(list, display)
                    list[index], list[index + 1] = list[index + 1], list[index]
                    Remap(display, function(n) return n == index and index + 1 or n == index + 1 and index or n end, index)
                end)
            end or nil,
            onDuplicate = function()
                Each(function(list, display)
                    tinsert(list, index + 1, CopyTable(list[index]))
                    Remap(display, function(n) return n > index and n + 1 or n end, index, 1)
                end)
            end,
            onDelete = function()
                Each(function(list, display)
                    tremove(list, index)
                    Remap(display, function(n)
                        if n == index then return nil end
                        return n > index and n - 1 or n
                    end, index, -1)
                end)
            end,
        })

        if expanded then
            if element.type == 'text' then
                AuraLook.TextRows(card, page, element, set, mixed, key, {
                    displays = displays,
                    slot = index,
                    siblings = elements,
                    pipName = opts.pipName,
                    dropped = slot,
                    isValue = opts.isValue,
                    codes = opts.codes,
                    checkCount = opts.checkCount,
                })
            elseif element.type == 'border' then
                BorderRows(card, page, element, set, mixed, key, opts.pipName)
            elseif element.type == 'auratype' then
                AuraTypeRows(card, page, element, set, mixed, key, opts.enchants)
            elseif element.type == 'tint' then
                AuraLook.TintRows(card, page, element, set, mixed, key, opts.tintModes)
            elseif opts.rows then
                opts.rows(card, page, element, set, mixed, key)
            end
        end
        OverlayRows(index)
    end
    card:EndSection()
    card:Separator()

    local btnH = 24
    local adds = opts.adds
    local addRow
    for i, add in ipairs(adds) do
        if i % 2 == 1 then
            addRow = card:Row(btnH)
        end
        addRow:Button(add[2], {
            width = (i % 2 == 1 and i == #adds) and 1 or 0.5, -- a button alone on its row fills it
            height = btnH,
            callback = function()
                Each(function(list) list[#list + 1] = Core:NewSubRegion(add[1]) end)
            end,
        })
    end
end

-- Aura group --

---An aura group's extra Dynamic Group rows: the game sorts its auras and caps each trigger.
---@param card table
---@param db table the aura group's settings
---@param apply fun(part: NorskenCore.Apply)
function AuraLook.AuraGroupCountRows(card, db, apply)
    local function Set(key)
        return function(value)
            db[key] = value
            apply(Apply.Layout)
        end
    end

    local sortRow = card:Row(ROW_HEIGHT)
    sortRow:Dropdown(L['Sort Method'], { width = 0.5, options = Core.GUIAuraCards.SortMethods, value = db.sortMethod, callback = Set('sortMethod') })
    sortRow:Dropdown(L['Sort Direction'], { width = 0.5, options = Core.GUIAuraCards.SortDirections, value = db.sortDirection, callback = Set('sortDirection') })

    local countRow = card:Row(ROW_HEIGHT_LAST, 0)
    countRow:Slider(L['Auras Per Trigger'], {
        width = 0.5,
        tooltip = L['Each trigger shows up to this many, so several triggers can show more in total.'],
        min = 1,
        max = 40,
        step = 1,
        value = db.maxFrameCount,
        callback = Set('maxFrameCount'),
    })
    countRow:Slider(L['Preview Limit'], {
        width = 0.5,
        tooltip = L['How many auras the preview and the mover box show. The real auras are left alone.'],
        min = 1,
        max = 40,
        step = 1,
        value = db.previewLimit,
        callback = Set('previewLimit'),
    })
end

---An aura group's Display card: icon, swipe, timer text, size and general settings,
---then the sub elements, which `subElements` draws with the caller's own hooks.
---@param card table
---@param page table
---@param style table
---@param set fun(path: string[], value: any, part: NorskenCore.Apply)
---@param mixed fun(path: (string|number)[], default: any?): KajiGUIMixedEntry[]?
---@param noGeneral boolean? General sits on a card of its own, for a selection of several types
---@param subElements fun()
function AuraLook.AuraGroupRows(card, page, style, set, mixed, noGeneral, subElements)
    if Section(card, 'icon', L['Icon Settings']) then
        AuraLook.IconSettings(card, page, style, set, mixed, AuraLook.DispelIconRows)
    end
    if Section(card, 'swipe', L['Swipe Settings']) then
        AuraLook.SwipeSettings(card, page, style, set, mixed, true)
    end
    -- an aura group has no triggers to pick a countdown from
    if Section(card, 'timerText', L['Timer Text Settings']) then
        AuraLook.TimerTextSettings(card, page, style, set, mixed, {})
    end
    -- the group is placed on its own tab, its buttons by the game
    AuraLook.Heading(card, L['Layout'])
    if Section(card, 'size:auragroup', L['Size Settings']) then
        AuraLook.SizeRows(card, style, set, mixed, 128)
    end
    if not noGeneral and Section(card, 'general', L['General']) then
        AuraLook.GeneralSettings(card, page, style, set, mixed, false, true)
    end

    AuraLook.Heading(card, L['Sub Elements'])
    subElements()
end

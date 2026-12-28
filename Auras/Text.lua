---@class NorskenCore
local Core = select(2, ...)
local RaidMarkerTexture = Core.RaidMarkerTexture

local canaccessvalue = canaccessvalue
local strmatch = string.match
local strupper = string.upper
local strfind = string.find
local tonumber = tonumber
local tostring = tostring
local gsub = string.gsub
local ipairs = ipairs
local abs = math.abs
local pairs = pairs
local PI = math.pi

local BindingProperty = Enum.DurationTextBindingProperty

Core.LITERAL_PERCENT = '\001'              -- A typed %%, until the text's kind decides how a percent sign is written
Core.CASTER_PATTERN = '%%%d*%.?casterName' -- %casterName or %2.casterName, see ApplyAuraLook
Core.UNIT_NAME_PATTERN = '%%unitName'      -- The unit an event trigger fired for, formatted as %casterName
Core.TRIGGER_TOKEN_PATTERN = '%%(%d+)%.'   -- The trigger any %N. token reads, %2.p to %2.casterName

local UNIT_NAME_PATTERN = Core.UNIT_NAME_PATTERN
local LITERAL_PERCENT = Core.LITERAL_PERCENT
local CASTER_PATTERN = Core.CASTER_PATTERN

-- %p is the time left and %t the total, both rendered by the duration binding
local DURATION_TOKENS = {
    p = BindingProperty.RemainingDuration,
    t = BindingProperty.TotalDuration,
}

local TEXT_ROTATIONS = {
    LEFT = PI / 2,
    RIGHT = -PI / 2
}

---Whether a text has duration (%p/%t) or charge (%s) tokens and which trigger %N. reads
---@param text string
---@return boolean duration, boolean charges, number? source
function Core:ClassifyText(text)
    return strfind(text, '%%%d*%.?[pt]') ~= nil, strfind(text, '%%%d*%.?s') ~= nil, tonumber(strmatch(text, '%%(%d+)%.[pts]'))
end

---@param texture number|string
---@return string
local function IconMarkup(texture)
    return '|T' .. texture .. ':0|t'
end

---@param mark string
---@return string?
local function RaidMarker(mark)
    local index = tonumber(mark)
    if index and index >= 1 and index <= 8 then
        return IconMarkup(RaidMarkerTexture .. index)
    end
end

---@param addon NorskenCore whose theme colors a theme name
---@param element NorskenCore.SubElement
---@param name string?
---@return string?
local function FormatName(addon, element, name)
    if not name then return nil end

    -- One UTF-8 character, for non-Latin clients
    if element.NameFormat == 'initial' then
        name = strmatch(name, '^[%z\1-\127\194-\244][\128-\191]*') or ''
    elseif element.NameFormat == 'upper' then
        name = strupper(name)
    end

    -- Custom keeps the text's own Color
    if element.NameColor == 'class' then
        return Core:ColorTextByClass(name, Core.MyClass)
    elseif element.NameColor == 'theme' then
        return addon.GUI:AccentText(name)
    end

    return name
end

-- The text being expanded, so its replacers need no new closures per call
local expandAddon ---@type NorskenCore
local expandElement ---@type NorskenCore.SubElement
local expandSpellName ---@type string
local expandTexture ---@type (number|string)?
local expandTriggers ---@type table[]?
local expandReader ---@type NorskenCore.AuraTextReader?
local expandUnitGUID ---@type string?
local expandTokens ---@type (fun(index: number?, name: string): string?)?

---@return string
local function CasterName()
    local previewing = expandReader and expandReader.previewing
    return previewing and Core:FormatUnit(nil, expandElement.CasterClassColor, expandElement.CasterRealm, true) or ''
end

---@return string
local function UnitName()
    if not (expandUnitGUID or (expandReader and expandReader.previewing)) then
        return ''
    end
    local name = Core:FormatUnit(expandUnitGUID, expandElement.CasterClassColor, expandElement.CasterRealm)
    -- The texts are built with gsub, which can't take a secret, so that name writes nothing
    if not canaccessvalue(name) then
        return ''
    end
    return name
end

---@param index string
---@param name string
---@return string?
local function TokenValue(index, name)
    return expandTokens(tonumber(index), name)
end

---@param index string
---@return string
local function TriggerIcon(index)
    local trigger = expandTriggers and expandTriggers[tonumber(index)]
    local icon = trigger and expandReader and expandReader:GetTriggerTexture(trigger)
    return icon and IconMarkup(icon) or ''
end

---@return string
local function OwnIcon()
    return expandTexture and IconMarkup(expandTexture) or ''
end

---@param index string
---@return string
local function TriggerName(index)
    local trigger = expandTriggers and expandTriggers[tonumber(index)]
    return FormatName(expandAddon, expandElement, trigger and expandReader and expandReader:GetTriggerName(trigger)) or ''
end

---@return string?
local function OwnName()
    return FormatName(expandAddon, expandElement, expandSpellName)
end

---The text with %n, %N.n, %i, %N.i, %casterName, %unitName, \n and {rt1}..{rt8} filled in
---%% stays LITERAL_PERCENT until the text's kind writes the sign
---@param element NorskenCore.SubElement
---@param spellName string
---@param texture number|string?
---@param triggers table[]? the display's triggers, only ever handed to reader
---@param reader NorskenCore.AuraTextReader?
---@param unitGUID string? whose name %unitName writes
---@param tokens (fun(index: number?, name: string): string?)? a trigger's named tokens
---@return string
function Core:ExpandText(element, spellName, texture, triggers, reader, unitGUID, tokens)
    expandAddon, expandElement, expandSpellName, expandTexture = self, element, spellName, texture
    expandTriggers, expandReader, expandUnitGUID, expandTokens = triggers, reader, unitGUID, tokens

    local raw = gsub(element.Text, '%%%%', LITERAL_PERCENT)
    -- Only an aura button knows its caster, as a whole text, a preview shows the player
    raw = gsub(raw, CASTER_PATTERN, CasterName)
    raw = gsub(raw, UNIT_NAME_PATTERN, UnitName)
    -- Before %n and %i, which would take a token's first letter
    if tokens then
        raw = gsub(raw, '%%(%d*)%.?(%a+)', TokenValue)
    end
    raw = gsub(raw, '\\n', '\n')
    raw = gsub(raw, '{rt(%d)}', RaidMarker)
    raw = gsub(raw, '%%(%d+)%.i', TriggerIcon)
    raw = gsub(raw, '%%i', OwnIcon)
    raw = gsub(raw, '%%(%d+)%.n', TriggerName)

    return (gsub(raw, '%%n', OwnName))
end

-- The format being built, so DurationComponent needs no new closure per call
local durationComponents ---@type DurationTextBindingFormatComponent[]
local durationFormatter ---@type NumericFormatter

---@param token string
---@return string
local function DurationComponent(token)
    durationComponents[#durationComponents + 1] = { property = DURATION_TOKENS[token], formatter = durationFormatter }
    return '{}'
end

---A %p/%t text as a binding format, a '{}' per token and a component that renders each
---@param raw string
---@param element NorskenCore.SubElement
---@param global NumericFormatter? a Global time format text's, plain breakpoints when nil
---@return string format, DurationTextBindingFormatComponent[] components
function Core:DurationTextFormat(raw, element, global)
    local formatter = element.TimeFormat == 'custom'
        and Core:GetPrecisionDurationFormatter(element.PrecisionBelow, element.Precision)
        or global or Core:GetAuraDurationFormatter()

    local components = {}
    durationComponents, durationFormatter = components, formatter
    local format = gsub(raw, '%%%d*%.?([pt])', DurationComponent)
    format = gsub(format, '%%%d*%.?s', '')

    return (gsub(format, LITERAL_PERCENT, '%%')), components
end

---@param element NorskenCore.SubElement
---@return string from the text's own point
---@return string to the frame point it hangs from
local function TextPoints(element)
    local position = element.Position
    return position.AnchorFrom ~= 'AUTO' and position.AnchorFrom or position.AnchorTo, position.AnchorTo
end

---The text's own point on the frame's point, then alignment, rotation and width
---@param fs FontString
---@param element NorskenCore.SubElement
---@param parent Frame
---@param pin string? the frame point a text display's text takes instead
function Core:PlaceText(fs, element, parent, pin)
    local position = element.Position
    local from, to = TextPoints(element)
    from, to = pin or from, pin or to
    fs:SetFontJustify(from, parent, nil, nil, true, { {
        point = from,
        relTo = parent,
        relPoint = to,
        offsetX = pin and 0 or position.XOffset,
        offsetY = pin and 0 or position.YOffset
    }, })
    if element.Justify ~= 'AUTO' then
        fs:SetJustifyH(element.Justify)
    end
    fs:SetRotation(TEXT_ROTATIONS[element.Rotation] or 0)

    local fixed = element.WidthMode == 'fixed'
    local wrap = not fixed or element.WordWrap
    fs:SetWidth(fixed and element.FixedWidth or 0)
    fs:SetWordWrap(wrap)
    fs:SetNonSpaceWrap(wrap)
end

---Whether a text has a far side Bound To can cut it short on
---@param element NorskenCore.SubElement
---@return boolean
function Core:CanBindText(element)
    return element.Rotation == 'NONE' and Core:GetFarSide(TextPoints(element)) ~= nil
end

---The text a text's Bound To stops it at
---@param subRegions NorskenCore.SubElement[]
---@param index number
---@return number? target its place in the list, nil for the frame's edge or texts bound in a circle
function Core:GetBoundText(subRegions, index)
    local target = tonumber(subRegions[index].BoundTo)
    local at = target
    -- The game errors on anchors that lead back to themselves
    for _ = 1, #subRegions do
        if not at then break end
        if at == index then return nil end
        at = Core:CanBindText(subRegions[at]) and tonumber(subRegions[at].BoundTo) or nil
    end

    return target
end

---Cut each bound text short, once all are placed as one can be bound to a later one
---@param subRegions NorskenCore.SubElement[]
---@param parent Frame
---@param strings table<number, FontString> the shown ones, by text ordinal
---@param others table<number, FontString>? stand in for a text strings doesn't have
function Core:BindTexts(subRegions, parent, strings, others)
    local ordinals, ordinal = {}, 0
    for index, element in ipairs(subRegions) do
        if element.type == 'text' then
            ordinal = ordinal + 1
            ordinals[index] = ordinal
        end
    end

    for index, own in pairs(ordinals) do
        local fs, element = strings[own], subRegions[index]
        if fs and element.BoundTo ~= 'none' and Core:CanBindText(element) then
            local to = Core:GetBoundText(subRegions, index)
            local target = to and (strings[ordinals[to]] or others and others[ordinals[to]])
            local position = element.Position
            -- Level with its own height, so the target's can't pull it up or down
            local offsetY = position.YOffset - (target and subRegions[to].Position.YOffset or 0)
            local from, hangsFrom = TextPoints(element)
            local edge = Core:GetBoundEdge(from, hangsFrom, target or parent, not target, abs(position.XOffset), offsetY)
            ---@cast edge -?
            fs:NCSetPoint(edge.point, edge.relTo, edge.relPoint, edge.offsetX, edge.offsetY)
            fs:SetWidth(0)
            fs:SetWordWrap(false)
            fs:SetNonSpaceWrap(false)
        end
    end
end

---Follow texts that moved in the list, one bound to a removed text takes the frame's edge
---@param subRegions NorskenCore.SubElement[]
---@param map fun(index: number): number?
function Core:RemapBoundTexts(subRegions, map)
    for _, element in ipairs(subRegions) do
        local target = tonumber(element.BoundTo)
        if target then
            element.BoundTo = tostring(map(target) or 'frame')
        end
    end
end

---The formatter and color curve the shared Duration Text settings give a time left
---@return NumericFormatter formatter
---@return ColorCurveObject? curve nil unless the colors follow the curve
function Core:GetSharedDurationText()
    local mode = Core:GetSharedDurationMode()
    local single = mode == 'single' and Core:GetSharedSettings().globalMedia.durationSingleColorValue or nil
    return Core:GetAuraDurationFormatter(mode == 'breakpoint', single), mode == 'curve' and Core.curves.AuraDurationColor or nil
end

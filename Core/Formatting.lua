---@class NorskenCore
local Core = select(2, ...)

local CreateColor = CreateColor
local format = string.format
local tconcat = table.concat
local tostring = tostring
local floor = math.floor
local ipairs = ipairs
local unpack = unpack
local max = math.max

local CreateNumericRuleFormatter = C_StringUtil.CreateNumericRuleFormatter
local CreateColorCurve = C_CurveUtil.CreateColorCurve

local NumericRuleFormatRounding = Enum.NumericRuleFormatRounding
local LuaCurveType = Enum.LuaCurveType

Core.MINUTES_SECONDS_FORMAT = '%d:%02d' -- The one breakpoint format with two numbers, 2:10

-- The styles FormatTime knows, with a sample for the pickers
-- MM:SS.f is left out, as only a timer refreshing fast enough for tenths offers it
Core.TimeFormats = {
    ['MM:SS']  = '01:30',
    ['M:SS']   = '1:30',
    ['MmSs']   = '01m 30s',
    ['MmSs_c'] = '1m 30s',
    ['Ss']     = '90s',
    ['S']      = '90',
    ['Smart']  = '1m / 30s',
}

-- What can sit between two parts of a text, filled in place as GUI files keep it from load
Core.Separators = {}
Core:OnLanguageSet(function()
    local separators = Core.Separators
    separators['||'] = '|'
    separators['-'] = '-'
    separators['/'] = '/'
    separators[' '] = Core.L['Space']
    separators['•'] = '•'
    separators['>'] = '>'
    separators['>>'] = '>>'
    separators['»'] = '»'
end)

-- Time --

---Format a duration in seconds into one of the TimeFormats styles
---@param seconds number
---@param style? string a TimeFormats key or 'MM:SS.f', MM:SS when left out
---@return string
function Core:FormatTime(seconds, style)
    if seconds < 0 then
        seconds = 0
    end

    if style == 'MM:SS.f' then
        -- Keep the fraction instead of rounding to whole seconds
        local whole = floor(seconds)
        local tenths = floor((seconds - whole) * 10)
        return format('%02d:%02d.%d', floor(whole / 60), whole % 60, tenths)
    end

    local total = floor(seconds + 0.5)
    local mins = floor(total / 60)
    local secs = total % 60

    if style == 'M:SS' then
        return format('%d:%02d', mins, secs)
    elseif style == 'MmSs' then
        return format('%02dm %02ds', mins, secs)
    elseif style == 'MmSs_c' then
        if mins > 0 then
            return format('%dm %ds', mins, secs)
        end
        return format('%ds', secs)
    elseif style == 'Ss' then
        return format('%ds', total)
    elseif style == 'S' then
        return tostring(total)
    elseif style == 'Smart' then
        if total >= 60 then
            return format('%dm', mins)
        end
        return format('%ds', total)
    end

    return format('%02d:%02d', mins, secs)
end

-- Tokens --

local TOKEN_NORMAL = 0
local TOKEN_PERCENT = 1
local TOKEN_PLACEHOLDER = 2

-- Add the literal run from first to before stop, wrapped when asked
---@param result string[]
---@param template string
---@param first integer
---@param stop integer
---@param wrapLiteral? fun(text: string): string
local function FlushLiteral(result, template, first, stop, wrapLiteral)
    if stop > first then
        local text = template:sub(first, stop - 1)
        result[#result + 1] = wrapLiteral and wrapLiteral(text) or text
    end
end

---Turn tokens in a format string into their texts, in the WA style where %p is a timer
---@param template string
---@param replacements table<string, string> token name without its %, to its text
---@param wrapLiteral? fun(text: string): string wraps each literal run, to color it
---@return string
function Core:FormatTokens(template, replacements, wrapLiteral)
    local result = {}
    local state = TOKEN_NORMAL
    local pos, len = 1, #template
    local braced = false
    -- First char of the pending literal run
    local literalStart = 1
    -- The % that opened the current token
    local percentStart
    -- First char of the current token name
    local nameStart

    while pos <= len do
        local byte = template:byte(pos)

        if state == TOKEN_NORMAL then
            if byte == 37 then -- %
                state = TOKEN_PERCENT
                percentStart = pos
            end
        elseif state == TOKEN_PERCENT then
            if byte == 37 then
                -- %% is one literal %, so the second starts the next run
                FlushLiteral(result, template, literalStart, percentStart, wrapLiteral)
                literalStart = pos
                state = TOKEN_NORMAL
            elseif byte == 123 then -- %{
                nameStart = pos + 1
                braced = true
                state = TOKEN_PLACEHOLDER
            elseif (byte >= 97 and byte <= 122) or (byte >= 65 and byte <= 90) or (byte >= 48 and byte <= 57) then
                nameStart = pos
                braced = false
                state = TOKEN_PLACEHOLDER
            else
                -- A % before punctuation or a space stays part of the literal run
                state = TOKEN_NORMAL
            end
        elseif state == TOKEN_PLACEHOLDER then
            local finished, nameEnd, consumeTerminator
            if braced then
                if byte == 125 then -- }
                    finished, nameEnd, consumeTerminator = true, pos - 1, true
                end
            elseif not ((byte >= 97 and byte <= 122) or (byte >= 65 and byte <= 90) or (byte >= 48 and byte <= 57)) then
                finished, nameEnd, consumeTerminator = true, pos - 1, false
            end

            if finished then
                local seg = replacements[template:sub(nameStart, nameEnd)]
                if seg then
                    FlushLiteral(result, template, literalStart, percentStart, wrapLiteral)
                    result[#result + 1] = seg
                    literalStart = consumeTerminator and pos + 1 or pos
                end
                -- Unknown token, leave literalStart put so the whole "%name" stays literal

                if not consumeTerminator and byte == 37 then
                    -- The terminator is itself the start of another token
                    state = TOKEN_PERCENT
                    percentStart = pos
                else
                    state = TOKEN_NORMAL
                end
            end
        end

        pos = pos + 1
    end

    -- An unbraced token can run to the end of the string
    if state == TOKEN_PLACEHOLDER and not braced then
        local seg = replacements[template:sub(nameStart, len)]
        if seg then
            FlushLiteral(result, template, literalStart, percentStart, wrapLiteral)
            result[#result + 1] = seg
            literalStart = len + 1
        end
    end

    FlushLiteral(result, template, literalStart, len + 1, wrapLiteral)

    return tconcat(result)
end

-- Aura duration text --

local POINT_KEYS = { 'pointOne', 'pointTwo', 'pointThree', 'pointFour', 'pointFive', 'pointSix' }
local COLOR_KEYS = { 'colorOne', 'colorTwo', 'colorThree', 'colorFour', 'colorFive', 'colorSix' }

local formatterCache = {}

local stepCurve
local stepCurveKey

---Minutes, hours and days round to nearest, seconds round up so a timer never reads 0
---@param fmt string
---@return number div seconds per displayed unit
---@return number step
---@return boolean nearest
function Core:GetDurationFormatUnit(fmt)
    -- Days end in dd, as a bare d$ would also match the seconds' %d
    if fmt:find('dd$') then
        return 86400, 1, true
    end
    if fmt:find('h$') then
        return 3600, 1, true
    end
    if fmt:find('m$') then
        return 60, 1, true
    end
    return 1, fmt:find('%.1f') and 0.1 or 1, false
end

---@param fmt string
---@return table component
local function DurationComponent(fmt)
    local div, step, nearest = Core:GetDurationFormatUnit(fmt)
    -- Seconds leave div out, as the formatter was always fed them
    local rounding = nearest and NumericRuleFormatRounding.Nearest or NumericRuleFormatRounding.Up
    return { div = div ~= 1 and div or nil, step = step, rounding = rounding }
end

-- Each breakpoint's rgba, nil when the format strings stay uncolored
---@param useBreakpointColors? boolean
---@param singleColor? number[]
---@return number[][]?
local function ResolveBreakpointColors(useBreakpointColors, singleColor)
    if singleColor then
        local colors = {}
        for i = 1, #COLOR_KEYS do
            colors[i] = singleColor
        end
        return colors
    elseif not useBreakpointColors then
        return nil
    end

    local stored = Core:GetSharedSettings().globalMedia.profileColorBreakPoint
    local colors = {}
    for i = 1, #COLOR_KEYS do
        colors[i] = stored[COLOR_KEYS[i]]
    end
    return colors
end

-- Where each breakpoint starts, in seconds
---@return number[]
local function BreakpointStarts()
    local points = Core:GetSharedSettings().globalMedia.profileBreakPoints
    local starts = {}
    for i = 1, #POINT_KEYS do
        -- Point one starts at 0 so short durations are covered, the rest only stay ascending
        starts[i] = (i == 1) and 0 or max(points[POINT_KEYS[i]].threshold, starts[i - 1] + 1)
    end
    return starts
end

---@param colors? number[][] each breakpoint's rgba
---@return table[]
local function BuildDurationBreakpoints(colors)
    local points = Core:GetSharedSettings().globalMedia.profileBreakPoints
    local starts = BreakpointStarts()
    local breakpoints = {}

    for i = 1, #POINT_KEYS do
        local point = points[POINT_KEYS[i]]
        local threshold = starts[i]
        local pattern = colors and CreateColor(unpack(colors[i])):WrapTextInColorCode(point.format) or point.format

        if point.format == Core.MINUTES_SECONDS_FORMAT then
            -- Whole seconds rounded up first, like the seconds formats, then split into minutes
            breakpoints[i] = {
                threshold = threshold,
                step = 1,
                rounding = NumericRuleFormatRounding.Up,
                format = pattern,
                components = {
                    { div = 60, step = 1, rounding = NumericRuleFormatRounding.Down },
                    { mod = 60, step = 1, rounding = NumericRuleFormatRounding.Down },
                },
            }
        else
            breakpoints[i] = {
                threshold = threshold,
                format = pattern,
                components = { DurationComponent(point.format) },
            }
        end
    end

    return breakpoints
end

---A text's own Time Format, decimals under a threshold, then whole seconds, m, h and d
---@param below number seconds, 0 for no decimals
---@param precision number decimals, 1 or 2
---@return table formatter
function Core:GetPrecisionDurationFormatter(below, precision)
    local key = 'precision:' .. below .. ':' .. precision
    local formatter = formatterCache[key]
    if not formatter then
        local breakpoints = {}
        if below > 0 then
            local component = { step = 10 ^ -precision, rounding = NumericRuleFormatRounding.Up }
            breakpoints[1] = { threshold = 0, format = '%.' .. precision .. 'f', components = { component } }
        end
        if below < 60 then
            breakpoints[#breakpoints + 1] = { threshold = below, format = '%d', components = { DurationComponent('%d') } }
        end
        breakpoints[#breakpoints + 1] = { threshold = 60, format = '%dm', components = { DurationComponent('%dm') } }
        breakpoints[#breakpoints + 1] = { threshold = 3600, format = '%dh', components = { DurationComponent('%dh') } }
        breakpoints[#breakpoints + 1] = { threshold = 86400, format = '%dd', components = { DurationComponent('%dd') } }
        formatter = CreateNumericRuleFormatter()
        formatter:SetBreakpoints(breakpoints)
        formatterCache[key] = formatter
    end
    return formatter
end

function Core:RefreshAuraDurationFormatter()
    formatterCache = {}
end

---Aura duration text formatter, tenths below the second breakpoint, then seconds, m, h and d
---@param useBreakpointColors? boolean color each breakpoint's format, so it changes color at once
---@param singleColor? number[] one rgba for every breakpoint
---@return table formatter for SetDurationText's textFormatter option
function Core:GetAuraDurationFormatter(useBreakpointColors, singleColor)
    local key = singleColor and tconcat(singleColor, ':') or useBreakpointColors and 'breakpoint' or 'plain'

    local formatter = formatterCache[key]
    if not formatter then
        formatter = CreateNumericRuleFormatter()
        formatter:SetBreakpoints(BuildDurationBreakpoints(ResolveBreakpointColors(useBreakpointColors, singleColor)))
        formatterCache[key] = formatter
    end

    return formatter
end

---How the shared Duration Text colors a time left, fading when none is picked
---@return 'single'|'breakpoint'|'curve'
function Core:GetSharedDurationMode()
    local media = Core:GetSharedSettings().globalMedia
    if media.durationSingleColor then
        return 'single'
    elseif media.durationBreakpointColors then
        return 'breakpoint'
    end
    return 'curve'
end

---The shared Duration Text colors as one curve on the time left, whichever the mode
---@return ColorCurveObject
function Core:GetSharedDurationColorCurve()
    local mode = Core:GetSharedDurationMode()
    if mode == 'curve' then
        return Core.curves.AuraDurationColor
    end

    -- Every shared change bumps SharedVersion, so nothing has to refresh this
    local key = mode .. Core.SharedVersion
    if stepCurveKey ~= key then
        local media = Core:GetSharedSettings().globalMedia
        local colors = ResolveBreakpointColors(true, mode == 'single' and media.durationSingleColorValue or nil)
        ---@cast colors -nil
        local curve = CreateColorCurve()
        curve:SetType(LuaCurveType.Step)
        -- The first step reaches below zero, where nothing reads
        curve:AddPoint(-1, CreateColor(unpack(colors[1])))
        for i, start in ipairs(BreakpointStarts()) do
            curve:AddPoint(start, CreateColor(unpack(colors[i])))
        end
        stepCurve = curve
        stepCurveKey = key
    end
    return stepCurve
end

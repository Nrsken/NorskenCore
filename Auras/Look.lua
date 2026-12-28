---@class NorskenCore
local Core = select(2, ...)
local LITERAL_PERCENT = Core.LITERAL_PERCENT

--[[
Puts a resolved look on a native AuraButton. NorskenAuras works out what conditions, overlays and bars change first,
the unit frames hand over their saved look as it is
]]

local CreateFrame = CreateFrame
local strmatch = string.match
local tconcat = table.concat
local strfind = string.find
local strtrim = string.trim
local tonumber = tonumber
local tostring = tostring
local gsub = string.gsub
local sort = table.sort
local ipairs = ipairs
local select = select
local unpack = unpack
local max = math.max
local rad = math.rad
local pairs = pairs
local type = type

local DispelTextureStyle = Enum.CustomAuraButtonDispelTypeTextureStyle
local BindingProperty = Enum.DurationTextBindingProperty

-- The border and pandemic art our aura buttons draw
Core.AURA_OVERLAY_TEXTURE = Core.Media.GUITextures .. 'AuraOverlay.png'

local CASTER_TEXT = '^' .. Core.CASTER_PATTERN .. '$' -- The game writes the whole text

-- What the game writes into a text itself, one of each per button
local SLOT_ROLES = { time = true, count = true, caster = true, name = true }

-- One of the game's slots (time, count, caster, name), another trigger's value (sourced)
-- or plain (static), nil when the text doesn't show on this button
---@param element NorskenCore.SubElement
---@param index number? the trigger the button shows
---@param group boolean? an aura group's button
---@return string? role
---@return number? source the trigger a sourced text reads
local function TextRole(element, index, group)
    if not element.Enabled then return nil end

    local text = element.Text
    -- A text naming a trigger reads that one, so a group button shows only its own
    local target = tonumber(strmatch(text, '%%(%d+)%.'))
    local elsewhere = target ~= nil and target ~= index
    if group and elsewhere then return nil end

    -- A typed %% is a sign, not a token, as ExpandText reads it
    local isDuration, isCount, source = Core:ClassifyText((gsub(text, '%%%%', LITERAL_PERCENT)))
    if source == index then
        source = nil
    end
    if source and (isDuration or isCount) then
        return 'sourced', source
    end
    if isDuration then
        return 'time'
    end
    if isCount then
        return 'count'
    end
    local trimmed = strtrim(text)
    if not elsewhere and strmatch(trimmed, CASTER_TEXT) then
        return 'caster'
    end
    if group and trimmed == '%n' then
        return 'name'
    end
    return 'static'
end

-- Texts --

---Texts an aura button leaves empty, as an earlier one took the game's one slot for their
---time, stacks, caster or name. Asked per trigger, an aura group asks DroppedGroupTexts
---@param subRegions NorskenCore.SubElement[]
---@param index number? the trigger the button shows
---@param group boolean? an aura group's button
---@return table<NorskenCore.SubElement, string> dropped each such text and the slot it lost
function Core:DroppedAuraTexts(subRegions, index, group)
    local dropped, taken = {}, {}
    for _, element in ipairs(subRegions) do
        local role = element.type == 'text' and TextRole(element, index, group)
        if role and SLOT_ROLES[role] then
            if taken[role] then
                dropped[element] = role
            end
            taken[role] = true
        end
    end
    return dropped
end

---The texts an aura group's buttons leave empty, on any of its trigger's branches
---@param subRegions NorskenCore.SubElement[]
---@param trigger (NorskenCore.AuraTrigger|string)? the group's, none is one branch
---@return table<NorskenCore.SubElement, string> dropped each such text and the slot it lost
function Core:DroppedGroupTexts(subRegions, trigger)
    local dropped = {}
    for index = 1, Core:CountTriggerBranches(trigger) do
        for element, slot in pairs(Core:DroppedAuraTexts(subRegions, index, true)) do
            dropped[element] = slot
        end
    end
    return dropped
end

-- Borders and levels --

-- Edge textures, not a Backdrop, as an aura button's size is secret and Backdrop does maths
local EDGES = {
    { 'TOPLEFT',    'TOPRIGHT',    'height' },
    { 'BOTTOMLEFT', 'BOTTOMRIGHT', 'height' },
    { 'TOPLEFT',    'BOTTOMLEFT',  'width' },
    { 'TOPRIGHT',   'BOTTOMRIGHT', 'width' },
}

---A border sub element drawn around anchor
---@generic B : NorskenCore.AuraBorder
---@param border B? nil makes one on host
---@param host Frame
---@param anchor Region what it outlines
---@param element NorskenCore.SubElement
---@param engineSnap boolean? keep Blizzard's pixel snap, on edges we don't place
---@return B border
function Core:StyleBorder(border, host, anchor, element, engineSnap)
    if not border then
        border = CreateFrame('Frame', nil, host)
        border.edges = {}
        for i, edge in ipairs(EDGES) do
            local texture = border:CreateTexture(nil, 'OVERLAY')
            texture:NCSetPoint(edge[1], border, edge[1], 0, 0)
            texture:NCSetPoint(edge[2], border, edge[2], 0, 0)
            if not engineSnap then
                texture:NCDisablePixelSnap()
            end
            border.edges[i] = texture
        end
    end

    local offset, size = element.Offset, element.Size
    border:ClearAllPoints()
    border:NCSetPoint('TOPLEFT', anchor, 'TOPLEFT', -offset, offset)
    border:NCSetPoint('BOTTOMRIGHT', anchor, 'BOTTOMRIGHT', offset, -offset)
    for i, texture in ipairs(border.edges) do
        if EDGES[i][3] == 'height' then
            texture:NCSetHeight(size)
        else
            texture:NCSetWidth(size)
        end
        texture:SetColorTexture(unpack(element.Color))
    end
    border:SetShown(element.Enabled)
    return border
end

---Every border sub element in the list, reusing the frames made last time
---@param borders NorskenCore.AuraBorder[]
---@param host Frame
---@param anchor Region what they outline
---@param subRegions NorskenCore.SubElement[]
function Core:StyleBorders(borders, host, anchor, subRegions)
    local count = 0
    for _, element in ipairs(subRegions) do
        if element.type == 'border' then
            count = count + 1
            borders[count] = Core:StyleBorder(borders[count], host, anchor, element)
        end
    end
    for i = count + 1, #borders do
        borders[i]:Hide()
    end
end

---Put sub element n's frame at levelOf(n), later elements draw on top
---@param subRegions NorskenCore.SubElement[]
---@param borders Frame[]?
---@param glows NorskenCore.AuraLevelHost[]? by glow ordinal
---@param texts NorskenCore.AuraLevelHost[]? by text ordinal
---@param levelOf fun(n: number): number
---@param tickSets NorskenCore.AuraTickSet[]? a bar layer's ticks, by tick ordinal
---@param tints Frame[]? by tint ordinal
---@param auraTypes Frame[]? by aura type texture ordinal
function Core:LevelElements(subRegions, borders, glows, texts, levelOf, tickSets, tints, auraTypes)
    local b, g, t, k, c, a = 0, 0, 0, 0, 0, 0
    for n, element in ipairs(subRegions) do
        if element.type == 'tint' then
            c = c + 1
            if tints and tints[c] then
                tints[c]:SetFrameLevel(levelOf(n))
            end
        elseif element.type == 'auratype' then
            a = a + 1
            if auraTypes and auraTypes[a] then
                auraTypes[a]:SetFrameLevel(levelOf(n))
            end
        elseif element.type == 'tick' then
            k = k + 1
            local set = tickSets and tickSets[k]
            if set then
                set.level = levelOf(n)
                for _, host in ipairs(set.hosts) do
                    host:SetFrameLevel(set.level)
                end
            end
        elseif element.type == 'border' then
            b = b + 1
            if borders and borders[b] then
                borders[b]:SetFrameLevel(levelOf(n))
            end
        elseif element.type == 'glow' then
            g = g + 1
            if glows and glows[g] then
                glows[g].host:SetFrameLevel(levelOf(n))
            end
        elseif element.type == 'text' then
            t = t + 1
            if texts and texts[t] then
                texts[t].host:SetFrameLevel(levelOf(n))
            end
        end
    end
end

-- Tint --

-- A flat color or a texture over anchor, added to what's under it or solid
---@param tint NorskenCore.AuraTextureHost? the frame made last time
---@param host Frame
---@param anchor Region
---@param element NorskenCore.SubElement
---@param color number[] what it is colored with outside dispel mode
---@param held boolean? the game holds its color and shown state, which stay its own
---@return NorskenCore.AuraTextureHost tint
local function StyleTint(tint, host, anchor, element, color, held)
    if not tint then
        ---@type NorskenCore.AuraTextureHost
        local made = CreateFrame('Frame', nil, host)
        tint = made
        tint.texture = tint:CreateTexture(nil, 'ARTWORK')
        tint.texture:SetAllPoints()
    end
    tint:SetAllPoints(anchor)

    local texture = tint.texture
    local name = element.Texture
    -- A file path can't be told from a media name the game doesn't know, so it is used as given
    if strfind(name, '\\', 1, true) then
        texture:SetTexture(name)
    elseif name ~= '' then
        texture:SetTexture(Core:ResolveMediaPath('statusbar', name))
    else
        texture:SetColorTexture(1, 1, 1, 1)
    end
    -- The game's tint and hide outlast turning dispel mode off
    if not held then
        texture:SetVertexColor(color[1], color[2], color[3], 1)
        texture:Show()
    end
    texture:SetBlendMode(element.Solid and 'BLEND' or 'ADD')
    -- On the frame, so it holds in dispel mode too, whose palette has no alpha
    tint:SetAlpha(color[4])
    tint:SetShown(element.Enabled)
    return tint
end

-- Icon --

---Zoom the icon and crop it to its frame's shape, so a wide icon isn't stretched
---@param texture Texture
---@param style NorskenCore.IconStyle
function Core:ApplyTexCoords(texture, style)
    local zoom, ratio
    if not style.UseGlobalZoom then
        zoom = style.Zoom
    end
    if style.KeepAspectRatio then
        ratio = style.Width / style.Height
    end
    texture:NCSetZoom(zoom, ratio)
end

---Get an icon texture ready for its style, a texture display's own art or an icon's crop
---@param texture Texture
---@param style NorskenCore.IconStyle
function Core:StyleArt(texture, style)
    if style.Texture then
        texture._art = true
        self:SetArt(texture, style.Texture, style.Mirror)
        texture:SetBlendMode(style.BlendMode)
        texture:SetRotation(rad(style.Rotation))
        return
    end

    -- A reused frame may have shown a texture display before
    if texture._art then
        texture._art = nil
        texture:SetTexture(nil)
        texture:SetBlendMode('BLEND')
        texture:SetRotation(0)
    end
    self:ApplyTexCoords(texture, style)
end

---The cooldown frame's own number, styled as a text
---@param cooldown Cooldown
---@param style NorskenCore.IconStyle
function Core:StyleTimerText(cooldown, style)
    local timer = style.TimerText
    local countdown = cooldown:GetCountdownFontString()
    countdown:SetFontStyle(timer, timer.FontSize, nil, nil, true)
    countdown:SetTextColor(unpack(timer.Color))
    countdown:SetFontJustify(timer.AnchorTo, cooldown, timer.XOffset, timer.YOffset, true)
end

-- Button --

local PANDEMIC_COLOR = { 1, 0.25, 0.25, 1 }

---The real button behind AddSlot's secret-wrapped one, so everything it needs goes in refs
---@param button NorskenCore.AuraButton
---@param host Frame? nil for a group button, placed by the flow layout
---@param refs NorskenCore.AuraButtonRefs filled here
---@param width number in a chain group the host's own size reads back secret
---@param height number
function Core:InitAuraButton(button, host, refs, width, height)
    button:SetSize(width, height)
    -- Top left with its own size so a chain group can measure it, hidden it collapses
    if host then
        button:SetPoint('TOPLEFT', host, 'TOPLEFT')
        button:SetCollapsesLayout(true)
        button:EnableMouse(false)
    end
    refs.button = button

    -- Made once per button, as ApplyAuraLook hands it out on every restyle
    ---@param n number
    ---@return number
    refs.levelOf = function(n)
        if refs.listLevel then
            return max(refs.levelBase + 1, refs.listLevel(n)) -- Never under its own swipe and pandemic border
        end
        return refs.levelBase + n
    end

    -- The icon's own area, as the button may be wider by a chain group's spacing
    local inner = CreateFrame('Frame', nil, button)
    inner:SetPoint('TOPLEFT', button, 'TOPLEFT')
    inner:SetSize(width, height)
    refs.inner = inner

    -- Snaps like the borders around it, so they still line up when a chain lands on a half pixel
    local icon = button:CreateTexture(nil, 'ARTWORK')
    icon:SetAllPoints(inner)
    icon:NCDisablePixelSnap()
    refs.icon = icon
    button:SetIcon(icon)

    local cooldown = CreateFrame('Cooldown', nil, button, 'CooldownFrameTemplate')
    cooldown:SetAllPoints(icon)
    cooldown:SetDrawBling(false)
    cooldown:SetHideCountdownNumbers(true)
    refs.cooldown = cooldown
    button:SetDurationCooldown(cooldown)

    -- The pandemic border right over the swipe, sub elements are levelled above it when styled
    local base = cooldown:GetFrameLevel()
    local borderHost = CreateFrame('Frame', nil, button)
    borderHost:SetAllPoints(inner)
    borderHost:SetFrameLevel(base + 1)
    refs.borderHost = borderHost
    refs.borders = {}
    refs.tints = {}
    refs.auraTypes = {}

    local textHost = CreateFrame('Frame', nil, button)
    textHost:SetAllPoints(inner)
    textHost:SetFrameLevel(base + 1)
    refs.textHost = textHost
    refs.textHosts = {}

    local pandemicHost = CreateFrame('Frame', nil, button)
    pandemicHost:SetAllPoints(inner)
    pandemicHost:SetFrameLevel(base + 1)
    local pandemic = pandemicHost:CreateTexture(nil, 'OVERLAY')
    pandemic:SetTexture(Core.AURA_OVERLAY_TEXTURE)
    pandemic:NCSetInside(inner)
    pandemic:SetVertexColor(unpack(PANDEMIC_COLOR))
    refs.pandemic = pandemic
    button:AddPandemicRegion(pandemic)
end

---@param fs FontString
---@param element NorskenCore.SubElement
---@param parent Frame
local function StyleText(fs, element, parent)
    fs:SetFontStyle(element, element.FontSize, nil, nil, true)
    Core:PlaceText(fs, element, parent)
    fs:SetTextColor(unpack(element.Color))
end

-- The button denies reparenting its fontstrings, so each text frame makes its own
---@param entry NorskenCore.AuraTextHost
---@param kind string
---@return FontString
local function TextOf(entry, kind)
    local fs = entry.strings[kind]
    if not fs then
        fs = entry.host:CreateFontString(nil, 'OVERLAY')
        entry.strings[kind] = fs
    end
    return fs
end

-- A border edge or tint the game colors by the aura's dispel type, buffs and debuffs alike
---@param button NorskenCore.AuraButton
---@param dispel NorskenCore.AuraDispelTextureOptions reused
---@param texture Texture
---@param untyped boolean?
local function AddDispelPart(button, dispel, texture, untyped)
    dispel.showWhenHelpful, dispel.showWhenHarmful = true, true
    dispel.showWithoutDispelType = untyped == true
    button:AddDispelTypeTexture(texture, dispel)
end

--[[
# ApplyAuraLook

Put a look on an aura button built by InitAuraButton: its icon, swipe, timer text, texts, borders, tints
and the dispel type parts its elements ask for; on an aura group's button the tooltip too. Only call it
while auras aren't secret or from initializeFrame.

The first %p/%t text becomes the native duration text and the first %s text its stack count, the rest stay plain.

## Example

    local levelOf = addon:ApplyAuraLook(refs, look)
]]

---@class AuraLook
---@field style NorskenCore.IconStyle read through its template
---@field subRegions NorskenCore.SubElement[]
---@field color number[] the icon's color as it shows now
---@field desaturate boolean?
---@field swipe boolean?
---@field reverse boolean?
---@field showIcon boolean
---@field iconTexture (number|string|false)? art that replaces the aura's own
---@field bar boolean? drawn on a bar, so no edge or timer text
---@field timerText boolean whether the cooldown's own number shows
---@field pandemicColor number[]? nil hides the pandemic border
---@field textParent Frame what texts are placed on
---@field spellName string what %n reads, see ExpandText
---@field texture (number|string)? what %i reads
---@field triggers table[]? what %N.n and %N.i read, only ever handed to reader
---@field index number? the trigger this button shows
---@field reader NorskenCore.AuraTextReader?
---@field group boolean? an aura group's button: %n, tooltip and the style's size
---@field tintColor number[]? what a tint in indicator mode is colored with
---@field levelOf (fun(n: number): number)|false? for buttons whose elements interleave with others
---@field timeColor (fun(look: AuraLook, ordinal: number, element: NorskenCore.SubElement): ColorCurveObject?)? a %p text's color curve
---@field timeFormatter NumericFormatter? what a %p on the Global time format and colors writes with
---@field countFormatter (fun(look: AuraLook, ordinal: number): NumericFormatter?)? a %s text's formatter
---@field sourced (fun(look: AuraLook, entry: NorskenCore.AuraTextHost, fs: FontString, element: NorskenCore.SubElement, source: number, ordinal: number): boolean)? a text reading another trigger; true shows it

---@param refs NorskenCore.AuraButtonRefs
---@param look AuraLook
---@return fun(n: number): number levelOf the level each sub element got
function Core:ApplyAuraLook(refs, look)
    local button, style, subRegions = refs.button, look.style, look.subRegions
    local showIcon, group = look.showIcon, look.group

    local icon = refs.icon
    -- Taken off the button first, so the game can't write the aura's icon over the art
    if style.Texture then
        button:ClearIcon()
    end
    Core:StyleArt(icon, style)
    icon:SetVertexColor(unpack(look.color))
    icon:SetDesaturated(look.desaturate == true)
    -- The button overrides a held icon's alpha, so a hidden icon is taken off it
    icon:SetShown(showIcon)
    if not showIcon then
        button:ClearIcon()
    elseif look.iconTexture then
        button:ClearIcon()
        if Core:SetIconArt(icon, look.iconTexture) then
            Core:ApplyTexCoords(icon, style)
        end
    elseif not style.Texture then
        -- The game writes only the file, so an atlas drawn here before goes first
        if icon._atlas then
            Core:SetIconArt(icon, nil)
            Core:ApplyTexCoords(icon, style)
        end
        button:SetIcon(icon)
    end

    local cooldown = refs.cooldown
    cooldown:SetDrawSwipe(look.swipe and showIcon)
    cooldown:SetDrawEdge(style.DrawEdge and showIcon and not look.bar)
    cooldown:SetReverse(look.reverse == true)
    cooldown:SetSwipeColor(unpack(style.SwipeColor))
    cooldown:SetHideCountdownNumbers(not look.timerText or not showIcon or look.bar)
    Core:StyleTimerText(cooldown, style)

    local pandemicColor = look.pandemicColor
    refs.pandemic:SetAlpha(pandemicColor and 1 or 0)
    if pandemicColor then
        refs.pandemic:SetVertexColor(unpack(pandemicColor))
    end

    -- Each text draws from its own frame, at its place in the list
    local textParent = look.textParent
    local taken, ordinal, strings = {}, 0, {}
    for _, element in ipairs(subRegions) do
        if element.type == 'text' then
            ordinal = ordinal + 1
            local entry = refs.textHosts[ordinal]
            if not entry then
                local host = CreateFrame('Frame', nil, refs.textHost)
                host:SetAllPoints(refs.inner)
                entry = { host = host, strings = {} }
                refs.textHosts[ordinal] = entry
            end
            for _, fs in pairs(entry.strings) do
                fs:Hide()
            end

            local role, source = TextRole(element, look.index, group)
            if SLOT_ROLES[role] and taken[role] then
                -- The game writes one of each per button, so a later text stays empty
                role = nil
            end
            if role then
                taken[role] = true
                local raw = self:ExpandText(element, look.spellName, look.texture, look.triggers, look.reader)
                if role == 'sourced' then
                    -- Another trigger's time or charges, which only the caller can feed
                    if look.sourced then
                        local fs = TextOf(entry, 'sourced')
                        StyleText(fs, element, textParent)
                        if look.sourced(look, entry, fs, element, source, ordinal) then
                            fs:Show()
                        end
                    end
                elseif role == 'time' then
                    local fs = TextOf(entry, 'time')
                    StyleText(fs, element, textParent)
                    local format, components = Core:DurationTextFormat(raw, element, element.GlobalTimeColor and look.timeFormatter or nil)
                    local curve = look.timeColor and look.timeColor(look, ordinal, element)
                    button:SetDurationText(fs, {
                        textFormat = {
                            formatString = format,
                            components = components
                        },
                        textColor = curve and {
                            curve = curve,
                            property = BindingProperty.RemainingDuration
                        } or nil,
                    })
                    fs:Show()
                elseif role == 'count' then
                    local fs = TextOf(entry, 'count')
                    StyleText(fs, element, textParent)
                    button:SetApplicationCount(fs, { formatter = look.countFormatter and look.countFormatter(look, ordinal) })
                    fs:Show()
                elseif role == 'caster' then
                    -- The game writes who cast the aura and keeps it secret, so it takes the whole text
                    local fs = TextOf(entry, 'caster')
                    StyleText(fs, element, textParent)
                    button:SetCasterName(fs, {
                        useClassColors = element.CasterClassColor == true,
                        showRealmName = element.CasterRealm == true
                    })
                    fs:Show()
                elseif role == 'name' then
                    -- Every button shows a different aura, so the game writes its name in the whole text
                    local fs = TextOf(entry, 'name')
                    StyleText(fs, element, textParent)
                    button:SetSpellName(fs)
                    fs:Show()
                else
                    local fs = TextOf(entry, 'static')
                    StyleText(fs, element, textParent)
                    fs:SetText((gsub(raw, LITERAL_PERCENT, '%%')))
                    fs:Show()
                end
                strings[ordinal] = entry.strings[role]
            end
        end
    end
    Core:BindTexts(subRegions, textParent, strings)
    -- Text frames past the current list stay hidden
    for i = ordinal + 1, #refs.textHosts do
        for _, fs in pairs(refs.textHosts[i].strings) do
            fs:Hide()
        end
    end

    if not taken.time then
        button:ClearDurationText()
    end
    if not taken.count then
        button:ClearApplicationCount()
    end
    if group and not taken.name then
        button:ClearSpellName()
    end
    if not taken.caster then
        button:ClearCasterName()
    end

    Core:StyleBorders(refs.borders, refs.borderHost, refs.inner, subRegions)

    -- Each add copies its options and redraws the button, so only a change hands them over
    local wanted = { Core.Colors.dispelRGB }
    local borders, tints, auraTypes = 0, 0, 0
    for _, element in ipairs(subRegions) do
        if element.type == 'auratype' then
            auraTypes = auraTypes + 1
            -- A weapon enchant's has a Color of its own and stays ours
            if element.Enabled and not element.Color then
                wanted[#wanted + 1] = 'aura' .. auraTypes .. (element.ShowHelpful and 'h' or '')
                    .. (element.ShowHarmful and 'H' or '') .. (element.DispelUntyped and '+' or '')
            end
        elseif element.type == 'border' then
            borders = borders + 1
            if element.Enabled and element.DispelColor then
                wanted[#wanted + 1] = 'border' .. borders .. (element.DispelUntyped and '+' or '')
            end
        elseif element.type == 'tint' then
            tints = tints + 1
            if element.Enabled and element.ColorMode == 'dispel' then
                wanted[#wanted + 1] = 'tint' .. tints .. (element.DispelUntyped and '+' or '')
            end
        end
    end
    if style.DispelIcon then
        wanted[#wanted + 1] = 'icon'
    end
    local bound = refs.dispelBound
    local rebind = not bound or #bound ~= #wanted
    for i = 1, rebind and 0 or #wanted do
        if bound[i] ~= wanted[i] then
            rebind = true
            break
        end
    end

    local dispel
    if rebind then
        refs.dispelBound = wanted
        -- The game asserts on a texture it already holds, so a change starts over
        button:ClearDispelTypeTextures()
        dispel = {
            style = DispelTextureStyle.PreserveAsset,
            showWhenHelpful = true,
            showWhenHarmful = true,
            customDispelColorMap = Core.Colors.dispelRGB,
        }
    end

    borders, tints, auraTypes = 0, 0, 0
    for _, element in ipairs(subRegions) do
        if element.type == 'auratype' then
            auraTypes = auraTypes + 1
            local host = refs.auraTypes[auraTypes]
            if not host then
                host = CreateFrame('Frame', nil, button)
                host:SetAllPoints(refs.inner)
                host.texture = host:CreateTexture(nil, 'OVERLAY')
                host.texture:SetTexture(Core.AURA_OVERLAY_TEXTURE)
                host.texture:NCSetInside(refs.inner)
                refs.auraTypes[auraTypes] = host
            end
            -- The palette has no alpha, so it fades on its frame
            host:SetAlpha(element.Alpha)
            host:SetShown(element.Enabled)
            local texture = host.texture
            local typed = element.Enabled and not element.Color
            if not typed then
                if element.Color then
                    texture:SetVertexColor(unpack(element.Color))
                end
                texture:Show()
            elseif rebind then
                texture:SetVertexColor(1, 1, 1, 1)
                texture:Show()
                dispel.showWhenHelpful = element.ShowHelpful == true
                dispel.showWhenHarmful = element.ShowHarmful == true
                dispel.showWithoutDispelType = element.DispelUntyped == true
                button:AddDispelTypeTexture(texture, dispel)
            end
        elseif element.type == 'border' then
            borders = borders + 1
            -- The palette has no alpha, so a dispel colored border fades on its frame
            local typed = element.Enabled and element.DispelColor
            refs.borders[borders]:SetAlpha(typed and element.DispelAlpha or 1)
            for _, edge in ipairs(refs.borders[borders].edges) do
                -- The game's color and hide outlast dispel mode and are its own while it holds the edge
                if rebind or not typed then
                    edge:SetVertexColor(1, 1, 1, 1)
                    edge:Show()
                end
                if typed then
                    edge:SetColorTexture(1, 1, 1, 1) -- The type's color tints white
                end
                if typed and rebind then
                    AddDispelPart(button, dispel, edge, element.DispelUntyped)
                end
            end
        elseif element.type == 'tint' then
            tints = tints + 1
            local mode = element.ColorMode
            local typed = element.Enabled and mode == 'dispel'
            local color = mode == 'indicator' and look.tintColor or element.Color
            local tint = StyleTint(refs.tints[tints], button, refs.inner, element, color, typed and not rebind)
            refs.tints[tints] = tint
            if typed and rebind then
                AddDispelPart(button, dispel, tint.texture, element.DispelUntyped)
            end
        end
    end
    for i = tints + 1, #refs.tints do
        refs.tints[i]:Hide()
    end
    for i = auraTypes + 1, #refs.auraTypes do
        refs.auraTypes[i]:Hide()
    end

    -- Made here, not on hand-over, so only a button that shows it carries one
    local dispelIcon = refs.dispelIcon
    if style.DispelIcon and not dispelIcon then
        dispelIcon = CreateFrame('Frame', nil, button):CreateTexture(nil, 'OVERLAY')
        refs.dispelIcon = dispelIcon
    end
    if dispelIcon and (rebind or not style.DispelIcon) then
        dispelIcon:SetShown(style.DispelIcon == true)
    end
    if style.DispelIcon then
        -- Above every sub element, which are levelled after it
        dispelIcon:GetParent():SetFrameLevel(cooldown:GetFrameLevel() + #subRegions + 2)
        dispelIcon:ClearAllPoints()
        local pos = style.DispelIconPosition
        if pos then
            dispelIcon:SetPoint(pos.AnchorFrom, refs.inner, pos.AnchorTo, pos.XOffset, pos.YOffset)
        else
            dispelIcon:SetPoint('TOPRIGHT', refs.inner, 'TOPRIGHT', -2, -2)
        end
        dispelIcon:SetSize(style.DispelIconSize, style.DispelIconSize)
        if rebind then
            button:AddDispelTypeTexture(dispelIcon, {
                style = DispelTextureStyle.Icon,
                showWhenHelpful = true,
                showWhenHarmful = true,
            })
        end
    end

    if group then
        button:EnableMouse(style.Tooltip == true)
        button:SetHideTooltipInCombat(style.TooltipHideInCombat == true)
    end

    -- The flow layout places a group button, the caller places any other
    local inner = refs.inner
    inner:ClearAllPoints()
    inner:SetPoint('TOPLEFT', button, 'TOPLEFT')
    if group then
        button:SetSize(style.Width, style.Height)
        inner:SetPoint('BOTTOMRIGHT', button, 'BOTTOMRIGHT')
    end

    refs.levelBase = cooldown:GetFrameLevel() + 1
    refs.listLevel = look.levelOf
    Core:LevelElements(subRegions, refs.borders, nil, refs.textHosts, refs.levelOf, nil, refs.tints, refs.auraTypes)

    return refs.levelOf
end

-- Restyle --

---@param a any
---@param b any
---@return boolean
local function ByName(a, b)
    return tostring(a) < tostring(b)
end

---@param parts string[]
---@param value any
local function AppendStamp(parts, value)
    if type(value) ~= 'table' then
        parts[#parts + 1] = tostring(value)
        return
    end

    -- Sorted, so the same settings make the same stamp whatever order pairs walks them in
    local keys = {}
    for key in pairs(value) do
        keys[#keys + 1] = key
    end
    sort(keys, ByName)
    parts[#parts + 1] = '{'
    for _, key in ipairs(keys) do
        parts[#parts + 1] = tostring(key)
        parts[#parts + 1] = '='
        AppendStamp(parts, value[key])
        parts[#parts + 1] = ';'
    end
    parts[#parts + 1] = '}'
end

---A look's settings as one string for an aura display's Restyle(look), shared ones included
---Equal settings give the same string, so a restyle that changes nothing is skipped
---@param ... any the settings the look reads: style, sub elements and anything else
---@return string
function Core:LookStamp(...)
    local parts = { tostring(Core.SharedVersion) }
    for i = 1, select('#', ...) do
        parts[#parts + 1] = '|'
        AppendStamp(parts, (select(i, ...)))
    end
    return tconcat(parts)
end

-- Icon look --

local iconCurve

---@param element NorskenCore.SubElement
---@return ColorCurveObject? curve
local function IconTimeColor(_, _, element)
    if not element.GlobalTimeColor then return end
    -- Its own Time Format writes no color codes, so every mode comes as a curve
    if element.TimeFormat == 'custom' then
        return Core:GetSharedDurationColorCurve()
    end
    return iconCurve
end

-- What ApplyAuraLook reads, refilled for every button
local iconLook = {
    group = true,
    spellName = '',
    timeColor = IconTimeColor
}

---An aura group's button in an icon style and its sub elements, timed by the shared
---Duration Text settings, for UF aura kinds and Icon spots and Standard Buffs and Debuffs
---@param refs NorskenCore.AuraButtonRefs
---@param style NorskenCore.IconStyle read through its template
---@param subRegions NorskenCore.SubElement[]
---@param branch number the trigger branch it shows
---@param tintColor number[]? what a tint in indicator mode is colored with
---@return fun(n: number): number levelOf
function Core:ApplyIconLook(refs, style, subRegions, branch, tintColor)
    iconLook.style, iconLook.subRegions = style, subRegions
    iconLook.color, iconLook.desaturate = style.Color, style.Desaturate
    iconLook.swipe, iconLook.reverse = style.DrawSwipe, style.Reverse
    iconLook.showIcon = style.IconShow
    iconLook.timerText = not style.HideCountdown
    iconLook.textParent = refs.inner
    iconLook.index, iconLook.tintColor = branch, tintColor
    iconLook.timeFormatter, iconCurve = Core:GetSharedDurationText()
    return self:ApplyAuraLook(refs, iconLook)
end

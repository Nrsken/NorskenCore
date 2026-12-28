---@class NorskenCore
local Core = select(2, ...)
local DEFAULT_SIZE = Core.Media.FallbackSize
local GLOBAL_MEDIA = Core.GLOBAL_MEDIA
local L = Core.L

local CreateFontFamily = CreateFontFamily
local CreateFrame = CreateFrame
local strmatch = string.match
local format = string.format
local strchar = string.char
local ipairs = ipairs
local pairs = pairs
local type = type

local ScaleAnimationMode = Enum.FontStringScaleAnimationMode

local styledFonts = {}
local styledJustify = {}

-- Outlines --

---@type { value: string|string[], label: string }[]
local FONT_OUTLINES = {
    { value = 'NONE',                                                   label = 'None' },
    { value = 'OUTLINE',                                                label = 'Outline' },
    { value = 'THICKOUTLINE',                                           label = 'Thick' },
    { value = 'MONOCHROME',                                             label = 'Mono' },
    { value = { 'MONOCHROME,OUTLINE', 'OUTLINE,MONOCHROME' },           label = 'Mono Outline' },
    { value = { 'MONOCHROME,THICKOUTLINE', 'THICKOUTLINE,MONOCHROME' }, label = 'Mono Thick' },
    { value = 'SLUG',                                                   label = 'Slug' },
    { value = { 'SLUG,OUTLINE', 'OUTLINE,SLUG' },                       label = 'Slug Outline' },
}

-- NONE is left out as it maps to ''
local ValidOutlines = { [''] = true }
for _, option in ipairs(FONT_OUTLINES) do
    local value = option.value
    if type(value) == 'table' then
        for _, flags in ipairs(value) do
            ValidOutlines[flags] = true
        end
    elseif value ~= 'NONE' then
        ValidOutlines[value] = true
    end
end

---A stored outline as the one it gives, the global outline for the global marker
---@param value string?
---@return string?
function Core:ResolveOutline(value)
    if value == GLOBAL_MEDIA then
        return Core:GetSharedSettings().globalMedia.profileFont.Outline
    end
    return value
end

---Get a localized label for a stored outline flag string
---@param flags string|nil stored flags, nil or '' reads as no outline
---@return string? label the raw flags when nothing in the list matches
function Core:GetOutlineLabel(flags)
    flags = Core:ResolveOutline(flags)
    if not flags or flags == '' then
        flags = 'NONE'
    end
    for _, option in ipairs(FONT_OUTLINES) do
        local value = option.value
        if type(value) == 'table' then
            for _, alias in ipairs(value) do
                if alias == flags then
                    return L[option.label]
                end
            end
        elseif value == flags then
            return L[option.label]
        end
    end
    return flags
end

---Get a list of outline options for a GUI dropdown
---@param follow { value: string, text: string }? a GetFollowOption entry to lead the list
---@return { value: string, text: string }[]
function Core:GetOutlineOptions(follow)
    local options = { follow }
    for _, option in ipairs(FONT_OUTLINES) do
        local value = option.value
        if type(value) == 'table' then
            value = value[1]
        end
        options[#options + 1] = { value = value, text = L[option.label] }
    end
    return options
end

---A dropdown entry following the setting a level up, named for the level and its value
---@param kind 'font'|'outline'
---@param level string? the level's name, the shared global setting when nil
---@param value string? the level's face or outline, the shared one's when level is nil
---@return { value: string, text: string }
function Core:GetFollowOption(kind, level, value)
    local font = Core:GetSharedSettings().globalMedia.profileFont
    if not level then
        level = L['Global']
        value = kind == 'font' and font.FontFace or font.Outline
    end

    if kind == 'outline' then
        value = Core:GetOutlineLabel(value)
    elseif value == GLOBAL_MEDIA then
        value = font.FontFace
    end
    return { value = GLOBAL_MEDIA, text = format('%s (%s)', level, value) }
end

---Resolve an outline value and slug preference into final SetFont flags
---@param value string|nil outline value, e.g. 'THICKOUTLINE,MONOCHROME' or 'NONE'
---@param slugPref boolean? true forces slug, false blocks it, nil lets the value decide
---@return string flags the final SetFont flag string, slug included when active
---@return boolean slug whether slug ended up active, which picks the scale animation mode
function Core:ResolveFlags(value, slugPref)
    value = Core:ResolveOutline(value)
    local flags = type(value) == 'string' and value:upper():gsub('%s+', '') or ''
    if flags == 'NONE' then
        flags = ''
    end
    -- SOFTOUTLINE from old saves draws as a plain outline
    flags = flags:gsub('SOFTOUTLINE', 'OUTLINE')

    if flags:find('SLUG') then
        if slugPref == nil then
            slugPref = true
        end
        flags = flags:gsub('SLUG', ''):gsub('^,', ''):gsub(',$', ''):gsub(',,', ',')
    end
    if flags ~= '' and not ValidOutlines[flags] then
        flags = ''
    end

    local slug = slugPref and not (flags:find('MONOCHROME') or flags:find('THICKOUTLINE'))
    if slug then
        flags = flags ~= '' and ('SLUG,' .. flags) or 'SLUG'
    end
    return flags, slug or false
end

-- Font objects --

local ALPHABETS = {
    'roman',
    'russian',
    'korean',
    'simplifiedchinese',
    'traditionalchinese',
}

local fontObjects = {}
local familyIndex = 0

-- The game's CJK faces, so a family keeps them under any Latin font
local cjkFonts = {}
for i = 1, #ALPHABETS do
    local alphabet = ALPHABETS[i]
    if alphabet ~= 'roman' and alphabet ~= 'russian' then
        cjkFonts[alphabet] = _G.GameFontNormal:GetFontObjectForAlphabet(alphabet):GetFont()
    end
end

---@param fontPath string
---@param size number
---@param style string
---@return table members
local function BuildFontMembers(fontPath, size, style)
    local members = {}
    for i = 1, #ALPHABETS do
        local alphabet = ALPHABETS[i]
        members[i] = {
            alphabet = alphabet,
            file = cjkFonts[alphabet] or fontPath,
            height = size,
            flags = style,
        }
    end
    return members
end

-- The shadow's color and offset are free values, so they're part of the object's identity
---@param shadow table?
---@return string
local function ShadowSignature(shadow)
    if not (shadow and shadow.Enabled) then
        return '0'
    end
    local c = shadow.Color
    return format('%s:%s:%s:%s:%s:%s', c[1], c[2], c[3], c[4], shadow.OffsetX, shadow.OffsetY)
end

---@param family table
---@param shadow table?
local function ApplyObjectShadow(family, shadow)
    local r, g, b, a = 0, 0, 0, 0
    local ox, oy = 0, 0
    if shadow and shadow.Enabled then
        local c = shadow.Color
        r, g, b, a = c[1], c[2], c[3], c[4]
        ox, oy = shadow.OffsetX, shadow.OffsetY
    end

    -- Set both even without a shadow, so a reused object drops the old one
    for i = 1, #ALPHABETS do
        local member = family:GetFontObjectForAlphabet(ALPHABETS[i])
        member:SetShadowColor(r, g, b, a)
        member:SetShadowOffset(ox, oy)
    end
end

---@param fontPath string
---@param size number
---@param style string
---@param sig string shadow signature
---@param shadow table?
---@return table fontObject
local function AcquireFontObject(fontPath, size, style, sig, shadow)
    local byPath = fontObjects[fontPath]
    if not byPath then
        byPath = {}
        fontObjects[fontPath] = byPath
    end

    local bySize = byPath[size]
    if not bySize then
        bySize = {}
        byPath[size] = bySize
    end

    local byStyle = bySize[style]
    if not byStyle then
        byStyle = {}
        bySize[style] = byStyle
    end

    local obj = byStyle[sig]
    if not obj then
        familyIndex = familyIndex + 1
        obj = CreateFontFamily('NRSKNUI_Font' .. familyIndex, BuildFontMembers(fontPath, size, style))
        ApplyObjectShadow(obj, shadow)
        byStyle[sig] = obj
    end

    return obj
end

-- Style --

-- Style any FontString, Font or EditBox in one call
---@param self table FontString, Font or EditBox
---@param source string|table|nil a DB block or an LSM name or path, nil for the global font
---@param size number? the size, over the DB block's
---@param outline string? the outline, over the DB block's
---@param shadow table? the shadow, over the DB block's
---@param skip boolean? set by RefreshFontStyles so the string isn't registered again
---@param setOwner boolean? point the owning button's state fonts at ours
---@return boolean
local function SetFontStyle(self, source, size, outline, shadow, skip, setOwner)
    -- Keep the raw source so a refresh picks up a changed global or module font
    if not skip then
        styledFonts[self] = {
            source = source,
            size = size,
            outline = outline,
            shadow = shadow,
            setOwner = setOwner,
        }
    end

    local font
    if type(source) == 'table' then
        font = source.FontFace
        size = size or source.FontSize
        outline = outline or source.FontOutline
        shadow = shadow or source.FontShadow
    else
        font = source
    end

    local fontPath = Core:ResolveMediaPath('font', font or GLOBAL_MEDIA)
    size = (type(size) == 'number' and size > 0) and size or DEFAULT_SIZE
    local style, slug = Core:ResolveFlags(outline)
    local obj = AcquireFontObject(fontPath, size, style, ShadowSignature(shadow), shadow)

    -- SLUG needs vertex scaling, everything else scales by font size
    if self.SetScaleAnimationMode then
        self:SetScaleAnimationMode(slug and ScaleAnimationMode.Vertex or ScaleAnimationMode.FontSize)
    end

    self:SetFontObject(obj)

    -- SetFontObject leaves a button's state fonts on their defaults, so point them at ours too
    if setOwner then
        local owner = self.GetParent and self:GetParent()
        if owner and owner.SetNormalFontObject then
            local label = owner:GetFontString()
            if label == self or (not label and owner.Text == self) then
                owner:SetNormalFontObject(obj)
                owner:SetHighlightFontObject(obj)
                owner:SetDisabledFontObject(obj)
            end
        end
    end

    return true
end

-- Justify --

---@param anchorPoint string?
---@return string 'LEFT'|'CENTER'|'RIGHT'
local function GetTextJustifyHFromAnchor(anchorPoint)
    if not anchorPoint then
        return 'CENTER'
    end
    if anchorPoint == 'RIGHT' or anchorPoint == 'TOPRIGHT' or anchorPoint == 'BOTTOMRIGHT' then
        return 'RIGHT'
    elseif anchorPoint == 'LEFT' or anchorPoint == 'TOPLEFT' or anchorPoint == 'BOTTOMLEFT' then
        return 'LEFT'
    end
    return 'CENTER'
end

---@param anchorPoint string?
---@return string 'TOP'|'MIDDLE'|'BOTTOM'
local function GetTextJustifyVFromAnchor(anchorPoint)
    if not anchorPoint then
        return 'MIDDLE'
    end
    if anchorPoint == 'TOP' or anchorPoint == 'TOPLEFT' or anchorPoint == 'TOPRIGHT' then
        return 'TOP'
    elseif anchorPoint == 'BOTTOM' or anchorPoint == 'BOTTOMLEFT' or anchorPoint == 'BOTTOMRIGHT' then
        return 'BOTTOM'
    end
    return 'MIDDLE'
end

---@param self table FontString
---@param source table|string DB block with a Position.AnchorFrom or a string anchor
---@param parent table? anchor parent, defaults to self:GetParent()
---@param offsetX number?
---@param offsetY number?
---@param skip boolean? set by RefreshFontStyles so the string isn't registered again
---@param bound table? a second edge or a list of edges that replaces the anchor point
---@param flip boolean? true to flip the X offset when the anchor is on the right side of the parent
---@return boolean
local function SetFontJustify(self, source, parent, offsetX, offsetY, skip, bound, flip)
    if not source then return false end

    local anchor
    if type(source) == 'string' then
        anchor = source
    else
        anchor = source.Position.AnchorFrom
    end

    -- The anchor as read now, a profile switch empties the DB block a hidden string holds
    if not skip then
        styledJustify[self] = {
            anchor = anchor,
            parent = parent,
            offsetX = offsetX,
            offsetY = offsetY,
            bound = bound,
            flip = flip,
        }
    end

    -- Flip X inward on a side anchor, so a text with a backdrop stays inside the frame edge
    if flip and anchor == 'RIGHT' then
        offsetX = -offsetX
    end

    self:ClearAllPoints()

    if bound and bound[1] then
        -- A list of edges replaces the anchor point, for a string boxed between two neighbours
        -- The anchor then only picks the justification
        for _, edge in ipairs(bound) do
            if edge.relTo then
                self:NCSetPoint(edge.point, edge.relTo, edge.relPoint, edge.offsetX or 0, edge.offsetY or 0)
            end
        end
    else
        self:NCSetPoint(anchor, parent or self:GetParent(), anchor, offsetX or 0, offsetY or 0)

        -- A second point bounds the other edge, so the string truncates instead of overrunning
        if bound and bound.relTo then
            self:NCSetPoint(bound.point, bound.relTo, bound.relPoint, bound.offsetX or 0, bound.offsetY or 0)
        end
    end

    self:SetJustifyH(GetTextJustifyHFromAnchor(anchor))
    self:SetJustifyV(GetTextJustifyVFromAnchor(anchor))

    return true
end

---The side a string anchored to one side can be cut short on
---@param from string the string's own point
---@param to string the frame point it hangs from
---@return string? side nil for a centered string or one hanging off the far side
function Core:GetFarSide(from, to)
    local side = strmatch(from, 'LEFT$') or strmatch(from, 'RIGHT$')
    if not side then return nil end

    local far = side == 'LEFT' and 'RIGHT' or 'LEFT'
    return not strmatch(to, far .. '$') and far or nil
end

---@param point string
---@return string row 'TOP', 'BOTTOM' or '' for the middle
local function PointRow(point)
    return strmatch(point, '^TOP') or strmatch(point, '^BOTTOM') or ''
end

---A string's second edge, which cuts a long text short without measuring it
---Safe for a secret text, see SetFontJustify's bound
---@param from string the string's own point
---@param to string the frame point it hangs from
---@param target table the frame or the string it stops at
---@param toFrame boolean target is the frame, whose far side it stops at
---@param gap number
---@param offsetY number
---@return table? bound nil when it has no far side
function Core:GetBoundEdge(from, to, target, toFrame, gap, offsetY)
    local far = Core:GetFarSide(from, to)
    if not far then return nil end

    return {
        relTo = target,
        point = PointRow(from) .. far,
        relPoint = toFrame and PointRow(to) .. far or from,
        offsetX = far == 'RIGHT' and -gap or gap,
        offsetY = offsetY,
    }
end

-- Refresh --

---Re-apply every registered string, on a profile change and after a global font change
function Core:RefreshFontStyles()
    -- SetFontObject resets the justification, so a string keeps what it had
    for fs, data in pairs(styledFonts) do
        local justifyH, justifyV = fs:GetJustifyH(), fs:GetJustifyV()
        SetFontStyle(fs, data.source, data.size, data.outline, data.shadow, true, data.setOwner)
        fs:SetJustifyH(justifyH)
        fs:SetJustifyV(justifyV)
    end
    -- After the font pass, so a placed string takes its anchor's again
    for fs, data in pairs(styledJustify) do
        SetFontJustify(fs, data.anchor, data.parent, data.offsetX, data.offsetY, true, data.bound, data.flip)
    end
end

-- Digits --

-- The widest digit in this font, to pre-size a string so changing digits don't jitter
---@param self FontString
---@return string digit
local function GetWidestDigit(self)
    local prev = self:GetText()
    local widest, best = '0', -1
    for i = 0, 9 do
        local ch = strchar(48 + i)
        self:SetText(ch)
        local w = self:GetStringWidth()
        if w > best then
            best, widest = w, ch
        end
    end
    if prev then
        self:SetText(prev)
    end
    return widest
end

-- Upgrade --

-- A block saved with the Use Global Font checkbox (until 2026-12) onto the Global entry
---@param block table
---@param hasOutline boolean its defaults have an outline, a stripped default left it out
---@param keepFaces boolean the old global font switch was off
local function UpgradeFontBlock(block, hasOutline, keepFaces)
    -- No old save held the marker, so one here is a default AceDB filled in
    if block.UseGlobalFont ~= false and not keepFaces then
        block.FontFace = GLOBAL_MEDIA
    elseif block.FontFace == nil or block.FontFace == GLOBAL_MEDIA then
        block.FontFace = Core.Media.DefaultFont
    end
    block.UseGlobalFont = nil

    local outline = block.FontOutline
    if hasOutline and (outline == nil or outline == GLOBAL_MEDIA) then
        outline = 'OUTLINE'
    end
    -- One the global outline gives anyway follows it, as it looks the same
    if outline and Core:ResolveFlags(outline) == Core:ResolveFlags(GLOBAL_MEDIA) then
        outline = GLOBAL_MEDIA
    end
    block.FontOutline = outline
end

-- The defaults are every table AceDB fills this spot from, archetypes included
---@param saved table
---@param defaults table[]
---@param keepFaces boolean
---@param skip string? a key whose tables the caller upgrades itself
local function UpgradeFontTables(saved, defaults, keepFaces, skip)
    local isBlock, hasOutline = saved.UseGlobalFont ~= nil, false
    for _, filler in ipairs(defaults) do
        if filler.FontFace == GLOBAL_MEDIA then
            isBlock = true
        end
        if filler.FontOutline ~= nil then
            hasOutline = true
        end
    end
    if isBlock then
        UpgradeFontBlock(saved, hasOutline, keepFaces)
    end

    for key, value in pairs(saved) do
        if type(value) == 'table' and key ~= skip then
            local fillers = {}
            for _, filler in ipairs(defaults) do
                local own = filler[key]
                if type(own) == 'table' then
                    fillers[#fillers + 1] = own
                elseif own == nil and type(filler['*']) == 'table' then
                    fillers[#fillers + 1] = filler['*']
                end
                if type(filler['**']) == 'table' then
                    fillers[#fillers + 1] = filler['**']
                end
            end
            UpgradeFontTables(value, fillers, keepFaces, skip)
        end
    end
end

---Move the font blocks of a raw save onto the Global entry, run once per save
---A block left on the default face saved no key, so its new defaults are what mark it
---@param saved table
---@param defaults table the new defaults for the same spot
---@param keepFaces boolean the old global font switch was off, so blocks keep their face
---@param skip string? a key whose tables the caller upgrades itself, at any depth
function Core:UpgradeFontSettings(saved, defaults, keepFaces, skip)
    UpgradeFontTables(saved, { defaults }, keepFaces, skip)
end

-- Exports --

do
    -- FontString and Font are separate widget types, so each gets the methods
    local methods = {
        SetFontStyle = SetFontStyle,
        SetFontJustify = SetFontJustify,
    }
    local fontString = CreateFrame('Frame'):CreateFontString()
    Core:InjectAPI(fontString, methods)
    Core:InjectAPI(_G.GameFontNormal, methods)

    -- Font and EditBox have no GetStringWidth
    Core:InjectAPI(fontString, { GetWidestDigit = GetWidestDigit })

    -- An EditBox takes SetFontObject but isn't a FontString, so it needs its own proxy
    local editBoxProxy = CreateFrame('EditBox', nil, Core.HiddenFrame)
    editBoxProxy:SetAutoFocus(false)
    editBoxProxy:ClearFocus()
    editBoxProxy:Hide()
    Core:InjectAPI(editBoxProxy, methods)
end

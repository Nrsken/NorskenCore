---@class NorskenCore
local Core = select(2, ...)
local DEFAULT_FONT_NAME = Core.Media.DefaultFont
local DEFAULT_SIZE = Core.Media.FallbackSize
local L = Core.L

local CreateFontFamily = CreateFontFamily
local CreateFrame = CreateFrame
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

---Get a localized label for a stored outline flag string
---@param flags string|nil stored flags, nil or '' reads as no outline
---@return string? label the raw flags when nothing in the list matches
function Core:GetOutlineLabel(flags)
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

---Get a list of outline options for a GUI dropdown, optionally keeping the SLUG variants
---@param includeSlug boolean? keep the SLUG variants, slug is otherwise its own axis
---@return { value: string, text: string }[]
function Core:GetOutlineOptions(includeSlug)
    local options = {}
    for _, option in ipairs(FONT_OUTLINES) do
        local value = option.value
        if type(value) == 'table' then
            value = value[1]
        end
        if includeSlug or not value:find('SLUG') then
            options[#options + 1] = { value = value, text = L[option.label] }
        end
    end
    return options
end

---Resolve an outline value and slug preference into final SetFont flags
---@param value string|nil outline value, e.g. 'THICKOUTLINE,MONOCHROME' or 'NONE'
---@param slugPref boolean? force slug on top of the outline, nil lets the value decide
---@return string flags the final SetFont flag string, slug included when active
---@return boolean slug whether slug ended up active, which picks the scale animation mode
function Core:ResolveFlags(value, slugPref)
    local flags = type(value) == 'string' and value:upper():gsub('%s+', '') or ''
    if flags == 'NONE' then
        flags = ''
    end
    -- SOFTOUTLINE from old saves draws as a plain outline
    flags = flags:gsub('SOFTOUTLINE', 'OUTLINE')

    if flags:find('SLUG') then
        slugPref = true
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

---The font text without its own draws with, the default while the global font is off
---@return string
function Core:GetGlobalFontName()
    local global = Core:GetSharedSettings().globalMedia
    if global.Enabled and global.profileFont.Enabled then
        return global.profileFont.FontFace
    end
    return DEFAULT_FONT_NAME
end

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
        local db = source
        local global = Core:GetSharedSettings().globalMedia
        local useGlobal = global.Enabled and global.profileFont.Enabled and db.UseGlobalFont ~= false

        -- Leave font nil under global so it resolves the global face again on a refresh
        if not useGlobal then
            font = db.FontFace
        end
        size = size or db.FontSize
        outline = outline or db.FontOutline
        shadow = shadow or db.FontShadow
    else
        font = source
    end

    local fontPath = Core:ResolveMediaPath('font', font or Core:GetGlobalFontName())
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

    if not skip then
        styledJustify[self] = {
            source = source,
            parent = parent,
            offsetX = offsetX,
            offsetY = offsetY,
            bound = bound,
            flip = flip,
        }
    end

    local anchor
    if type(source) == 'string' then
        anchor = source
    else
        anchor = source.Position.AnchorFrom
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
        SetFontJustify(fs, data.source, data.parent, data.offsetX, data.offsetY, true, data.bound, data.flip)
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

---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local MEDIA = Core.Media.GUITextures
local L = Core.L

--[[
# Theme

The palette, metrics and fonts every widget reads as gui.theme, from a preset, the class color or
custom colors. Widgets restyle on ThemeChanged instead of polling

## Example

gui:SetPreset('NUI v2')
gui.RegisterCallback(frame, 'ThemeChanged', function()
    frame:SetBackdropColor(unpack(gui.theme.bgDark))
end)
]]

local CopyTable = CopyTable
local LibStub = LibStub
local ipairs = ipairs
local pairs = pairs
local type = type

local Cursormode = Enum.Cursormode

-- Class mode fills its non-class keys from this preset, DEFAULT_THEME's colors mirror it
local BASELINE_PRESET = 'NUI Neon'

-- The same in every preset, copied into each theme
local STATUS_COLORS = {
    error = { 0.90, 0.30, 0.30, 1 },
    success = { 0.30, 0.80, 0.40, 1 },
    warning = { 0.90, 0.75, 0.30, 1 },
    mixed = { 0.25, 0.50, 1.00, 1 }, -- WA's blue for "not all the same"
}

---@class KajiTheme
local DEFAULT_THEME = {
    -- Colors mirror BASELINE_PRESET
    -- Backgrounds
    bgDark                  = { 0.016, 0.016, 0.024, 0.9 },
    bgMedium                = { 0.035, 0.035, 0.045, 0.9 },
    bgLight                 = { 0.055, 0.055, 0.07, 0.9 },
    bgHover                 = { 0.16, 0.16, 0.19, 1 },
    -- Borders, border edges the window chrome and widgetBorder the controls inside it
    border                  = { 0.114, 0.114, 0.133, 1 },
    widgetBorder            = { 0.149, 0.149, 0.172, 1 },
    -- Accent
    accent                  = { 0.85, 1, 0.39, 1 },
    accentHover             = { 0.85, 1, 0.39, 0.25 },
    accentDim               = { 0.85, 1, 0.39, 1 },
    -- Text
    textPrimary             = { 1, 1, 1, 1 },
    textSecondary           = { 0.86, 0.86, 0.88, 1 },
    textMuted               = { 0.50, 0.50, 0.54, 1 },
    -- Selection
    selectedBg              = { 0.85, 1, 0.39, 0.15 },
    selectedText            = { 0.85, 1, 0.39, 1 },
    -- Status
    error                   = STATUS_COLORS.error,
    success                 = STATUS_COLORS.success,
    warning                 = STATUS_COLORS.warning,
    mixed                   = STATUS_COLORS.mixed,
    -- Dimensions
    headerHeight            = 35,
    windowHeaderHeight      = 38, -- Room for the logo beside the name over the version
    -- Band under the header, the search box, item list buttons and sub-tabs share its baseline
    barHeight               = 37,
    barInset                = 4,
    barControlHeight        = 27,
    fieldHeight             = 24, -- Edit boxes, dropdowns and search fields
    fieldInsetX             = 6, -- A field's text from its edges
    fieldInsetY             = 4,
    footerHeight            = 28,
    sidebarWidth            = 242,
    sectionIndent           = 8, -- Rows inside a section start this far in from its header

    contentWidth            = 679.1,
    borderSize              = 1,
    -- Spacing
    paddingSmall            = 4,
    paddingMedium           = 8,
    paddingLarge            = 16,
    iconCrop                = 0.08, -- Off each edge of a list icon
    toggleLabelGap          = 8, -- A slim checkbox's or radio's box to its label
    scrollbarWidth          = 10, -- Every window scrollbar, main sidebar, content and item list
    -- Row heights
    rowHeight               = 40,
    rowHeightLast           = 44,
    rowHeightTall           = 80,
    rowHeightSeparator      = 8,
    rowHeightLabelSeparator = 32,
    popupRowHeight          = 24, -- Dropdown lists and context menus
    popupTextInset          = 8, -- Their labels from the row's left edge
    navRowHeight            = 26, -- Sidebar and mini sidebar rows
    navHeaderHeight         = 28, -- Their section heads
    iconRowHeight           = 32, -- Item tree and sortable stack rows
    captionHeight           = 22, -- Their section captions
    -- Fonts, the face is always the global font
    fontSizeSmall          = 12,
    fontSizeNormal          = 12,
    fontSizeMedium          = 14, -- Navigation titles, main sidebar headers and item list sections
    fontSizeLarge           = 16,
    fontOutline             = 'OUTLINE',
    -- Widget textures
    checkTexture            = MEDIA .. 'ok-iconBlack.tga',
    crossTexture            = MEDIA .. 'cross-small.png',
    crossCustomTexture      = MEDIA .. 'NorskenCustomCross.png',
    plusTexture             = MEDIA .. 'NorskenCustomCrossv3.png',
    duplicateTexture        = MEDIA .. 'copy.png',
    stepperTexture          = MEDIA .. 'collapse.tga',
    colorSwatchTexture      = MEDIA .. 'NUIcolorPickerBG.png',
    resizeHandleTexture     = MEDIA .. 'NorskenCustomResizeHandle23px.png',
    noticeTexture           = MEDIA .. 'warning.png', -- White, tinted per notice level
    infoTexture             = MEDIA .. 'info.png', -- White, a section header's hint
    linkTexture             = MEDIA .. 'external-link.png', -- White, muted until hovered
    linkGlowTexture         = MEDIA .. 'external-link_glow.png',
    panelTexture            = MEDIA .. 'fonts.png', -- White, the button that opens an edit box's side panel
    backTexture             = MEDIA .. 'undo.png',
    -- Drag cursors, a cursor mode or built-in name, never a path as addon textures draw black
    dragCursor              = Cursormode and Cursormode.GrabbingHandCursor or 'UI_MOVE_CURSOR',
    dragCursorHeld          = Cursormode and Cursormode.HoldingHandCursor or 'UI_MOVE_CURSOR',
    -- Neon turns grain, sheen and highlight off at 0, raise a strength to bring one back
    -- Tiling grain over sidebars, content area, header and footer
    surfaceTexture          = MEDIA .. 'surface.png',
    surfaceAlpha            = 0,
    -- Grain and registration marks behind the cards only, strengths baked into page.png
    pageTexture             = MEDIA .. 'page.png',
    pageAlpha               = 1,
    -- The module header's dot field upright, thickening toward the foot of the mini sidebar
    halftoneTexture         = MEDIA .. 'halftone.png',
    halftoneAlpha           = 0.22,
    -- The page header's dot field and the mask cutting it at the slash
    headerHalftoneTexture   = MEDIA .. 'halftone_wide.png',
    diagonalMask            = MEDIA .. 'diagonal.png',
    -- Corner ticks on cards, the module header and list panels, 0 hides them
    cardCornerLength        = 7,
    cardCornerAlpha         = 0,
    -- Top sheen on header bands, 1px top highlight on cards and tabs
    sheenAlpha              = 0,
    highlightAlpha          = 0,
    -- Soft white 9-slice falloff, black for the window shadow and accent for the toggle glow
    glowTexture             = MEDIA .. 'glow.png',
    glowSmallTexture        = MEDIA .. 'glow_small.png', -- 8px falloff, for fields, buttons and thumbs
    -- Window drop shadow and the window's accent edge
    shadowSize              = 16, -- Equals glow.png's slice margin, so the shadow starts right at the window edge
    shadowAlpha             = 0.2,
    windowEdgeAlpha         = 0.35,
    -- Glows on selection and controls
    underlineGlowAlpha      = 0.28, -- The selected tab's glow rising from its underline
    glowControlAlpha        = 0.35, -- On-state toggle and slider fill
    iconGlowAlpha           = 0.6, -- Baked icon glows, scaled by the icon's own hover alpha
    selectionGlowAlpha      = 0.22, -- Selected row tint, fading out to the right
    glowReach               = 8, -- Fields, buttons and thumbs, glow_small.png's falloff
    -- Animation
    animDuration            = 0.18,
    -- Every widget, row and tab while off
    disabledAlpha           = 0.4,
    -- Sections and tree branches opening and closing
    expandDuration          = 0.2,
    collapseDuration        = 0.15,
}
-- What NorskenCore_Options builds rows with at file load, before any GUI exists
Kaji.ROW_HEIGHT = DEFAULT_THEME.rowHeight
Kaji.ROW_HEIGHT_LAST = DEFAULT_THEME.rowHeightLast

local function BuildPreset(spec)
    local aC = spec.accent
    local aH = spec.accentHover or { aC[1], aC[2], aC[3], 0.25 }
    local aD = spec.accentDim or aC
    local dBG = spec.dark
    local mBG = spec.medium or spec.dark
    local lBG = spec.light
    local sBG = spec.selectedBg or { aC[1], aC[2], aC[3], 0.25 }
    local hBG = spec.bgHover or { 0.22, 0.22, 0.24, 1 }
    local tP = spec.textPrimary or { 0.95, 0.95, 0.95, 1 }
    local tS = spec.textSecondary or { 0.70, 0.70, 0.70, 1 }
    local tM = spec.textMuted or { 0.50, 0.50, 0.50, 1 }

    return {
        -- Backgrounds and border
        bgDark = dBG,
        bgMedium = mBG,
        bgLight = lBG,
        bgHover = hBG,
        border = spec.border or { 0, 0, 0, 1 },
        widgetBorder = spec.widgetBorder or hBG,
        -- Accent Colors
        accent = aC,
        accentHover = aH,
        accentDim = aD,
        -- Text colors
        textPrimary = tP,
        textSecondary = tS,
        textMuted = tM,
        selectedBg = sBG,
        selectedText = aC,
        error = STATUS_COLORS.error,
        success = STATUS_COLORS.success,
        warning = STATUS_COLORS.warning,
        mixed = STATUS_COLORS.mixed,
    }
end

-- Bundled preset themes
local THEME_PRESETS = {
    ['Warpaint'] = BuildPreset {
        dark = { 0.0745, 0.0588, 0.0510, 0.8 },
        light = { 0.1945, 0.1788, 0.1710, 1 },
        accent = { 0.7098, 0.2000, 0.1412 },
    },
    ['Greenwake'] = BuildPreset {
        dark = { 0.031, 0.106, 0.106, 0.8 },
        light = { 0.125, 0.231, 0.216, 1 },
        accent = { 0.933, 0.910, 0.698 },
    },
    ['Timberfall'] = BuildPreset {
        dark = { 0.092, 0.069, 0.018, 0.8 },
        light = { 0.286, 0.220, 0.118, 1 },
        accent = { 0.988, 0.361, 0.008 },
    },
    ['Obsidian'] = BuildPreset {
        dark = { 0.014, 0.047, 0.063, 0.8 },
        light = { 0.114, 0.147, 0.163, 1 },
        accent = { 0.900, 0.467, 0.976 },
        selectedBg = { 0.900, 0.467, 0.976, 0.25 },
    },
    ['Mocha'] = BuildPreset {
        dark = { 0.0588, 0.0559, 0.0294, 0.8 },
        light = { 0.1019, 0.0969, 0.0510, 1 },
        accent = { 0.7451, 0.9412, 0.0000 },
    },
    ['Frost'] = BuildPreset {
        dark = { 0.024, 0.078, 0.106, 0.8 },
        light = { 0.067, 0.129, 0.176, 1 },
        accent = { 0.790, 0.857, 0.872 },
    },
    ['Echo'] = BuildPreset {
        dark = { 0.0666, 0.0000, 0.0000, 0.8 },
        light = { 0.0705, 0.0705, 0.0705, 1 },
        accent = { 0.7803, 0.0000, 0.0000 },
    },
    ['Dark'] = BuildPreset {
        dark = { 0.0235, 0.0235, 0.0235, 0.8 },
        medium = { 0.0431, 0.0431, 0.0431, 0.8 },
        light = { 0.1176, 0.1176, 0.1176, 1 },
        accent = { 0.8980, 0.0627, 0.2235 },
    },
    ['NUI v2'] = BuildPreset {
        dark = { 0.015, 0.047, 0.062, 0.8 },
        light = { 0.113, 0.145, 0.164, 1 },
        accent = { 0, 1, 0.588 },
        selectedBg = { 0.8980, 0.0627, 0.2235, 0.25 },
        bgHover = { 0.219, 0.219, 0.239, 1 },
    },
    ['NUI v3'] = BuildPreset {
        dark = { 0, 0, 0, 0.8 },
        medium = { 0, 0, 0, 0.8 },
        light = { 0.17, 0.17, 0.17, 0.8 },
        accent = { 0.85, 1, 0.39 },
        bgHover = { 0.22, 0.22, 0.24, 1 },
        textPrimary = { 1, 1, 1, 1 },
        textSecondary = { 0.82, 0.82, 0.82, 1 },
        textMuted = { 0.5, 0.5, 0.5, 1 },
        selectedBg = { 0.68, 0.68, 0.68, 0.25 },
    },
    ['NUI Neon'] = BuildPreset {
        dark = { 0.016, 0.016, 0.024, 0.9 },
        medium = { 0.035, 0.035, 0.045, 0.9 },
        light = { 0.055, 0.055, 0.07, 0.9 },
        accent = { 0.85, 1, 0.39 },
        border = { 0.114, 0.114, 0.133, 1 },
        widgetBorder = { 0.149, 0.149, 0.172, 1 },
        bgHover = { 0.16, 0.16, 0.19, 1 },
        textPrimary = { 1, 1, 1, 1 },
        textSecondary = { 0.86, 0.86, 0.88, 1 },
        textMuted = { 0.5, 0.5, 0.54, 1 },
        selectedBg = { 0.85, 1, 0.39, 0.15 },
    },
    ['Umber'] = BuildPreset {
        dark = { 0.102, 0.071, 0.055, 0.9 },
        medium = { 0.125, 0.086, 0.067, 0.9 },
        light = { 0.149, 0.102, 0.078, 0.9 },
        accent = { 0.87, 0.62, 0.33 },
        border = { 0.227, 0.141, 0.094, 1 },
        widgetBorder = { 0.27, 0.25, 0.23, 1 },
        bgHover = { 0.290, 0.196, 0.125, 1 },
        textPrimary = { 0.95, 0.93, 0.90, 1 },
        textSecondary = { 0.78, 0.76, 0.73, 1 },
        textMuted = { 0.52, 0.50, 0.48, 1 },
        selectedBg = { 0.87, 0.62, 0.33, 0.15 },
    },
    ['Merlot'] = BuildPreset {
        dark = { 0.035, 0.016, 0.016, 0.9 },
        medium = { 0.055, 0.027, 0.027, 0.9 },
        light = { 0.078, 0.039, 0.039, 0.9 },
        accent = { 0.882, 0.024, 0 },
        border = { 0.13, 0.13, 0.15, 1 },
        widgetBorder = { 0.20, 0.21, 0.23, 1 },
        bgHover = { 0.16, 0.16, 0.18, 1 },
        textPrimary = { 0.95, 0.96, 0.98, 1 },
        textSecondary = { 0.788, 0.808, 0.839, 1 },
        textMuted = { 0.50, 0.52, 0.56, 1 },
        selectedBg = { 0.882, 0.024, 0, 0.15 },
    },
    ['Ember'] = BuildPreset {
        dark = { 0.043, 0.043, 0.059, 0.9 },
        medium = { 0.063, 0.063, 0.082, 0.9 },
        light = { 0.086, 0.086, 0.11, 0.9 },
        accent = { 1, 0.290, 0.110 },
        border = { 0.14, 0.14, 0.17, 1 },
        widgetBorder = { 0.19, 0.19, 0.23, 1 },
        bgHover = { 0.17, 0.17, 0.21, 1 },
        textPrimary = { 1, 1, 1, 1 },
        textSecondary = { 0.86, 0.86, 0.88, 1 },
        textMuted = { 0.50, 0.50, 0.54, 1 },
        selectedBg = { 1, 0.290, 0.110, 0.15 },
    },
    ['Sunset'] = BuildPreset {
        dark = { 0.075, 0.055, 0.075, 0.9 },
        medium = { 0.10, 0.075, 0.10, 0.9 },
        light = { 0.125, 0.094, 0.125, 0.9 },
        accent = { 0.745, 0.361, 0.663 },
        border = { 0.20, 0.16, 0.20, 1 },
        widgetBorder = { 0.25, 0.21, 0.25, 1 },
        bgHover = { 0.302, 0.227, 0.302, 1 },
        textPrimary = { 0.918, 0.855, 0.855, 1 },
        textSecondary = { 0.78, 0.73, 0.75, 1 },
        textMuted = { 0.52, 0.47, 0.51, 1 },
        selectedBg = { 0.745, 0.361, 0.663, 0.15 },
    },
}

-- Ordered preset names for the theme picker
local THEME_PRESET_NAMES = {
    'Echo', 'Warpaint', 'Greenwake', 'Timberfall', 'Obsidian', 'Mocha', 'Frost', 'Dark', 'NUI v2', 'NUI v3', 'NUI Neon', 'Umber', 'Merlot', 'Ember', 'Sunset',
}

-- Editor metadata for every color key, its name and group and whether it takes class color
local THEME_COLOR_KEYS = {
    { key = 'bgDark',        name = 'Background Dark',     category = 'Backgrounds' },
    { key = 'bgMedium',      name = 'Background Medium',   category = 'Backgrounds' },
    { key = 'bgLight',       name = 'Background Light',    category = 'Backgrounds' },
    { key = 'bgHover',       name = 'Background Hover',    category = 'Backgrounds' },
    { key = 'border',        name = 'Border',              category = 'Borders' },
    { key = 'widgetBorder',  name = 'Widget Border',       category = 'Borders' },
    { key = 'accent',        name = 'Accent',              category = 'Accent Colors',    supportsClassColor = true },
    { key = 'accentHover',   name = 'Accent Hover',        category = 'Accent Colors',    supportsClassColor = true },
    { key = 'accentDim',     name = 'Accent Dim',          category = 'Accent Colors',    supportsClassColor = true },
    { key = 'textPrimary',   name = 'Text Primary',        category = 'Text Colors' },
    { key = 'textSecondary', name = 'Text Secondary',      category = 'Text Colors' },
    { key = 'textMuted',     name = 'Text Muted',          category = 'Text Colors' },
    { key = 'selectedText',  name = 'Selected Text',       category = 'Text Colors',      supportsClassColor = true },
    { key = 'selectedBg',    name = 'Selected Background', category = 'Selection Colors', supportsClassColor = true },
    { key = 'error',         name = 'Error',               category = 'Status Colors' },
    { key = 'success',       name = 'Success',             category = 'Status Colors' },
    { key = 'warning',       name = 'Warning',             category = 'Status Colors' },
    { key = 'mixed',         name = 'Differs',             category = 'Status Colors' },
}

local COLOR_KEY_LIST = {}
local CLASS_COLOR_KEYS = {}
for _, def in ipairs(THEME_COLOR_KEYS) do
    COLOR_KEY_LIST[#COLOR_KEY_LIST + 1] = def.key
    if def.supportsClassColor then
        CLASS_COLOR_KEYS[def.key] = true
    end
end

-- Font keys resolved from the store alongside colors
local FONT_KEYS = { 'fontSizeNormal', 'fontSizeSmall', 'fontSizeMedium', 'fontSizeLarge', 'fontOutline' }

---The saved half of a Kaji theme, copied into each addon's own store
Core.ThemeDefaults = {
    mode = 'preset',
    selectedPreset = BASELINE_PRESET,
    customColors = {},
}
for _, key in ipairs(FONT_KEYS) do
    Core.ThemeDefaults[key] = DEFAULT_THEME[key]
end

local VALID_MODES = { preset = true, class = true, custom = true }

-- Copies a color, padded to 4 components
local function CopyColor(color)
    if type(color) ~= 'table' then
        return { 1, 1, 1, 1 }
    end
    return { color[1] or 1, color[2] or 1, color[3] or 1, color[4] or 1 }
end

-- Overwrites dst's array part from src, keeping dst's identity
local function OverwriteArray(dst, src)
    for i = 1, #src do
        dst[i] = src[i]
    end
    for i = #src + 1, #dst do
        dst[i] = nil
    end
end

local function MergeInto(dst, src)
    for key, value in pairs(src) do
        if type(value) == 'table' then
            local existing = dst[key]
            if type(existing) == 'table' then
                OverwriteArray(existing, value)
            else
                -- Copy rather than alias, as src may be DEFAULT_THEME or a caller's table
                local copy = {}
                OverwriteArray(copy, value)
                dst[key] = copy
            end
        else
            dst[key] = value
        end
    end
end

-- Instance --

-- The keys a preset colors from its accent
local ACCENT_KEYS = { 'accent', 'accentHover', 'accentDim', 'selectedBg', 'selectedText' }

-- A new or reset store on the addon's default, its preset or the baseline in its own accent
---@param gui KajiGUIInstance
---@param store KajiThemeStore
local function SetDefaultTheme(gui, store)
    local accent = gui._defaultAccent
    store.mode = accent and 'custom' or 'preset'
    store.selectedPreset = gui._defaultPreset
    store.customColors = {}
    if accent then
        -- Custom mode takes every other key from the baseline, these keep its alphas
        for _, key in ipairs(ACCENT_KEYS) do
            store.customColors[key] = { accent[1], accent[2], accent[3], DEFAULT_THEME[key][4] }
        end
    end
end

---@param default (string|number[])? a preset or an accent the baseline takes on
function InstanceMixin:_InitTheme(default)
    if type(default) == 'table' then
        self._defaultAccent = default
        self._defaultPreset = BASELINE_PRESET
    else
        self._defaultPreset = default or BASELINE_PRESET
    end
    self.theme = {} ---@type KajiTheme
    self._themeCallbacks = LibStub('CallbackHandler-1.0'):New(self)
    MergeInto(self.theme, DEFAULT_THEME)
end

---The addon's saved theme defaults, on its own default
---@return KajiThemeStore
function InstanceMixin:NewThemeStore()
    local store = CopyTable(Core.ThemeDefaults)
    SetDefaultTheme(self, store)
    return store
end

---@return KajiTheme
function InstanceMixin:GetTheme()
    return self.theme
end

---@return KajiGUIInstance self
function InstanceMixin:ResetTheme()
    local store = self:_Store()
    if store then
        SetDefaultTheme(self, store)
    end
    return self:ApplyTheme()
end

function InstanceMixin:_FireThemeChanged()
    -- Chrome (the window, sidebars, scrollbars) is built once, each part owned by what it paints
    self._themeCallbacks:Fire('ThemeChanged', self.theme)

    for widget in pairs(self._acquired) do
        if widget.UpdateColors then
            widget:UpdateColors()
        end
        Kaji.PaintNotice(widget)
        Kaji.PaintLink(widget)
    end
end

---Returns the r, g, b, a components of a theme color key
---@param key string
---@return number r, number g, number b, number a
function InstanceMixin:Color(key)
    local c = self.theme[key]
    if type(c) == 'table' then
        return c[1], c[2], c[3], c[4] or 1
    end
    return 1, 1, 1, 1
end

---Wraps text in the accent color
---@param text string
---@return string
function InstanceMixin:AccentText(text)
    local a = self.theme.accent
    return '|cFF' .. Core:RGBAToHex(a[1], a[2], a[3]) .. text .. '|r'
end

-- Fonts --

---@param theme KajiTheme
---@param size? 'small'|'normal'|'medium'|'large'|number
---@return number
local function GetThemeFontSize(theme, size)
    if type(size) == 'number' then
        return size
    elseif size == 'small' then
        return theme.fontSizeSmall
    elseif size == 'medium' then
        return theme.fontSizeMedium
    elseif size == 'large' then
        return theme.fontSizeLarge
    end
    return theme.fontSizeNormal
end

---The global font at a theme size, re-applied when the global font changes
---A face, as a font picker's preview passes, draws the letters in that font instead
---@param fontString FontString|EditBox|Font
---@param size? 'small'|'normal'|'medium'|'large'|number
---@param face? string an LSM font name or path
function InstanceMixin:ApplyFont(fontString, size, face)
    if not fontString then return end

    fontString:SetFontStyle(face, GetThemeFontSize(self.theme, size), self.theme.fontOutline)
end

-- Modes --

-- The saved theme store, nil before it exists
function InstanceMixin:_Store()
    if not self._storeAccessor then return nil end
    return self._storeAccessor()
end

function InstanceMixin:_SelectedPreset(store)
    return (store and store.selectedPreset) or self._defaultPreset
end

-- Resolves one color key for the active mode
function InstanceMixin:_ResolveColor(key, store, mode)
    if mode == 'class' and CLASS_COLOR_KEYS[key] then
        local cc = self.classColorProvider()
        if cc then
            if key == 'selectedBg' or key == 'accentHover' then
                return { cc.r, cc.g, cc.b, 0.25 }
            end
            return { cc.r, cc.g, cc.b, 1 }
        end
    end

    if mode == 'custom' and store and store.customColors and store.customColors[key] then
        return CopyColor(store.customColors[key])
    end

    if mode == 'preset' then
        local preset = THEME_PRESETS[self:_SelectedPreset(store)]
        if preset and preset[key] then
            return CopyColor(preset[key])
        end
    end

    -- Class mode takes everything but its class-colored keys from the baseline preset
    if mode == 'class' then
        local base = THEME_PRESETS[BASELINE_PRESET]
        if base and base[key] then
            return CopyColor(base[key])
        end
    end

    -- Custom palettes saved before this key existed get the hover background they already chose
    if key == 'widgetBorder' then
        return self:_ResolveColor('bgHover', store, mode)
    end

    return CopyColor(DEFAULT_THEME[key])
end

---Resolves the active mode from the store and applies it
---@return KajiGUIInstance self
function InstanceMixin:ApplyTheme()
    local store = self:_Store()
    -- A key the theme no longer saves goes, from an old save or an import alike
    if store then
        for key in pairs(store) do
            if Core.ThemeDefaults[key] == nil then
                store[key] = nil
            end
        end
    end
    local mode = (store and store.mode) or 'preset'

    local overrides = {}
    for _, key in ipairs(COLOR_KEY_LIST) do
        overrides[key] = self:_ResolveColor(key, store, mode)
    end
    for _, key in ipairs(FONT_KEYS) do
        if store and store[key] ~= nil then
            overrides[key] = store[key]
        else
            overrides[key] = DEFAULT_THEME[key]
        end
    end

    MergeInto(self.theme, overrides)
    self:_FireThemeChanged()
    return self
end

---@return "preset"|"class"|"custom"
function InstanceMixin:GetMode()
    local store = self:_Store()
    return (store and store.mode) or 'preset'
end

---@param mode "preset"|"class"|"custom"
---@return KajiGUIInstance self
function InstanceMixin:SetMode(mode)
    if not VALID_MODES[mode] then
        return self
    end
    local store = self:_Store()
    if not store then
        return self
    end
    store.mode = mode
    return self:ApplyTheme()
end

-- Presets --

---Name of the currently selected preset
---@return string
function InstanceMixin:GetSelectedPreset()
    return self:_SelectedPreset(self:_Store())
end

---@param name string
---@return KajiGUIInstance self
function InstanceMixin:SetPreset(name)
    if not THEME_PRESETS[name] then
        return self
    end
    local store = self:_Store()
    if not store then
        return self
    end
    store.selectedPreset = name
    store.mode = 'preset'
    return self:ApplyTheme()
end

---Preset color data for a name
---@param name string
---@return table?
function InstanceMixin:GetPreset(name)
    return THEME_PRESETS[name]
end

---Ordered list of preset names
---@return string[]
function InstanceMixin:GetPresetNames()
    return THEME_PRESET_NAMES
end

---Editor metadata for every color key
---@return table[]
function InstanceMixin:GetColorKeys()
    -- The names are built before the locale is set, so they're translated here
    local list = {}
    for i, def in ipairs(THEME_COLOR_KEYS) do
        list[i] = { key = def.key, name = L[def.name], category = def.category, supportsClassColor = def.supportsClassColor }
    end
    return list
end

-- Custom colors --

---@param key string
---@param r number
---@param g number
---@param b number
---@param a? number
---@return KajiGUIInstance self
function InstanceMixin:SetCustomColor(key, r, g, b, a)
    local store = self:_Store()
    if not store then
        return self
    end
    store.customColors = store.customColors or {}
    store.customColors[key] = { r, g, b, a or 1 }
    if store.mode ~= 'custom' then
        store.mode = 'custom'
    end
    return self:ApplyTheme()
end

---@param key string
---@return number[] rgba
function InstanceMixin:GetCustomColor(key)
    local store = self:_Store()
    if store and store.customColors and store.customColors[key] then
        return CopyColor(store.customColors[key])
    end
    return CopyColor(DEFAULT_THEME[key])
end

---Copies a preset's colors into the custom slots and switches to custom mode
---@param name string
---@return KajiGUIInstance self
function InstanceMixin:CopyPresetToCustom(name)
    local preset = THEME_PRESETS[name]
    if not preset then
        return self
    end
    local store = self:_Store()
    if not store then
        return self
    end
    store.customColors = store.customColors or {}
    for key, color in pairs(preset) do
        store.customColors[key] = CopyColor(color)
    end
    store.mode = 'custom'
    return self:ApplyTheme()
end

---Clears all custom colors and re-resolves
---@return KajiGUIInstance self
function InstanceMixin:ResetCustomColors()
    local store = self:_Store()
    if not store then
        return self
    end
    store.customColors = {}
    return self:ApplyTheme()
end

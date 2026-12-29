---@class NorskenCore
local Core = _G.NorskenCore
---@class NorskenCore.GUISharedPages
local Shared = {}
Core.GUISharedPages = Shared
local L = Core.L
local Kaji = Core.Kaji
local ROW_HEIGHT_LAST = Kaji.ROW_HEIGHT_LAST
local ROW_HEIGHT = Kaji.ROW_HEIGHT

local min = math.min
local format = string.format
local ceil, floor = math.ceil, math.floor
local unpack = unpack
local ipairs, pairs = ipairs, pairs
local CopyTable = CopyTable

local IsAddOnLoaded = C_AddOns.IsAddOnLoaded

local Apply = Core.Enum.Apply
local _G = _G

-- Choice lists --

---Dropdown options for a choice list an addon owns, labelled by the options
---@param choices string[]
---@param labels table<string, string>
---@return { value: string, text: string }[]
function Core.ChoiceOptions(choices, labels)
    local options = {}
    for index, value in ipairs(choices) do
        options[index] = { value = value, text = labels[value] }
    end
    return options
end

-- Home page --

local WELCOME_HEIGHT = 60
local QUICK_ACTION_HEIGHT = 32

---@class NorskenCore.HomeAction
---@field label string
---@field tooltip? string
---@field callback fun()

---A home page's greeting, with the addon's version and its quick actions
---@param page table
---@param addon table
---@param title string
---@param lines string[]? shown under the version
---@param action NorskenCore.HomeAction? beside Reload UI, Toggle Anchors for an addon with anchors
function Shared:WelcomeCard(page, addon, title, lines, action)
    local text = { L['Version: '] .. addon.GUI:AccentText(addon:GetVersionText()) }
    for _, line in ipairs(lines or {}) do
        text[#text + 1] = line
    end

    local card = page:Card(title)
    card:Row(WELCOME_HEIGHT, 0):Text(L['Hello, '] .. addon:ColorTextByClass(addon.MyName, addon.MyClass) .. '!', {
        width = 1,
        text = text,
        height = WELCOME_HEIGHT,
        autoHeight = true, -- as tall as its lines, NorskenAuras has one fewer
        bgMode = 'hide',
    })
    card:Separator()

    if not action and not addon.Anchors.boxOnly then
        action = { label = L['Toggle Anchors'], callback = function() addon.Anchors:Toggle() end }
    end
    local row = card:Row(QUICK_ACTION_HEIGHT)
    if action then
        row:Button(action.label, {
            width = 0.5,
            height = QUICK_ACTION_HEIGHT,
            tooltip = action.tooltip,
            callback = action.callback,
        })
    end
    row:Button(L['Reload UI'], { width = action and 0.5 or 1, height = QUICK_ACTION_HEIGHT, callback = ReloadUI })
end

---The language, minimap icon and compartment rows every addon's settings card starts with
---@param card table
---@param addon table
function Shared:AddonSettings(card, addon)
    Shared:LanguageSetting(card, addon)
    card:SettingRows(addon.launcherDB, {
        { key = 'hide', label = L['Hide Minimap Icon'] },
        {
            key = 'hideCompartment',
            label = L['Hide AddOn Compartment Entry'],
            tooltip = L["The game's AddOn list at the minimap."],
        },
    }, function() addon:UpdateLauncher() end)
end

-- Support links --

local SUPPORT_LOGOS = 'Interface\\AddOns\\NorskenCore\\Media\\SupportLogos\\'
local SUPPORT_ICON = 21 -- the prompt's icon, as big as the footer's
-- Each addon has its own repo, its name ends the link and leads the title
local GITHUB_LINK = { text = 'GitHub', title = L['View %s on %s'], icon = 'github2W', size = 19, width = 19, color = 'ffffffff', link = 'https://github.com/Nrsken/', repo = true }
-- each site's brand colour tints its footer icon and glow, the prompt's icon and the name in the prompt's title;
-- sized to look alike as the header's are: the full circle and solid shapes smaller, the thin cup larger, width the drawn shape's
local SUPPORT_LINKS = {
    { text = 'Twitch',  title = L['Support My %s'],    icon = 'twitchv2W',  size = 20, width = 18, color = 'ff9146ff', link = 'www.twitch.tv/norskenwow' },
    { text = 'Discord', title = L['Join My %s'],       icon = 'discordv2W', size = 21, width = 21, color = 'ff5865f2', link = 'https://discord.com/invite/23bS8pHfuX' },
    GITHUB_LINK,
    { text = 'Ko-fi',   title = L['Support Me on %s'], icon = 'kofiW',      size = 22, width = 22, color = 'ffff6433', link = 'https://ko-fi.com/norskenwow' },
    -- PayPal's lighter blue, its navy doesn't show on the dark footer
    { text = 'PayPal',  title = L['Support Me on %s'], icon = 'paypalW',    size = 19, width = 15, color = 'ff009cde', link = 'https://streamelements.com/norskenwow/tip' },
}

---@param addon table
---@param site table
---@param siteName string the site's name, colored or plain
---@return string
local function GetSupportTitle(addon, site, siteName)
    if site.repo then
        return format(site.title, addon.name, siteName)
    end
    return format(site.title, siteName)
end

-- The game can't open a link, so a prompt shows it to copy
---@param addon table
---@param site table
local function PromptSupportLink(addon, site)
    local color = CreateColorFromHexString(site.color)
    local r, g, b = color:GetRGB()
    local logo = SUPPORT_LOGOS .. site.icon
    addon.GUI:Prompt({
        title = GetSupportTitle(addon, site, color:WrapTextInColorCode(site.text)),
        text = site.repo and site.link .. addon.name or site.link,
        editBox = true,
        editBoxLabel = L['CTRL-C to copy'],
        texture = { path = logo .. '.png', glow = logo .. '_glow.png', width = SUPPORT_ICON, height = SUPPORT_ICON, color = { r = r, g = g, b = b } },
    })
end

---The window's footer: the Twitch, Discord, GitHub, Ko-fi and PayPal buttons, each opening its link to copy, then the addon's
---version and slash command.
---@param window table
---@param addon table the addon whose window it is, its prompt shows the link
function Shared:AddSupportFooter(window, addon)
    for _, site in ipairs(SUPPORT_LINKS) do
        window:AddFooterSocial({
            icon = SUPPORT_LOGOS .. site.icon .. '.png',
            glow = SUPPORT_LOGOS .. site.icon .. '_glow.png',
            size = site.size,
            width = site.width,
            color = { CreateColorFromHexString(site.color):GetRGB() },
            tooltip = site.text,
            tooltipText = GetSupportTitle(addon, site, site.text),
            onClick = function() PromptSupportLink(addon, site) end,
        })
    end
    window:SetFooterText(addon.slashCommand .. ' . ' .. addon.slashCommand .. ' reset')
end

-- Drawn whole, as the icon's own texture is cropped by the icon zoom
---@param canvas Frame
---@return boolean
local function DrawGitHubMark(canvas)
    local mark = canvas._githubMark
    if not mark then
        mark = canvas:CreateTexture(nil, 'ARTWORK')
        mark:NCSetInside(canvas, 0, 0)
        mark:NCDisablePixelSnap()
        mark:SetTexture(SUPPORT_LOGOS .. GITHUB_LINK.icon .. '.png')
        canvas._githubMark = mark
    end
    mark:Show()
    return true
end

---A home page's last card, where to report bugs and leave ideas
---@param page table
---@param addon table
function Shared:SupportCard(page, addon)
    local row = page:Card(L['Help & Support']):Row(QUICK_ACTION_HEIGHT)
    row:Icon({
        width = 'fill',
        size = QUICK_ACTION_HEIGHT,
        showBorder = false,
        draw = DrawGitHubMark,
        text = {
            text = L['Found a bug or have an idea?'],
            description = L['Bug reports and ideas both go on GitHub.'],
            color = addon.Theme.textPrimary,
            spacing = 10,
        },
    })
    row:Button(L['View on GitHub'], {
        fixedWidth = 150,
        height = QUICK_ACTION_HEIGHT,
        callback = function() PromptSupportLink(addon, GITHUB_LINK) end,
    })
end

-- Load-time settings prompt one reload when the user leaves the page, never per edit; latest reason wins.
-- Written on Core so every addon's pages reach it, one settings window shows at a time.
local pendingReload

---@param reason string shown in the reload prompt
function Core:RequestReload(reason)
    pendingReload = reason
end

function Core:PromptPendingReload()
    if not pendingReload then return end

    local reason = pendingReload
    pendingReload = nil
    self.GUI:ReloadPrompt(reason)
end

-- { key, label } specs drive the color-picker grids below. key indexes the shared Colors.<category>.
-- Game terms pull Blizzard's own localized global strings so they translate for free.
local PowerColorSpecs = {
    { key = 0,  label = _G.MANA },
    { key = 1,  label = _G.RAGE },
    { key = 2,  label = _G.FOCUS },
    { key = 3,  label = _G.ENERGY },
    { key = 6,  label = _G.RUNIC_POWER },
    { key = 8,  label = _G.LUNAR_POWER },
    { key = 11, label = _G.MAELSTROM },
    { key = 13, label = _G.INSANITY },
    { key = 17, label = _G.FURY },
    { key = 18, label = _G.PAIN },
    { key = 4,  label = L['Combo Points'] },
    { key = 9,  label = L['Holy Power'] },
    { key = 7,  label = L['Soul Shards'] },
    { key = 12, label = L['Chi'] },
    { key = 16, label = L['Arcane Charges'] },
    { key = 19, label = L['Essence'] },
    { key = 5,  label = L['Runes'] },
    { key = 'SOULS', label = L['Souls'] },
    { key = 'ICICLES', label = L['Icicles'] },
    { key = 'TIP_OF_THE_SPEAR', label = L['Tip of the Spear'] },
}

local RuneColorSpecs = {
    { key = 1, label = L['Blood'] },
    { key = 2, label = L['Frost'] },
    { key = 3, label = L['Unholy'] },
}

local StaggerColorSpecs = {
    { key = 1, label = L['Light Stagger'] },
    { key = 2, label = L['Moderate Stagger'] },
    { key = 3, label = L['Heavy Stagger'] },
}

local ReactionColorSpecs = {}
for i = 1, 8 do
    ReactionColorSpecs[i] = { key = i, label = _G['FACTION_STANDING_LABEL' .. i] }
end

local ClassColorSpecs = {}
local ClassTokens = {
    'DEATHKNIGHT', 'DEMONHUNTER', 'DRUID', 'EVOKER', 'HUNTER', 'MAGE', 'MONK',
    'PALADIN', 'PRIEST', 'ROGUE', 'SHAMAN', 'WARLOCK', 'WARRIOR',
}
for _, token in ipairs(ClassTokens) do
    ClassColorSpecs[#ClassColorSpecs + 1] = { key = token, label = LOCALIZED_CLASS_NAMES_MALE[token] }
end

local StatusColorSpecs = {
    { key = 'Tapped',       label = L['Tapped'] },
    { key = 'Disconnected', label = L['Disconnected'] },
    { key = 'Dead',         label = L['Dead'] },
}

local DispelColorTypes = {
    { key = 'None',    label = L['None'] },
    { key = 'Magic',   label = L['Magic'] },
    { key = 'Curse',   label = L['Curse'] },
    { key = 'Disease', label = L['Disease'] },
    { key = 'Poison',  label = L['Poison'] },
    { key = 'Bleed',   label = L['Bleed'] },
    { key = 'Enrage',  label = L['Enrage'] },
}

local formatOptions = {
    { key = '%0.1f',                     text = L['Tenths (2.4)'] },
    { key = '%0.1fs',                    text = L['Tenths with s (2.4s)'] },
    { key = '%d',                        text = L['Seconds (7)'] },
    { key = '%ds',                       text = L['Seconds with s (7s)'] },
    { key = Core.MINUTES_SECONDS_FORMAT, text = L['Minutes and Seconds (2:10)'] },
    { key = '%dm',                       text = L['Minutes (3m)'] },
    { key = '%dh',                       text = L['Hours (2h)'] },
    { key = '%dd',                       text = L['Days (3d)'] },
}

-- rebuilt before the change goes out, so every addon redraws with the new ones
local function RefreshFormatter()
    Core:RefreshCurves()
    Core:RefreshAuraDurationFormatter()
    Core:SharedSettingsChanged(Apply.Text)
end

-- key indexes the shared Colors.
local ColorCategories = {
    { type = 'label',   key = 'colors',       text = L['Colors'] },
    { key = 'Class',    text = L['Class'],    title = L['Class Colors'],    specs = ClassColorSpecs },
    { key = 'Power',    text = L['Power'],    title = L['Power Colors'],    specs = PowerColorSpecs },
    { key = 'Runes',    text = L['Runes'],    title = L['Rune Colors'],     specs = RuneColorSpecs },
    { key = 'Stagger',  text = L['Stagger'],  title = L['Stagger Colors'],  specs = StaggerColorSpecs },
    { key = 'Reaction', text = L['Reaction'], title = L['Reaction Colors'], specs = ReactionColorSpecs },
    { key = 'Status',   text = L['Status'],   title = L['Status Colors'],   specs = StatusColorSpecs,  storeAlpha = true },
    { key = 'Dispel',   text = L['Dispel'],   title = L['Dispel Colors'],   specs = DispelColorTypes,  storeAlpha = true },
}

local function RefreshColors()
    Core:LoadCustomColors()
    Core:SharedSettingsChanged(Apply.Color)
end

local function BuildColorsPage(page, db, category)
    local dbTable = db[category.key]
    local specs = category.specs
    local card = page:Card(category.title, 'all')

    card:Rebuild(function(c)
        for i = 1, #specs, 3 do
            local row = c:Row(ROW_HEIGHT)

            for j = i, min(i + 2, #specs) do
                local spec = specs[j]

                row:ColorPicker(spec.label, {
                    width = (1 / 3),
                    value = dbTable[spec.key],
                    callback = function(r, g, b, a)
                        dbTable[spec.key] = category.storeAlpha and { r, g, b, a } or { r, g, b }
                        RefreshColors()
                    end,
                })
            end
        end

        c:Row(ROW_HEIGHT_LAST - 9, 0):Button(L['Reset to Default'], {
            width = 1,
            height = 30,
            yOffset = -2,
            callback = function()
                page.gui:Prompt({
                    title = L['Reset to Default'],
                    text = format(L["Reset all %s to their defaults?"], category.title),
                    onAccept = function()
                        -- Written in place, dbTable is the live shared table the pickers hold.
                        for key, color in pairs(Core:GetSharedDefaults().Colors[category.key]) do
                            dbTable[key] = CopyTable(color)
                        end
                        RefreshColors()
                        card:Rebuild()
                    end,
                    acceptText = L['Reset'],
                    cancelText = L['Cancel'],
                })
            end,
        })
    end)
end

-- Texture preview --

-- Drawn through the modules' own resolvers; a fixed fill, never live data.
local PREVIEW_TYPE = 'TexturePreview'
local PREVIEW_BAR_HEIGHT = 22
local PREVIEW_FILL = 0.62
local PREVIEW_PAD = 12 -- checker showing around the bar, so the backdrop and border sit on it
local PREVIEW_CHECKER = Core.Media.GUITextures .. 'PreviewChecker.png'
local PREVIEW_ICON_GAP = 4

-- GUI-only sentinel for the flat backdrop, the db stores nil.
local FLAT_BACKGROUND = '__FLAT'

local PreviewMixin = {}

function PreviewMixin:OnAcquire(parent)
    self:SetParent(parent)
    self:ClearAllPoints()
    -- Reparenting resets levels; keep the border frame above the bar, as the castbars draw it.
    self.bar:SetFrameLevel(self.holder:GetFrameLevel() + 1)
    self.borders:SetFrameLevel(self.holder:GetFrameLevel() + 5)
    self:Show()
    self:Refresh()
end

function PreviewMixin:Refresh()
    local c = Core:GetClassColor(Core.MyClass)
    local bg, border = Core:GetBackdropColor(), Core:GetBorderColor()
    self.holder:SetBackgroundTexture(Core:GetBarBackground())
    self.holder:SetBackgroundColor(bg[1], bg[2], bg[3], bg[4])
    self.borders:SetBorderColor(border[1], border[2], border[3], border[4])
    self.iconHolder:SetBorderColor(border[1], border[2], border[3], border[4])
    self.bar:SetStatusBarTexture(Core:GetStatusbar())
    self.bar:SetStatusBarColor(c.r, c.g, c.b, 1)
    Core:SetSpark(self.spark, nil, PREVIEW_BAR_HEIGHT)
    -- Anchored after the bar texture is set, as the castbars do: the fill texture only exists from then.
    self.spark:ClearAllPoints()
    self.spark:SetPoint('CENTER', self.bar:GetStatusBarTexture(), 'RIGHT', 0, 0)
end

Kaji:RegisterWidgetType(PREVIEW_TYPE, function()
    local frame = Mixin(CreateFrame('Frame'), PreviewMixin)

    -- Checkerboard so a translucent backdrop doesn't vanish into the card's dark fill.
    local checker = frame:CreateTexture(nil, 'BACKGROUND')
    checker:SetTexture(PREVIEW_CHECKER, 'REPEAT', 'REPEAT')
    checker:SetHorizTile(true)
    checker:SetVertTile(true)
    checker:SetAllPoints()

    local iconHolder = CreateFrame('Frame', nil, frame)
    iconHolder:NCSetSize(PREVIEW_BAR_HEIGHT, PREVIEW_BAR_HEIGHT)
    iconHolder:NCSetPoint('LEFT', frame, 'LEFT', PREVIEW_PAD, 0)
    iconHolder:NCAddBorders()
    frame.iconHolder = iconHolder

    local icon = iconHolder:CreateTexture(nil, 'ARTWORK')
    icon:NCSetInside(iconHolder)
    icon:SetTexture(Core.QuestionMarkTexture)
    icon:NCSetZoom()

    local holder = CreateFrame('Frame', nil, frame)
    holder:NCSetHeight(PREVIEW_BAR_HEIGHT)
    holder:NCSetPoint('LEFT', iconHolder, 'RIGHT', PREVIEW_ICON_GAP, 0)
    holder:NCSetPoint('RIGHT', frame, 'RIGHT', -PREVIEW_PAD, 0)
    holder:NCCreateBackdrop()
    frame.holder = holder

    local bar = CreateFrame('StatusBar', nil, holder)
    bar:NCSetPoint('TOPLEFT', holder, 'TOPLEFT', 1, -1)
    bar:NCSetPoint('BOTTOMRIGHT', holder, 'BOTTOMRIGHT', -1, 1)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(PREVIEW_FILL)
    frame.bar = bar

    local spark = bar:CreateTexture(nil, 'OVERLAY')
    spark:NCDisablePixelSnap()
    spark:SetBlendMode('ADD')
    frame.spark = spark

    local borders = CreateFrame('Frame', nil, holder)
    borders:SetAllPoints(holder)
    borders:NCAddBorders()
    frame.borders = borders

    return frame
end)

local function BuildTexturesPage(page, db)
    local bar, spark, borders = db.profileBar, db.profileSpark, db.profileBorder
    local preview

    -- The preview is one bar, so it follows every tick; the modules wait for the input to settle.
    ---@param part NorskenCore.Apply
    local function Update(part)
        Core:SharedSettingsChanged(part)
        preview:Refresh()
    end

    page:Card(L['Textures']):Rebuild(function(c)
        -- Only the solid spark takes a width, art sparks keep their own proportions.
        local isSolid = spark.sparkTexture == 'Solid'

        preview = c:Row(ROW_HEIGHT_LAST):Widget(PREVIEW_TYPE, nil, { width = 1 })

        c:Separator(L['Bar'], { useLabel = true })
        local barRow = c:Row(ROW_HEIGHT)
        barRow:Dropdown(L['Texture'], {
            width = 0.5,
            media = 'statusbar',
            value = bar.statusBar,
            searchable = true,
            tooltip = L['Used by every module set to follow the global texture.'],
            callback = function(key)
                bar.statusBar = key
                Update(Apply.Look)
            end,
        })
        barRow:Dropdown(L['Background'], {
            width = 0.5,
            media = 'statusbar',
            options = { { key = FLAT_BACKGROUND, text = L['Flat'] } },
            value = bar.backgroundTexture or FLAT_BACKGROUND,
            searchable = true,
            tooltip = L['Texture for the empty part of the bar, tinted by the backdrop color. Flat keeps a plain fill.'],
            callback = function(key)
                bar.backgroundTexture = key ~= FLAT_BACKGROUND and key or nil
                Update(Apply.Look)
            end,
        })

        c:Separator(L['Castbar Spark'], { useLabel = true })
        local sparkRow = c:Row(ROW_HEIGHT)
        sparkRow:Dropdown(L['Texture'], {
            width = 0.5,
            media = 'spark',
            value = spark.sparkTexture,
            searchable = true,
            tooltip = L['Used by every castbar set to follow the global spark.'],
            callback = function(key)
                spark.sparkTexture = key
                Update(Apply.Look)
                if (key == 'Solid') ~= isSolid then c:Rebuild() end
            end,
        })
        sparkRow:ColorPicker(L['Color'], {
            width = 0.5,
            value = spark.color,
            callback = function(r, g, b, a)
                spark.color = { r, g, b, a }
                Update(Apply.Color)
            end,
        })

        local sizeRow = c:Row(ROW_HEIGHT)
        sizeRow:Slider(L['Scale'], {
            width = 0.5,
            min = 0.5,
            max = 4,
            step = 0.05,
            value = spark.Scale,
            tooltip = L['Scales the spark against the bar height. Art sparks keep their own proportions.'],
            callback = function(val)
                spark.Scale = val
                Update(Apply.Look)
            end,
            callbackOnRelease = true,
        })
        if isSolid then
            sizeRow:Slider(L['Width'], {
                width = 0.5,
                min = 1,
                max = 16,
                step = 1,
                value = spark.Width,
                callback = function(val)
                    spark.Width = val
                    Update(Apply.Look)
                end,
            })
        end

        c:Separator(L['Icons'], { useLabel = true })
        c:Row(ROW_HEIGHT):Slider(L['Zoom'], {
            width = 1,
            min = 0,
            max = 1,
            step = 0.01,
            value = db.IconZoom,
            tooltip = L['How far every icon is cropped in, unless it has its own zoom.'],
            -- Only the icons following it are cropped again, so no addon has to re-apply
            callback = function(val)
                db.IconZoom = val
                Core:RefreshIconZoom()
            end,
        })

        c:Separator(L['Borders & Backdrops'], { useLabel = true })
        local colorRow = c:Row(ROW_HEIGHT_LAST, 0)
        colorRow:ColorPicker(L['Border Color'], {
            width = 0.5,
            value = borders.BorderColor,
            tooltip = L['Used by every module set to follow the global border.'],
            callback = function(r, g, b, a)
                borders.BorderColor = { r, g, b, a }
                Update(Apply.Color)
            end,
        })
        colorRow:ColorPicker(L['Backdrop Color'], {
            width = 0.5,
            value = borders.BackdropColor,
            tooltip = L['Used by every module set to follow the global backdrop.'],
            callback = function(r, g, b, a)
                borders.BackdropColor = { r, g, b, a }
                Update(Apply.Color)
            end,
        })
    end)
end

local POINTS = {
    { key = 'pointOne',   color = 'colorOne' },
    { key = 'pointTwo',   color = 'colorTwo' },
    { key = 'pointThree', color = 'colorThree' },
    { key = 'pointFour',  color = 'colorFour' },
    { key = 'pointFive',  color = 'colorFive' },
    { key = 'pointSix',   color = 'colorSix' },
}

local COLOR_MODES = {
    { id = 'breakpoint', text = L['Breakpoint Colors'], hint = L['Color changes instantly at each breakpoint.'] },
    { id = 'curve',      text = L['Curve Colors'],      hint = L['Color fades smoothly between breakpoints.'] },
    { id = 'single',     text = L['Single Color'],      hint = L['One color for everything.'] },
}

local RADIO_ROW_HEIGHT = 32
local TABLE_ROW_HEIGHT = 32
local FIELD_TOP = 14 -- label-less fields still leave their label strip empty, lift them into it
local SECONDS_PER_UNIT = { s = 1, m = 60, h = 3600, d = 86400 }

local function FormatSeconds(seconds)
    if seconds >= 86400 and seconds % 86400 == 0 then return (seconds / 86400) .. 'd' end
    if seconds >= 3600 and seconds % 3600 == 0 then return (seconds / 3600) .. 'h' end
    if seconds >= 60 and seconds % 60 == 0 then return (seconds / 60) .. 'm' end
    return seconds .. 's'
end

-- Accepts whole seconds with an optional s/m/h/d unit: 90, 90s, 5m, 1h, 1d.
local function ParseSeconds(text)
    local num, unit = text:lower():match('^%s*(%d+)%s*([smhd]?)%s*$')
    if not num then return end
    return tonumber(num) * SECONDS_PER_UNIT[unit ~= '' and unit or 's']
end

local function TooltipFiller(title, body)
    return function(tooltip, frame)
        local theme = frame._kajiGui.theme
        tooltip:SetText(title, theme.accent[1], theme.accent[2], theme.accent[3], 1, false)
        tooltip:AddLine(body, theme.textSecondary[1], theme.textSecondary[2], theme.textSecondary[3], true)
    end
end

local startTooltip = TooltipFiller(L['Start Time'],
    L['Kicks in when this much time is left. Type 90, 5m, 1h or 1d.'])

local function BuildDurationTextPage(page, db)
    local points = db.profileBreakPoints

    page:SetCondition('never', function() return false end)

    -- The formatter forces point one to start at 0.
    local function StartOf(i)
        return i == 1 and 0 or points[POINTS[i].key].threshold
    end

    local modeCard = page:Card(L['Color Mode'])
    local rowsCard = page:Card(L['Breakpoints'])

    local examples = {}

    local function ExampleText(i)
        local start, nextPoint = StartOf(i), POINTS[i + 1]
        local sample = nextPoint and (start + points[nextPoint.key].threshold) / 2 or start * 2
        local fmt = points[POINTS[i].key].format
        local div, step, nearest = Core:GetDurationFormatUnit(fmt)
        local value = sample / div
        if step < 1 then
            value = ceil(value * 10) / 10
        else
            value = nearest and floor(value + 0.5) or ceil(value)
        end
        local color = db.durationSingleColor and db.durationSingleColorValue
            or (db.durationCurveColors and db.profileColorCurve or db.profileColorBreakPoint)[POINTS[i].color]
        local text = fmt == Core.MINUTES_SECONDS_FORMAT and format(fmt, floor(value / 60), value % 60) or format(fmt, value)
        return CreateColor(unpack(color)):WrapTextInColorCode(text)
    end

    local function RefreshExamples()
        for i, example in ipairs(examples) do example:SetText(ExampleText(i)) end
    end

    modeCard:Rebuild(function(c)
        local mode = Core:GetSharedDurationMode()
        local previous
        for i, info in ipairs(COLOR_MODES) do
            local selected = mode == info.id
            local isLast = i == #COLOR_MODES
            previous = c:Row(RADIO_ROW_HEIGHT, isLast and 0 or nil):Radio(info.text, {
                width = 1,
                description = info.hint,
                selected = selected,
                linkTo = previous,
                callback = function()
                    db.durationBreakpointColors = (info.id == 'breakpoint')
                    db.durationCurveColors = (info.id == 'curve')
                    db.durationSingleColor = (info.id == 'single')
                    RefreshFormatter()
                    c:Rebuild()
                    rowsCard:Rebuild()
                end,
            })
        end
    end)

    rowsCard:Rebuild(function(c)
        local showColors = not db.durationSingleColor
        local colorTable = db.durationCurveColors and db.profileColorCurve or db.profileColorBreakPoint
        local widths = showColors and { 0.15, 0.45, 0.15, 0.25 } or { 0.2, 0.5, nil, 0.3 }
        local startBoxes = {}
        wipe(examples)

        if not showColors then
            c:Row(ROW_HEIGHT):ColorPicker(L['Color'], {
                width = 0.5,
                value = db.durationSingleColorValue,
                callback = function(r, g, b, a)
                    db.durationSingleColorValue = { r, g, b, a }
                    RefreshExamples()
                    RefreshFormatter()
                end,
            })
        end

        local header = c:Row(16)
        for col, title in ipairs({ L['Starts At'], L['Shown As'], showColors and L['Color'] or false, L['Looks Like'] }) do
            if title then
                header:Text(nil, { width = widths[col], text = title, height = 16, autoHeight = false, bgMode = 'hide' })
            end
        end

        for i, point in ipairs(POINTS) do
            local dbPoint = points[point.key]
            local isFirst = i == 1
            local isLast = i == #POINTS
            local row = c:Row(TABLE_ROW_HEIGHT, isLast and 0 or nil)

            startBoxes[i] = row:EditBox(nil, {
                width = widths[1],
                yOffset = FIELD_TOP,
                value = FormatSeconds(StartOf(i)),
                conditions = isFirst and { 'never' } or nil,
                tooltip = not isFirst and startTooltip or nil,
                callback = not isFirst and function(text)
                    local seconds = ParseSeconds(text)
                    local nextPoint = POINTS[i + 1]
                    -- Rows have to stay in order, anything else snaps back to the stored value.
                    if seconds and seconds > StartOf(i - 1) and (not nextPoint or seconds < points[nextPoint.key].threshold) then
                        dbPoint.threshold = seconds
                        RefreshExamples()
                        RefreshFormatter()
                    end
                    startBoxes[i]:SetValue(FormatSeconds(dbPoint.threshold))
                end or nil,
            })

            row:Dropdown(nil, {
                width = widths[2],
                yOffset = FIELD_TOP,
                options = formatOptions,
                value = dbPoint.format,
                callback = function(key)
                    dbPoint.format = key
                    RefreshExamples()
                    RefreshFormatter()
                end,
            })

            if showColors then
                row:ColorPicker(nil, {
                    width = widths[3],
                    yOffset = FIELD_TOP,
                    hideHex = true, -- Looks Like shows the colour
                    value = colorTable[point.color],
                    callback = function(r, g, b, a)
                        colorTable[point.color] = { r, g, b, a }
                        RefreshExamples()
                        RefreshFormatter()
                    end,
                })
            end

            examples[i] = row:Text(nil, {
                width = widths[4],
                text = ExampleText(i),
                height = 24,
                autoHeight = false,
                justify = 'CENTER',
                bgMode = 'show',
            })
        end
    end)
end

Shared.ColorCategories = ColorCategories

---@param page table
---@param item table one of ColorCategories
function Shared:BuildColors(page, item)
    -- The search harvester walks the caption row too, it has no card.
    if item.type == 'label' then return end

    BuildColorsPage(page, Core:GetSharedSettings().Colors, item)
end

---@param page table
function Shared:BuildTextures(page)
    BuildTexturesPage(page, Core:GetSharedSettings().globalMedia)
end

---@param page table
function Shared:BuildDurationText(page)
    BuildDurationTextPage(page, Core:GetSharedSettings().globalMedia)
end

-- Global Settings --

local GLOBAL_PAGE = 'globalSettings'
local THEME_ITEM = 'themePage'
local CDM_ANCHOR_ITEM = 'globalCDMAnchor'
-- Unit frame addons without a frame chooser hang off the anchor from its page
local HAS_CDM_ANCHOR_ITEM = IsAddOnLoaded('ElvUI') or IsAddOnLoaded('EllesmereUI')
Shared.GLOBAL_PAGE = GLOBAL_PAGE
Shared.THEME_ITEM = THEME_ITEM
Shared.DURATION_TEXT_ITEM = 'globalDurationText'

local globalOpeners = {} ---@type table<table, fun(itemKey: string?)> each window's GUI -> how it opens its page

---A link to one item of this window's Global Settings, for a setting that follows it.
---@param gui table the window's KajiGUI instance
---@param itemKey string
---@param tooltip string
---@return KajiGUILink
function Shared:GlobalLink(gui, itemKey, tooltip)
    return {
        tooltip = tooltip,
        onClick = function() globalOpeners[gui](itemKey) end,
    }
end

---A link to the CDM Anchor item of this window's Global Settings, nil while it isn't listed
---@param gui table the window's KajiGUI instance
---@return KajiGUILink?
function Shared:CDMAnchorLink(gui)
    if not HAS_CDM_ANCHOR_ITEM then return end

    return Shared:GlobalLink(gui, CDM_ANCHOR_ITEM, L['Open CDM Anchor'])
end

---Registers the Global Settings page on an addon's GUI: the shared settings and the GUI theme in a page list.
---@param gui table the addon's KajiGUI instance
---@param addon table the addon whose window it is, it asks for the reloads
---@param open fun(itemKey: string?) shows the page, on that item when given
---@param extra table[]? the addon's own items { key, text, build = fun(page) }, listed before Theme
function Shared:RegisterGlobalPage(gui, addon, open, extra)
    globalOpeners[gui] = open
    local items = {
        { type = 'label',                  key = 'general',          text = L['General'] },
        { key = 'globalFonts',             text = L['Fonts'] },
        { key = 'globalTextures',          text = L['Textures'] },
        { key = Shared.DURATION_TEXT_ITEM, text = L['Duration Text'] },
        { key = 'globalLanguage',          text = L['Language'] },
    }
    if HAS_CDM_ANCHOR_ITEM then
        items[#items + 1] = { key = CDM_ANCHOR_ITEM, text = L['CDM Anchor'] }
    end
    local builds = {
        globalFonts = function(page) Shared:BuildFonts(page) end,
        globalTextures = function(page) Shared:BuildTextures(page) end,
        [Shared.DURATION_TEXT_ITEM] = function(page) Shared:BuildDurationText(page) end,
        globalLanguage = function(page) Shared:BuildLanguage(page, addon) end,
        [CDM_ANCHOR_ITEM] = function(page) Shared:BuildCDMAnchor(page, function() open(CDM_ANCHOR_ITEM) end) end,
        [THEME_ITEM] = function(page) Shared:BuildTheme(page, function() open(THEME_ITEM) end) end,
    }
    for _, item in ipairs(extra or {}) do
        items[#items + 1] = item
        builds[item.key] = item.build
    end
    items[#items + 1] = { key = THEME_ITEM, text = L['Theme'] }
    for _, item in ipairs(ColorCategories) do
        items[#items + 1] = item
    end

    -- the harvest skips card titles, so each item's name is a term of its own and opens it
    local search = {
        { text = L['Global Font'],  itemKey = 'globalFonts' },
        { text = L['Theme Mode'],   itemKey = THEME_ITEM },
        { text = L['Copy From'],    itemKey = THEME_ITEM },
        { text = L['Reset Custom'], itemKey = THEME_ITEM },
    }
    for _, item in ipairs(items) do
        if item.type ~= 'label' then
            search[#search + 1] = { text = item.text, itemKey = item.key }
        end
    end

    -- The whole window, its list the size of the window's own
    gui:RegisterPage(GLOBAL_PAGE, {
        mode = 'clean',
        window = true,
        search = search,
        sidebar = { items = items, width = gui.theme.sidebarWidth, default = 'globalFonts', create = gui.CreateSidebarColumn },
        build = function(page, _, itemKey, item)
            if item.specs then
                Shared:BuildColors(page, item)
            elseif builds[itemKey] then
                builds[itemKey](page)
            end
        end,
    })
end

---The mark and name in a window's header, new each time as a window paints its own layers
---@param addon table
---@param oneLine? boolean for a slim header, a smaller mark and no version under the name
---@return KajiGUIWindowLogo
function Shared:WindowLogo(addon, oneLine)
    return {
        layers = {
            {
                texture = Core.Media.Logo,
                glow = Core.Media.LogoGlow,
                size = oneLine and 24 or 40,
                anchor = { 'LEFT', 'LEFT', oneLine and -11 or -8, 1 },
                color = 'accent',
                alpha = 1,
            },
        },
        title = 'Norsken',
        titleAccent = addon.shortName,
        version = not oneLine and addon:GetVersionText() or nil,
        oneLine = oneLine,
    }
end

local HEADER_TOOLTIPS = {
    close = L['Close Settings'],
    home = L['Open Home Page'],
    global = L['Open Global Settings'],
    anchors = L['Open Anchors'],
    grid = L['Toggle Grid'],
    theme = L['Open Theme Settings'],
    preview = L['Preview Every Display'],
    settings = L['Settings'],
    help = L['Help'],
}

---A window header button both addons have, for AddHeaderButton.
---@param name 'close'|'home'|'global'|'anchors'|'grid'|'theme'|'preview'|'settings'|'help'
---@param onClick fun(button: any) the header button, SetActive marks a toggle on
---@return table
function Shared:HeaderButton(name, onClick)
    local config = Kaji.HeaderIcon(name)
    config.tooltip = HEADER_TOOLTIPS[name]
    config.onClick = onClick
    config.windowPage = name == 'global' or name == 'settings'
    return config
end

---The buttons every window starts with, a home button only for an addon with a home page
---@param window KajiGUIWindow
---@param openHome? fun()
function Shared:AddWindowButtons(window, openHome)
    window:AddHeaderButton(self:HeaderButton('close', function() window:Hide() end))
    if openHome then
        window:AddHeaderButton(self:HeaderButton('home', openHome))
    end
end

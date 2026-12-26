---@class NorskenCore
local Core = select(2, ...)
local SOLID = Core.WhiteTexture
local LSM = Core.Libs.LSM

local hooksecurefunc = hooksecurefunc
local PlaySoundFile = PlaySoundFile
local CreateFrame = CreateFrame
local tonumber = tonumber
local UIParent = UIParent
local pcall = pcall
local next = next
local type = type

local IsKnownFile = C_UIFileAsset.IsKnownFile
local GetAtlasInfo = C_Texture.GetAtlasInfo
local GetFileID = C_UIFileAsset.GetFileID

local STANDARD_TEXT_FONT = STANDARD_TEXT_FONT

-- LSM drops a font on koKR, zhCN, zhTW and ruRU clients unless its mask has their locale bit
local WEST_AND_RU = LSM.LOCALE_BIT_western + LSM.LOCALE_BIT_ruRU
-- The client's own font, as a Latin one draws CJK text as boxes
local FALLBACK_FONT = STANDARD_TEXT_FONT
local FALLBACK_SIZE = 12
local DEFAULT_FONT_NAME = 'Expressway'
local FALLBACK_PATHS = {
    font = FALLBACK_FONT,
    statusbar = [[Interface\TargetingFrame\UI-StatusBar]],
    spark = SOLID,
}

Core.Media = {
    Fonts = {},
    Statusbars = {},
    Sounds = {},
    Solid = SOLID,
    GUITextures = 'Interface\\AddOns\\NorskenCore\\Media\\GUITextures\\',
    -- White shapes for texture displays, tinted by whoever draws them
    Shapes = 'Interface\\AddOns\\NorskenCore\\Media\\Shapes\\',
    Buttons = 'Interface\\AddOns\\NorskenCore\\Media\\Buttons\\',
    -- The white Norsken mark, tinted by whoever draws it
    Logo = 'Interface\\AddOns\\NorskenCore\\Media\\Logo\\NorskenLogo.png',
    LogoBG = 'Interface\\AddOns\\NorskenCore\\Media\\Logo\\NorskenLogoBG.png',
    -- A thick white ring, tinted by whoever draws it
    Ring = 'Interface\\AddOns\\NorskenCore\\Media\\CursorCircles\\nauraThick.png',
    LogoGlow = 'Interface\\AddOns\\NorskenCore\\Media\\Logo\\NorskenLogoGlow.png',
    FallbackFont = FALLBACK_FONT,
    FallbackSize = FALLBACK_SIZE,
    DefaultFont = DEFAULT_FONT_NAME,
}
-- White speaker lines, on whatever plays or sets a sound
Core.Media.SoundIcon = Core.Media.GUITextures .. 'audio-lines.png'

-- What PlaySoundFile takes as a channel, in the options' order
Core.SOUND_CHANNELS = { 'Master', 'SFX', 'Music', 'Ambience', 'Dialog' }

-- A setting holding it follows the one a level up, usually the shared global one
Core.GLOBAL_MEDIA = '__GLOBAL'

-- Registration --

local MEDIA_KEYS = {
    font = 'Fonts',
    statusbar = 'Statusbars',
    sound = 'Sounds',
}

local MEDIA_PATHS = {
    font = [[Interface\AddOns\NorskenCore\Media\Fonts\]],
    statusbar = [[Interface\AddOns\NorskenCore\Media\Statusbars\]],
    sound = [[Interface\AddOns\NorskenCore\Media\Sounds\]],
    spark = '',
}

-- A type with a media folder takes a file name, a spark its full path or atlas
---@param mediaType string
---@param fileName string
---@param displayName string|boolean true reuses the file name
---@param localeMask number?
local function RegisterLSMMedia(mediaType, fileName, displayName, localeMask)
    -- Expressway.TTF becomes Expressway
    local cleanFileName = fileName:gsub('%.%w-$', '')
    local fullFilePath = MEDIA_PATHS[mediaType] .. fileName

    -- Core.Media.Fonts.Expressway and the like hold the full path
    local pathKey = MEDIA_KEYS[mediaType]
    if pathKey then
        Core.Media[pathKey][cleanFileName] = fullFilePath
    end

    local nameKey = cleanFileName
    if type(displayName) == 'string' then
        nameKey = displayName
    end
    LSM:Register(mediaType, nameKey, fullFilePath, localeMask)
end

-- Fonts
RegisterLSMMedia('font', 'Expressway.TTF', true, WEST_AND_RU)
RegisterLSMMedia('font', 'ExpresswayMonoNum.ttf', true, WEST_AND_RU)
RegisterLSMMedia('font', 'Quazii.TTF', true, WEST_AND_RU)

-- Statusbars, stripes in the WA style
RegisterLSMMedia('statusbar', 'NorskenUI.blp', true)
RegisterLSMMedia('statusbar', 'Stripes.blp', true)
RegisterLSMMedia('statusbar', 'StripesThin.blp', true)
RegisterLSMMedia('statusbar', 'StripesThick.blp', true)

-- Sounds
RegisterLSMMedia('sound', 'Whisper.ogg', '|cffe51039NorskenWhisper|r')
RegisterLSMMedia('sound', 'Healccd.ogg', '|cffe51039NorskenHealerCC|r')

-- Sparks
RegisterLSMMedia('spark', SOLID, 'Solid')
RegisterLSMMedia('spark', [[Interface\CastingBar\UI-CastingBar-Spark]], 'Blizzard Spark')
RegisterLSMMedia('spark', 'Insanity-Spark', 'Blizzard Insanity Spark')
RegisterLSMMedia('spark', 'XPBarAnim-OrangeSpark', 'Blizzard XPBar Spark')
RegisterLSMMedia('spark', 'GarrMission_EncounterBar-Spark', 'Blizzard Garrison Mission Encounter Spark')
RegisterLSMMedia('spark', 'Legionfall_BarSpark', 'Blizzard Legionfall Spark')
RegisterLSMMedia('spark', 'honorsystem-bar-spark', 'Blizzard Honor System Spark')
RegisterLSMMedia('spark', 'bonusobjectives-bar-spark', 'Bonus Objectives Spark')

-- Font Preload --

do
    -- Applies a profile font that only resolved once its addon registered it
    local lastResolvedPath
    local function ReapplyIfFontChanged()
        if not lastResolvedPath then return end

        local path = Core:ResolveMediaPath('font', Core.GLOBAL_MEDIA)
        if path == lastResolvedPath then return end
        lastResolvedPath = path

        Core:DeferUntilUnrestricted(0, function()
            Core:SharedSettingsChanged(Core.Enum.Apply.Text)
            Core:RefreshFontStyles()
        end)
    end

    -- A font registered before login is in place when the addons first style
    local events = Core:EmbedEvents({})
    events:RegisterEvent('PLAYER_LOGIN', function()
        lastResolvedPath = Core:ResolveMediaPath('font', Core.GLOBAL_MEDIA)
    end)

    -- Off screen, the preload strings hang on it
    local preloadFrame = CreateFrame('Frame')
    preloadFrame:SetPoint('TOP', UIParent, 'BOTTOM', 0, -99999)
    preloadFrame:SetSize(200, 200)

    -- Each font file is preloaded once
    local preloadedFonts = {}
    local function PreloadFontAndCache(path)
        local fileID = GetFileID(path)
        if not fileID or preloadedFonts[fileID] then return end
        preloadedFonts[fileID] = true

        local preloadText = preloadFrame:CreateFontString()
        preloadText:SetAllPoints()
        if pcall(preloadText.SetFont, preloadText, path, 14) then
            pcall(preloadText.SetText, preloadText, 'fontCache')
        end
    end

    -- Preload every font registered so far
    local fonts = LSM:HashTable('font')
    for _, path in next, fonts do
        PreloadFontAndCache(path)
    end

    -- Preload fonts other addons add, as one may be the profile font finally resolving
    hooksecurefunc(LSM, 'Register', function(_, mediaType, _, path)
        if type(mediaType) ~= 'string' then return end

        if mediaType == 'font' and path then
            PreloadFontAndCache(path)
            ReapplyIfFontChanged()
        end
    end)
end

-- Media Utilities --

---An LSM media name or file path as a usable path, the type's fallback when it can't resolve
---@overload fun(self: NorskenCore, mediaType: 'font'|'statusbar', name: string?): string
---@overload fun(self: NorskenCore, mediaType: 'sound'|'border'|'background', name: string?): string?
---@param mediaType 'font'|'statusbar'|'sound'|'border'|'background'
---@param name string|nil LSM name or literal path
---@return string|nil path nil for an unknown sound, border or background
function Core:ResolveMediaPath(mediaType, name)
    if mediaType == 'font' and name == Core.GLOBAL_MEDIA then
        name = Core:GetSharedSettings().globalMedia.profileFont.FontFace
    end
    if name and name ~= '' then
        if LSM:IsValid(mediaType, name) then
            local path = LSM:Fetch(mediaType, name, true)
            if IsKnownFile(path) then
                return path
            end
        elseif IsKnownFile(name) then
            -- Already a file path
            return name
        end
    end
    return FALLBACK_PATHS[mediaType]
end

---A module's statusbar as a usable texture path
---@param moduleDB table?
---@param override string? per element texture name, wins outright when set
---@return string path
function Core:GetStatusbar(moduleDB, override)
    -- An element's own pick beats the global bar too, which is on by default
    if override then
        return self:ResolveMediaPath('statusbar', override)
    end

    local global = self:GetSharedSettings().globalMedia
    local name
    if global.Enabled then
        if moduleDB and moduleDB.UseGlobalBar == false then
            name = moduleDB.StatusBarTexture or 'NorskenUI'
        else
            name = global.profileBar.statusBar
        end
    else
        name = moduleDB and moduleDB.StatusBarTexture or 'NorskenUI'
    end
    return self:ResolveMediaPath('statusbar', name)
end

---A flat backdrop is nil, which a module off UseGlobalBar always keeps
---@param moduleDB table?
---@return string? path
function Core:GetBarBackground(moduleDB)
    if moduleDB and moduleDB.UseGlobalBar == false then return end
    local name = self:GetSharedSettings().globalMedia.profileBar.backgroundTexture
    return name and self:ResolveMediaPath('statusbar', name)
end

---@param moduleDB table?
---@param key? string the module's own color key, BorderColor by default
---@return number[] rgba
function Core:GetBorderColor(moduleDB, key)
    if moduleDB and moduleDB.UseGlobalBorder == false then
        return moduleDB[key or 'BorderColor']
    end
    return self:GetSharedSettings().globalMedia.profileBorder.BorderColor
end

---@param moduleDB table?
---@param key? string the module's own color key, BackdropColor by default
---@return number[] rgba
function Core:GetBackdropColor(moduleDB, key)
    if moduleDB and moduleDB.UseGlobalBackdrop == false then
        return moduleDB[key or 'BackdropColor']
    end
    return self:GetSharedSettings().globalMedia.profileBorder.BackdropColor
end

-- A spark name as a file path or atlas, the solid spark when it can't resolve
---@param name string? LSM spark name, literal path or atlas name
---@return string value
---@return number? width a table spark's own, as its file has no proportions we can read
local function ResolveSpark(name)
    if name and name ~= '' then
        if LSM:IsValid('spark', name) then
            local value = LSM:Fetch('spark', name, true)
            -- MouseMedia (Platynator) registers { file, width, mask, offset }, sized for its bars
            if type(value) == 'table' then
                return value.file, value.width
            elseif value then
                return value
            end
        elseif GetAtlasInfo(name) or IsKnownFile(name) then
            return name
        end
    end
    return FALLBACK_PATHS.spark
end

---A spark texture on a bar, clipped so it never hangs past the bar's ends
---@param bar Frame
---@return Texture
function Core:CreateSpark(bar)
    local clip = CreateFrame('Frame', nil, bar)
    clip:SetAllPoints()
    clip:SetClipsChildren(true)

    local spark = clip:CreateTexture(nil, 'OVERLAY')
    spark:SetBlendMode('ADD')
    spark:NCDisablePixelSnap()
    return spark
end

---Whether the game has this path or atlas name, a file ID can't be told
---@param art string
---@return boolean
function Core:IsArt(art)
    return tonumber(art) ~= nil or GetAtlasInfo(art) ~= nil or IsKnownFile(art)
end

---Put a file or atlas on a texture, whole and mirrored if asked
---@param texture Texture
---@param art string a file ID, path or atlas name
---@param mirror boolean?
---@return AtlasInfo? atlas its info when it is one
function Core:SetArt(texture, art, mirror)
    local atlas = GetAtlasInfo(art)
    if atlas then
        texture:SetAtlas(art)
    else
        texture:SetTexture(tonumber(art) or art)
    end
    -- After the art, as an atlas drawn here before leaves its crop
    texture:SetTexCoord(mirror and 1 or 0, mirror and 0 or 1, 0, 1)
    return atlas
end

---Put an icon or an atlas on a texture, cropped again by the caller when it says so
---An atlas sets a crop of its own and leaves it behind for the next icon
---@param texture Texture
---@param icon (number|string)? a string is an atlas name or a path
---@return boolean recrop
function Core:SetIconArt(texture, icon)
    local atlas = type(icon) == 'string' and GetAtlasInfo(icon) and icon or nil
    local recrop = atlas ~= nil or texture._atlas ~= nil
    texture._atlas = atlas
    if atlas then
        texture:SetAtlas(atlas)
    else
        texture:SetTexture(icon)
    end
    return recrop
end

---Draw a named spark white, sized from its art to ride a bar of barHeight
---@param texture Texture
---@param name string? LSM spark name, literal path or atlas name, Solid without one
---@param barHeight number? omit to keep the caller's size
---@param scale number?
---@param width number? the solid spark's, the only one without proportions of its own
function Core:DrawSpark(texture, name, barHeight, scale, width)
    local value, artWidth = ResolveSpark(name or 'Solid')
    local atlas = self:SetArt(texture, value)

    -- Desaturated so SetVertexColor can tint a colored atlas too
    texture:SetDesaturated(true)
    texture:SetVertexColor(1, 1, 1, 1)

    if not barHeight then return end

    -- Every texture but the solid one takes its width from its art so it can't be stretched
    local height = barHeight * (scale or 1)
    if value == SOLID then
        texture:NCSetSize(width or 2, (barHeight - 2) * (scale or 1))
    elseif atlas and atlas.height > 0 then
        texture:NCSetSize(height * (atlas.width / atlas.height), height)
    elseif artWidth then
        texture:NCSetSize(artWidth * (scale or 1), height)
    else
        texture:NCSetSize(height, height)
    end
end

---Set a spark texture, vertex color and size to suit the bar height and chosen texture
---@param texture Texture
---@param moduleDB table?
---@param barHeight number? height of the bar the spark rides on, omit to keep the caller's size
---@param override string? per element spark name, wins over the global texture but not its scale
function Core:SetSpark(texture, moduleDB, barHeight, override)
    local global = self:GetSharedSettings().globalMedia
    local globalSpark = global.Enabled and global.profileSpark

    -- Global or per module spark settings, an element's override wins outright
    local name, scale, color, width
    if globalSpark and not (moduleDB and moduleDB.UseGlobalSpark == false) then
        name, scale, color, width = globalSpark.sparkTexture, globalSpark.Scale, globalSpark.color, globalSpark.Width
    elseif moduleDB then
        name, scale, color, width = moduleDB.SparkTexture, moduleDB.SparkScale, moduleDB.SparkColor, moduleDB.SparkWidth
    end

    Core:DrawSpark(texture, override or name, barHeight, scale, width)
    if color then
        texture:SetVertexColor(color[1], color[2], color[3], color[4] or 1)
    end
end

---@param name string LSM sound name or literal path
---@param channel string?
function Core:PlaySafeSound(name, channel)
    local resolved = self:ResolveMediaPath('sound', name)
    if not resolved then return end

    PlaySoundFile(resolved, channel or Core.SOUND_CHANNELS[1])
end

---@class NorskenCore
---@field name string the addon's folder name, set by AceAddon
---@field GUI KajiGUIInstance
---@field Theme KajiTheme
---@field shortName string what follows Norsken in the addon's name, UI for NorskenUI
---@field Version string the TOC version, Development Version for a dev checkout
---@field Anchors NorskenCore.Anchors this addon's handle on the shared anchor system
---@field PreviewManager NorskenCore.PreviewManager
---@field launcherDB table? the minimap button's saved table, once RegisterLauncher ran
---@field compartmentEntry table? the addon's entry in the game's AddOn compartment
local Core = select(2, ...)
local L = Core.L

local AddonCompartmentFrame = AddonCompartmentFrame
local InCombatLockdown = InCombatLockdown
local setmetatable = setmetatable
local SlashCmdList = SlashCmdList
local GameTooltip = GameTooltip
local tDeleteItem = tDeleteItem
local strlower = string.lower
local format = string.format
local tostring = tostring
local LibStub = LibStub
local ipairs = ipairs
local select = select
local unpack = unpack
local pairs = pairs
local print = print
local _G = _G

local GetAddOnMetadata = C_AddOns.GetAddOnMetadata
local IsAddOnLoaded = C_AddOns.IsAddOnLoaded
local GetAddOnInfo = C_AddOns.GetAddOnInfo
local EnableAddOn = C_AddOns.EnableAddOn
local LoadAddOn = C_AddOns.LoadAddOn

local PROJECT_VERSION = '@project-version@'
local DEV_VERSION = 'Development Version'
local SHARED_OPTIONS = 'NorskenCore_Options'
local SHARED_ICONS = 'NorskenCore_Icons'

local LDBIcon = LibStub('LibDBIcon-1.0')

-- Setup --

---An addon object that reads Core through __index but keeps what it stores itself
---@param object table usually the addon's private table
---@param name string
---@param themeStore (fun(): table?)? the saved theme, none keeps Kaji's defaults
---@param themePreset (string|number[])? the default theme, a preset or an accent on Kaji's
---@param ... string AceAddon mixins
---@return table object
function Core:NewAddon(object, name, themeStore, themePreset, ...)
    -- AceAddon copies an existing metatable, so this one survives
    setmetatable(object, { __index = Core })

    -- AceAddon's own annotation misses the form that takes an object
    ---@diagnostic disable-next-line: type-mismatch
    LibStub('AceAddon-3.0'):NewAddon(object, name, ...)

    object.shortName = name:match('^Norsken(.+)$')
    object.MediaPath = 'Interface\\AddOns\\' .. name .. '\\Media\\'
    object.Version = GetAddOnMetadata(name, 'Version')
    if object.Version == PROJECT_VERSION then
        object.Version = DEV_VERSION
    end

    object.GUI = Core.Kaji:New(themeStore, function()
        return object:GetClassColor(object.MyClass)
    end, themePreset)
    object.Theme = object.GUI:GetTheme()
    object.Anchors = Core:NewAnchors(object)
    object.PreviewManager = Core:NewPreviewManager(object)
    return object
end

-- Identity --

---The addon's title as the TOC shows it, Norsken in the theme color and the rest grey
---@return string
function Core:GetTitle()
    return self.GUI:AccentText('Norsken') .. self:ColorText(self.shortName, self.Theme.textSecondary)
end

---@return string
function Core:GetVersionText()
    if self.Version == DEV_VERSION then
        return L['Development Version']
    end
    return self.Version
end

---@param msg string
function Core:Print(msg)
    print(self.GUI:AccentText('Norsken') .. self.shortName .. ':|r ' .. msg)
end

-- Options --

---@param addon table whose chat print says why it failed
---@param folder string
---@return boolean loaded
local function LoadFolder(addon, folder)
    if IsAddOnLoaded(folder) then return true end

    EnableAddOn(folder, Core.MyGUID)
    local loaded, failure = LoadAddOn(folder)
    if not loaded then
        addon:Print(folder .. ': ' .. (_G['ADDON_' .. tostring(failure)] or tostring(failure)))
        return false
    end
    return true
end

---Load one of the addon's own LoadOnDemand folders, saying why in chat when it can't
---@param folder string
---@return boolean loaded
function Core:LoadPart(folder)
    if IsAddOnLoaded(folder) then return true end

    local reason = select(5, GetAddOnInfo(folder))
    if reason == 'MISSING' then
        self:Print(format(L['%s is missing, reinstall %s.'], folder, self.name))
        return false
    end
    if not LoadFolder(self, folder) then return false end

    -- Folders from different releases mixed together break in odd ways, so say so up front
    -- Raw TOC values, since Version reads Development Version on a dev checkout
    local version = GetAddOnMetadata(folder, 'Version')
    local addonVersion = GetAddOnMetadata(self.name, 'Version')
    if version ~= addonVersion then
        self:Print(format(L['%s is version %s but %s is %s, update both.'], folder, tostring(version), self.name, tostring(addonVersion)))
    end
    return true
end

---Load the shared icon list and search, which adds IconSearch to the addon
---@return boolean loaded
function Core:LoadIconSearch()
    return LoadFolder(self, SHARED_ICONS)
end

---Open the settings window, on a page when given one
---@param pageId string?
---@param context KajiGUIPageTarget?
function Core:OpenOptions(pageId, context)
    -- Loading builds the whole window, which waits until combat is over
    if InCombatLockdown() and not self.OPTIONS_IN_COMBAT then
        self:Print(L['Options will open after combat ends.'])
        self:RunWhenSafe(function()
            self:OpenOptions(pageId, context)
        end)
        return
    end
    -- The TOC lists the shared parts as optional, which doesn't load a LoadOnDemand addon
    if not LoadFolder(self, SHARED_OPTIONS) or not self:LoadPart(self.name .. '_Options') then return end

    local window = self.PageWindows and self.PageWindows[pageId] or self.GUIFrame
    if not window:IsShown() then
        window:Show()
    end
    if pageId then
        window:ShowPage(pageId, context)
    end
end

function Core:ToggleOptions()
    local window = self.GUIFrame
    if window and window:IsShown() then
        window:Hide()
    else
        self:OpenOptions()
    end
end

---Wipe the saved window position and size and snap the open window back to its defaults
function Core:ResetGUIState()
    -- Rebuilt rather than nil'd, as AceDB only refills defaults on load
    self.db.global.GUIState = { frame = {} }
    if self.GUIFrame then
        self.GUIFrame:ResetPosition()
    end

    self:Print(L['GUI position and size reset to defaults.'])
end

-- Commands --

-- Shared slash words, anything else or nothing toggles the window
local COMMANDS = {
    anchors = function(addon)
        -- A box only addon moves its displays in its settings window
        if addon.Anchors.boxOnly then
            addon:ToggleOptions()
        else
            addon.Anchors:Toggle()
        end
    end,
    reset = function(addon) addon:ResetGUIState() end,
}

---The addon's slash commands with the shared words, plus any of its own
---@param slashes string[] e.g. { '/nui', '/norskenui' }
---@param own table<string, fun(addon: table)>? extra words, lowercase
function Core:RegisterCommands(slashes, own)
    local addon = self
    local key = self.name:upper()
    self.slashCommand = slashes[1]
    for index, slash in ipairs(slashes) do
        _G['SLASH_' .. key .. index] = slash
    end

    SlashCmdList[key] = function(input)
        local command = strlower(input)
        local handler = (own and own[command]) or COMMANDS[command]
        if handler then
            handler(addon)
        else
            addon:ToggleOptions()
        end
    end
end

---The addon's section in the game's Keybindings list, titled as the addon list titles it
---Its Bindings.xml names the section with category="BINDING_HEADER_<ADDON NAME>"
---@param labels table<string, string> binding name -> the locale key of what the list calls it
function Core:RegisterBindings(labels)
    -- The list reads these on our ADDON_LOADED, which can come before the language is set
    _G['BINDING_HEADER_' .. self.name:upper()] = GetAddOnMetadata(self.name, 'Title')
    local function Name()
        for name, key in pairs(labels) do
            _G['BINDING_NAME_' .. name] = L[key]
        end
    end
    Name()
    self:OnLanguageSet(Name)
end

-- Launcher --

---Minimap button, broker launcher and AddOn compartment entry
---Called again with a new table, as on a profile switch, the button moves onto it
---@param db table where the button keeps its position and both their hidden state
function Core:RegisterLauncher(db)
    if self.launcherDB then
        self.launcherDB = db
        self:UpdateLauncher()
        return
    end

    self.launcherDB = db

    local addon = self
    local accent = self.Theme.accent
    ---@param button string
    local function OnClick(button)
        if button == 'LeftButton' then
            addon:ToggleOptions()
        elseif button == 'RightButton' and not addon.Anchors.boxOnly then
            addon.Anchors:Toggle()
        elseif button == 'MiddleButton' then
            addon:ResetGUIState()
        end
    end

    ---@type LibDataBroker.QuickLauncher
    local data = {
        type = 'launcher',
        text = self.name,
        icon = Core.Media.LogoBG,
        iconR = accent[1],
        iconG = accent[2],
        iconB = accent[3],
        OnClick = function(_, button) OnClick(button) end,
        OnTooltipShow = function(tooltip)
            local r, g, b = unpack(addon.Theme.textSecondary)
            tooltip:AddLine(addon:GetTitle())
            tooltip:AddLine(L['Left-Click to open options'], r, g, b)
            if not addon.Anchors.boxOnly then
                tooltip:AddLine(L['Right-Click to toggle anchors'], r, g, b)
            end
            tooltip:AddLine(L['Middle-Click to reset the options window position'], r, g, b)
        end,
    }
    local launcher = LibStub('LibDataBroker-1.1'):NewDataObject(self.name, data)
    ---@cast db LibDBIcon.button.DB
    LDBIcon:Register(self.name, launcher, db)

    -- Each field set recolors the button
    self.GUI.RegisterCallback(launcher, 'ThemeChanged', function(_, theme)
        launcher.iconR, launcher.iconG, launcher.iconB = theme.accent[1], theme.accent[2], theme.accent[3]
    end)

    -- Not the TOC's AddonCompartmentFunc, the game never takes that one back out
    self.compartmentEntry = {
        text = GetAddOnMetadata(self.name, 'Title'),
        icon = GetAddOnMetadata(self.name, 'IconTexture'),
        func = function(_, input) OnClick(input.buttonName) end,
        funcOnEnter = function(entry)
            GameTooltip:SetOwner(entry, 'ANCHOR_LEFT')
            data.OnTooltipShow(GameTooltip)
            GameTooltip:Show()
        end,
        funcOnLeave = function() GameTooltip:Hide() end,
    }
    self:UpdateLauncher()
end

---Shows or hides the minimap button and the compartment entry as their saved table says
function Core:UpdateLauncher()
    LDBIcon:Refresh(self.name, self.launcherDB)

    local entries = AddonCompartmentFrame.registeredAddons
    tDeleteItem(entries, self.compartmentEntry)
    if not self.launcherDB.hideCompartment then
        entries[#entries + 1] = self.compartmentEntry
    end
    AddonCompartmentFrame:UpdateDisplay()
end

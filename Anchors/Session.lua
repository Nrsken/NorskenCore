---@class NorskenCore
local Core = select(2, ...)
---@class NorskenCore.Anchors
local Anchors = Core.Anchors
local Pixel = Core.Pixel
local L = Core.L
local LAYOUT_SETTLE_DELAY = Anchors._LAYOUT_SETTLE_DELAY
local BuildGridLines = Anchors._BuildGridLines
local StackOverlays = Anchors._StackOverlays
local FadeOverlays = Anchors._FadeOverlays
local overlayHost = Anchors._overlayHost
local CancelDrag = Anchors._CancelDrag
local CreateGrid = Anchors._CreateGrid
local GetTables = Anchors._GetTables
local HideGrid = Anchors._HideGrid
local ShowGrid = Anchors._ShowGrid
local addons = Anchors._addons
local InView = Anchors._InView

--[[
Opening and closing anchors mode and the box, the keys and combat while it's open
]]

local GetCurrentKeyBoardFocus = GetCurrentKeyBoardFocus
local IsControlKeyDown = IsControlKeyDown
local IsAltKeyDown = IsAltKeyDown
local CreateFrame = CreateFrame
local UIParent = UIParent
local floor = math.floor
local ipairs = ipairs
local rawget = rawget
local pairs = pairs

local After = C_Timer.After

-- Session handlers --

-- Above the popup, whose offset boxes take the keyboard
local keyHandler = CreateFrame('Frame', 'NRSKNUI_AnchorsKeys', UIParent)
keyHandler:SetFrameStrata('TOOLTIP')
keyHandler:SetFrameLevel(10000)
keyHandler:Hide()
keyHandler:EnableKeyboard(true)
keyHandler:SetPropagateKeyboardInput(true)

local NUDGE_KEYS = {
    LEFT = { -1, 0 },
    RIGHT = { 1, 0 },
    UP = { 0, 1 },
    DOWN = { 0, -1 },
}

keyHandler:SetScript('OnKeyDown', function(self, key)
    -- Typing in an offset box owns the keyboard, arrows move its cursor there
    if GetCurrentKeyBoardFocus() then
        self:SetPropagateKeyboardInput(true)
        return
    end

    -- The box's window closes on it
    if key == 'ESCAPE' and Anchors.boxKey then
        self:SetPropagateKeyboardInput(true)
        return
    elseif key == 'ESCAPE' then
        self:SetPropagateKeyboardInput(false)
        if Anchors.pointsOpen and Anchors.selectedKey then
            Anchors.pointsOpen = false
            Anchors:UpdatePopup()
        elseif Anchors.selectedKey then
            Anchors:Select(nil)
        else
            Anchors:Exit()
        end
        return
    end

    local delta = NUDGE_KEYS[key]
    local entry = delta and Anchors.selectedKey and Anchors.registry[Anchors.selectedKey]
    local settings = Core:GetAnchorsSettings()
    -- Off, they stay movement keys
    local allowed = Anchors.boxKey and settings.BoxArrowKeys or not Anchors.boxKey and settings.ArrowKeys
    -- Left and right stay movement keys on one placed across by something else
    if entry and not entry.locked and allowed and not (entry.fixedX and delta[1] ~= 0) then
        self:SetPropagateKeyboardInput(false)
        local step = IsControlKeyDown() and 10 or 1
        if IsAltKeyDown() then
            step = floor(Anchors._gridStep / Pixel.GetMult() + 0.5)
        end
        Anchors:Nudge(delta[1] * step, delta[2] * step)
        return
    end

    self:SetPropagateKeyboardInput(true)
end)

local events = Core:EmbedEvents({})

-- Holding Shift fades the boxes, the look reads the key itself
local function OnModifierChanged()
    if not Anchors.isActive then return end
    Anchors:RefreshOverlayStates()
end

---@param inCombat boolean
local function OnCombatChanged(_, inCombat)
    if not Anchors.isActive or not inCombat then return end

    -- The box goes with its window, which says so itself
    if not Anchors.boxKey then
        Anchors._activeAddon:Print(L['Anchors closed due to entering combat.'])
    end
    Anchors:Exit()
end

-- Lifecycle --

-- Boxes outlive a session, so ones from another view are put away
local function PlaceOverlays()
    for key, entry in pairs(Anchors.registry) do
        if InView(entry) then
            Anchors:CreateOverlay(key)
        elseif Anchors.overlays[key] then
            Anchors.overlays[key]:Hide()
        end
    end
    StackOverlays()
end

-- What anchors mode and the box both open with
---@param addon table
---@param strata FrameStrata where the boxes draw
local function Open(addon, strata)
    Anchors.isActive = true
    Anchors.pointsOpen = false
    Anchors._activeAddon, Anchors._theme = addon, addon.Theme
    overlayHost:SetFrameStrata(strata)

    -- Built even when hidden, as the screen centre a drag snaps to comes from it
    if Core:GetAnchorsSettings().Grid then
        ShowGrid()
    else
        CreateGrid()
        BuildGridLines()
    end
    FadeOverlays(1)

    keyHandler:Show()
    keyHandler:SetPropagateKeyboardInput(true)
    events:RegisterMessage('NRSKNUI_COMBAT_CHANGED', OnCombatChanged)
    events:RegisterEvent('MODIFIER_STATE_CHANGED', OnModifierChanged)
end

---@param aceModule? table only this module's anchors, every one without it
function Anchors:Enter(aceModule)
    if Anchors.isActive and not Anchors.boxKey then return end
    if Core:InCombat() then
        self.addon:Print(L['Cannot open Anchors during combat.'])
        return
    end

    -- A box goes with the window it belongs to, which is put away below
    Anchors:Exit()
    Anchors.onlyModule = aceModule
    -- Under the panel, whose dropdown lists open at FULLSCREEN_DIALOG
    Open(self.addon, 'FULLSCREEN')

    -- Every settings window steps aside, Exit brings back the ones that were open
    Anchors.suspended = {}
    for _, window in ipairs(Core.Kaji.windows) do
        if window:Suspend() then
            Anchors.suspended[#Anchors.suspended + 1] = window
        end
    end

    -- Only the active addon previews, even with another addon's window put away behind it
    for _, addon in ipairs(addons) do
        addon.PreviewManager:SetHidden(addon ~= Anchors._activeAddon)
    end
    Anchors._activeAddon.PreviewManager:SetAnchorsActive(true, Anchors.onlyModule)
    PlaceOverlays()

    -- What Undo All goes back to, raw so a field a wildcard default serves stays unset
    Anchors.snapshot = {}
    for key, entry in pairs(Anchors.registry) do
        local posTable, db = GetTables(entry)
        local target = entry.addon == Anchors._activeAddon and (posTable or db)
        if target then
            local saved = {}
            for index, field in ipairs(entry.fields) do
                saved[index] = rawget(target, field)
            end
            Anchors.snapshot[key] = saved
        end
    end

    Anchors.selectedKey = nil
    Anchors.hoverKey = nil
    Anchors:RefreshOverlayStates()
    Anchors:UpdateMarkers()

    local ribbon = Anchors:CreatePanel()
    Anchors:CreatePopup()
    Anchors:UpdatePopup()
    -- Account-wide, the box's grid toggle may have changed it
    local settings = Core:GetAnchorsSettings()
    ribbon.show:SetValue(settings.Show[Anchors._activeAddon.shortName])
    ribbon.grid:SetValue(settings.Grid)
    ribbon.snap:SetValue(settings.Snap)
    Anchors:UpdateUndoAll()
    ribbon.fader(1)
    Anchors:UpdateHelp()

    -- Overlays and panels outlive a session, the theme may have changed since
    Anchors:RefreshTheme()
    After(LAYOUT_SETTLE_DELAY, function()
        Anchors:OnExternalPositionChange()
    end)
    Core.Ace:SendMessage('NRSKNUI_ANCHORS_CHANGED')
end

---Box mode, the display picked in an addon's window gets a box without the panels
---@param key string? nil takes it away
function Anchors:SetBox(key)
    if Anchors.isActive and not Anchors.boxKey then return end

    local entry = key and Anchors.registry[key]
    -- One on a real nameplate can't be measured, so it gets none
    local boxed = entry and entry.addon == self.addon and not (entry.frame and Core:IsUnmeasurable(entry.frame))
    if not boxed or Core:InCombat() then
        Anchors:Exit()
        return
    end

    if not Anchors.isActive then
        -- Under the window, which is DIALOG
        Open(self.addon, 'HIGH')
        Anchors.hoverKey = nil
        Anchors.boxKey = key
        PlaceOverlays()
        self:RefreshTheme()
    elseif key ~= Anchors.boxKey then
        Anchors.boxKey = key
        PlaceOverlays()
    end
    self:Select(key)
    self:OnExternalPositionChange()
end

function Anchors:Exit()
    if not Anchors.isActive then return end
    Anchors.isActive = false

    CancelDrag()

    self:Select(nil)
    -- A box never opens one, the menu up is the window's own
    if not Anchors.boxKey then
        Anchors._activeAddon.GUI:CloseContextMenu()
    end
    HideGrid()
    -- Pinned where they are, as what they track can hide or move while they fade
    for _, overlay in pairs(Anchors.overlays) do
        if overlay:IsShown() then
            local left, bottom, width, height = Core:GetSafeRect(overlay)
            overlay:ClearAllPoints()
            if left and bottom and width and height then
                overlay:SetPoint('BOTTOMLEFT', UIParent, 'BOTTOMLEFT', left, bottom)
                overlay:SetSize(width, height)
            else
                overlay:Hide()
            end
        end
    end
    FadeOverlays(0)
    keyHandler:Hide()
    events:UnregisterAllEvents()
    events:UnregisterAllMessages()

    local boxed = Anchors.boxKey ~= nil
    Anchors.boxKey = nil
    if boxed then return end

    Anchors.onlyModule = nil
    Anchors._activeAddon.PreviewManager:SetAnchorsActive(false)
    for _, addon in ipairs(addons) do
        addon.PreviewManager:SetHidden(false)
    end

    Anchors._HidePanel()
    Anchors._HidePopup()
    for _, window in ipairs(Anchors.suspended) do
        window:Resume()
    end
    Anchors.suspended = nil
    Core.Ace:SendMessage('NRSKNUI_ANCHORS_CHANGED')
end

---A window opened while positioning ends it, the suspended windows come back with it
function Anchors:BeforeWindowShow()
    if Anchors.isActive and not Anchors.boxKey then
        Anchors:Exit()
    end
end

---Open this addon's anchors or close them
function Anchors:Toggle()
    if Anchors.isActive and not Anchors.boxKey then
        self:Exit()
    else
        self:Enter()
    end
end

---Whether this addon's anchors are the ones showing
---@return boolean
function Anchors:IsActive()
    return Anchors.isActive and self.addon == Anchors._activeAddon
end

---The grid on or off, for anchors mode and the box alike
---@param shown boolean
function Anchors:SetGrid(shown)
    Core:GetAnchorsSettings().Grid = shown
    if not Anchors.isActive then return end

    if shown then
        ShowGrid()
    else
        HideGrid()
    end
end

---A PositionCard edited a position, so the boxes and the popup follow its sliders
function Anchors:OnExternalPositionChange()
    if not Anchors.isActive then return end

    for key, entry in pairs(Anchors.registry) do
        if InView(entry) then
            self:UpdateOverlay(key)
        end
    end
    StackOverlays()
    self:UpdatePopup()
end

---Re-themes live overlays and the panel after a theme change
function Anchors:RefreshTheme()
    if not Anchors.isActive then return end

    -- The fill and border animate to the new colors with the state
    self:RefreshOverlayStates()
end

-- Exports --

Anchors._PlaceOverlays = PlaceOverlays

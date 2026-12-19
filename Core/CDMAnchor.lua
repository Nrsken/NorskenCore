---@class NorskenCore
local Core = select(2, ...)
local CenterOffset = Core.Pixel.CenterOffset
local GetMult = Core.Pixel.GetMult

--[[
# CDM anchor

NorskenCDMAnchor spans the cooldown rows unit frames hang off, so any unit frame addon can anchor the player and target
to it by name. NorskenAuras role groups come first, then a cooldown manager addon, then Blizzard's viewers

## Example

NRSKNUI:SetCDMAnchorProvider(function() return primary, secondary, minWidth end)
]]

local setmetatable = setmetatable
local CreateFrame = CreateFrame
local format = string.format
local strsplit = strsplit
local UIParent = UIParent
local ceil = math.ceil
local ipairs = ipairs
local max = math.max
local pairs = pairs
local nop = nop
local _G = _G

local IsAddOnLoaded = C_AddOns.IsAddOnLoaded
local After = C_Timer.After

Core.CDM_ANCHOR = 'NorskenCDMAnchor'
Core.OLD_CDM_ANCHOR = 'NRSKNUF_CDMAnchor' -- Old anchor name

---Cooldown managers drawing Blizzard's own viewer icons, so the viewers must stay visible
Core.VIEWER_SKIN_ADDONS = {
    'SkironCooldownManager',
    'EllesmereUICooldownManager',
}

local CDM_ADDONS = {
    -- Skiron Cooldown Manager by Permok
    {
        key = 'SkironCooldownManager',
        primary = 'SCM_GroupAnchor_1',
        secondary = 'SCM_GroupAnchor_2',
    },
    -- Coolinator by Plusmouse
    {
        key = 'Coolinator',
        primary = 'CoolinatorPrimaryGroupAnchor',
    },
}

local BLIZZARD_CDM = {
    primary = 'EssentialCooldownViewer',
    secondary = 'UtilityCooldownViewer',
}

local events = Core:EmbedEvents({})
local hooked = setmetatable({}, { __mode = 'k' })
local provider ---@type (fun(): Frame?, Frame?, number?)?

local anchor = CreateFrame('Frame', Core.CDM_ANCHOR, UIParent)
anchor:NCSetSize(1, 1)
anchor:SetPoint('CENTER')

local function Schedule()
    anchor:NCScheduleUpdate()
end

---@param frame Frame?
local function Hook(frame)
    if not frame or hooked[frame] then return end
    hooked[frame] = true

    frame:HookScript('OnSizeChanged', Schedule)
    frame:HookScript('OnShow', Schedule)
    frame:HookScript('OnHide', Schedule)
end

-- The rows of the first cooldown manager addon loaded, Blizzard's viewers without one
local function CooldownFrames()
    for _, addon in ipairs(CDM_ADDONS) do
        if IsAddOnLoaded(addon.key) then
            return _G[addon.primary], _G[addon.secondary]
        end
    end

    return _G[BLIZZARD_CDM.primary], _G[BLIZZARD_CDM.secondary]
end

-- Anchored to the row itself, which puts the anchor in its protected anchor family
---@param primary Frame
---@param secondary Frame?
local function PlaceOnFrames(primary, secondary)
    if not Core:SafeValue(primary:IsShown()) then return end

    local width = Core:SafeValue(primary:GetWidth())
    local height = Core:SafeValue(primary:GetHeight())
    if not width or not height then return end

    if secondary and Core:SafeValue(secondary:IsShown()) then
        width = max(width, Core:SafeValue(secondary:GetWidth()) or 0)
    end

    anchor:NCSetSize(width, height)
    anchor:ClearAllPoints()
    anchor:NCSetGridPoint('CENTER', primary, 'CENTER', 0, 0)
end

-- A copied rect, under secure unit frames our groups' Show and Hide would turn protected
-- While a group is hidden the rect it last had stays, kept per character for a reload
---@param primary Frame
---@param secondary Frame?
---@param minWidth number
local function PlaceOnGroups(primary, secondary, minWidth)
    local saved = Core:GetCharacterSettings()
    local left, bottom = primary:GetLeft(), primary:GetBottom()
    local width = Core:SafeValue(primary:GetWidth())
    local height = Core:SafeValue(primary:GetHeight())
    if left and width and height then
        local scale = primary:GetEffectiveScale() / UIParent:GetEffectiveScale()
        left, bottom = left * scale, bottom * scale
    else
        left = nil
    end

    -- From the primary's edges, as a copied centre on a half pixel rounds that half twice
    -- Even wide on the whole pixel its offset names, so even groups on it never round either way
    local shown = primary:IsShown() and (not secondary or secondary:IsShown())
    if left then
        local secondaryWidth = shown and secondary and Core:SafeValue(secondary:GetWidth()) or 0
        local mult = GetMult()
        local half = ceil(max(width, secondaryWidth, minWidth) / 2 / mult - 0.001) * mult
        left, width = left + CenterOffset(width, 0) - half, half * 2
        if shown then
            saved.CDMAnchor = { left = left, bottom = bottom, width = width, height = height }
        end
    end

    -- Never seen shown on this character, so it waits at the minimum width
    local rect = saved.CDMAnchor
    if rect and rect.left then
        left, bottom, width, height = rect.left, rect.bottom, rect.width, rect.height
    elseif not left then
        return
    end

    anchor:NCSetSize(width, height)
    anchor:ClearAllPoints()
    anchor:NCSetGridPoint('BOTTOMLEFT', UIParent, 'BOTTOMLEFT', left, bottom)
end

local function Update()
    local primary, secondary, minWidth
    if provider then
        primary, secondary, minWidth = provider()
    end
    if primary then
        Hook(primary)
        Hook(secondary)
        PlaceOnGroups(primary, secondary, minWidth or 0)
        return
    end

    primary, secondary = CooldownFrames()
    if not primary then return end

    Hook(primary)
    Hook(secondary)
    PlaceOnFrames(primary, secondary)
end

anchor:NCSetScheduledUpdate(function()
    Core:RunWhenSafe(Update)
end)

---@param event string
local function OnLayoutEvent(event)
    -- A reload in combat locks the anchor right after this, before a scheduled update would run
    if event == 'PLAYER_ENTERING_WORLD' then
        Core:RunWhenSafe(Update)
    end
    Schedule()
    After(0.5, Schedule)
end

events:RegisterEvent('PLAYER_ENTERING_WORLD', OnLayoutEvent)
events:RegisterEvent('ACTIVE_PLAYER_SPECIALIZATION_CHANGED', OnLayoutEvent)
events:RegisterEvent('TRAIT_CONFIG_UPDATED', OnLayoutEvent)
events:RegisterEvent('EDIT_MODE_LAYOUTS_UPDATED', OnLayoutEvent)
events:RegisterMessage('NRSKNUI_CDM_LAYOUT_CHANGED', Schedule)

---An addon's own groups for the anchor, ahead of every other source, nil takes them back
---@param fn? fun(): Frame?, Frame?, number? primary, secondary and the narrowest width
function Core:SetCDMAnchorProvider(fn)
    provider = fn
    Schedule()
end

-- EllesmereUI --

local function GetAnchor()
    return anchor
end

local function GetAnchorSize()
    return anchor:GetSize()
end

local function IsPlacedByUs()
    return true
end

-- EUI's unlock mode can link its frames to the anchor
-- Its mover can't be locked, so a drag or a restore puts it back where we place it
events:RegisterEvent('PLAYER_LOGIN', function()
    if not IsAddOnLoaded('EllesmereUI') then return end

    local EllesmereUI = _G.EllesmereUI
    EllesmereUI:RegisterUnlockElements({
        EllesmereUI.MakeUnlockElement({
            key = Core.CDM_ANCHOR,
            label = Core.CDM_ANCHOR,
            group = 'Norsken',
            order = 0,
            getFrame = GetAnchor,
            getSize = GetAnchorSize,
            savePos = Schedule,
            loadPos = nop,
            clearPos = nop,
            applyPos = Schedule,
            isPositionHeld = IsPlacedByUs,
            noInitHook = true,
            noAnchorTo = true,
            noResize = true,
        }),
    })
end)

-- ElvUI --

-- Its movers keep their spot as 'point,frameName,relativePoint,x,y' in each ElvUI profile
local elvEvents = Core:EmbedEvents({})

---@param saved string?
---@return boolean
local function IsOnAnchor(saved)
    if not saved then return false end

    local _, relativeTo = strsplit(',', saved)
    return relativeTo == Core.CDM_ANCHOR
end

---Place every ElvUI mover hung off the anchor, out of combat only as their unit frames anchor to them
function Core:ApplyElvUIAnchors()
    local E = _G.ElvUI[1]
    local profile = E.data:GetCurrentProfile()
    -- ElvUI makes the table when the first mover is dragged
    if not E.db.movers then
        E.db.movers = {}
    end
    local movers = E.db.movers

    for name, entry in pairs(Core:GetCDMAnchorSettings().ElvUI) do
        if entry.Replaced[profile] == nil then
            local current = movers[name]
            entry.Replaced[profile] = current and not IsOnAnchor(current) and current or false
        end
        movers[name] = format('%s,%s,%s,%s,%s', entry.AnchorFrom, Core.CDM_ANCHOR, entry.AnchorTo, entry.XOffset, entry.YOffset)
        E:SetMoverPoints(name)
    end
end

---@param event string
local function OnElvUIProfile(event)
    -- A reset profile holds ElvUI's own spots again, so what we kept for it is stale
    if event == 'OnProfileReset' then
        local profile = _G.ElvUI[1].data:GetCurrentProfile()
        for _, entry in pairs(Core:GetCDMAnchorSettings().ElvUI) do
            entry.Replaced[profile] = nil
        end
    end

    Core:RunWhenSafe(Core.ApplyElvUIAnchors)
end

-- ElvUI builds its movers and profiles as it enables on login
elvEvents:RegisterEvent('PLAYER_ENTERING_WORLD', function()
    elvEvents:UnregisterEvent('PLAYER_ENTERING_WORLD')
    if not IsAddOnLoaded('ElvUI') then return end

    local data = _G.ElvUI[1].data
    data.RegisterCallback(elvEvents, 'OnProfileChanged', OnElvUIProfile)
    data.RegisterCallback(elvEvents, 'OnProfileCopied', OnElvUIProfile)
    data.RegisterCallback(elvEvents, 'OnProfileReset', OnElvUIProfile)
    Core:RunWhenSafe(Core.ApplyElvUIAnchors)
end)

---Hang an ElvUI mover off the anchor
---@param name string the mover's key in ElvUI's CreatedMovers
function Core:AddElvUIAnchor(name)
    Core:GetCDMAnchorSettings().ElvUI[name] = {
        AnchorFrom = 'CENTER',
        AnchorTo = 'CENTER',
        XOffset = 0,
        YOffset = 0,
        Replaced = {},
    }
    Core:RunWhenSafe(Core.ApplyElvUIAnchors)
end

---Put an ElvUI mover back where it was in every ElvUI profile it was hung off the anchor in
---@param name string
function Core:RemoveElvUIAnchor(name)
    local entries = Core:GetCDMAnchorSettings().ElvUI
    local entry = entries[name]
    entries[name] = nil

    local E = _G.ElvUI[1]
    for profile, replaced in pairs(entry.Replaced) do
        local saved = E.data.profiles[profile]
        local movers = saved and saved.movers
        if movers and IsOnAnchor(movers[name]) then
            movers[name] = replaced or nil
        end
    end

    Core:RunWhenSafe(function()
        E:SetMoverPoints(name)
    end)
end

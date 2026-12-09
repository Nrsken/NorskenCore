---@class NorskenCore
local Core = select(2, ...)

--[[
# CDM anchor

NorskenCDMAnchor spans the cooldown rows unit frames hang off, so any unit frame addon can anchor the player and target
to it by name. NorskenAuras role groups come first, then a cooldown manager addon, then Blizzard's viewers

## Example

NRSKNUI:SetCDMAnchorProvider(function() return primary, secondary, minWidth end)
]]

local setmetatable = setmetatable
local CreateFrame = CreateFrame
local UIParent = UIParent
local ipairs = ipairs
local max = math.max
local _G = _G

local IsAddOnLoaded = C_AddOns.IsAddOnLoaded
local After = C_Timer.After

Core.CDM_ANCHOR = 'NorskenCDMAnchor'
Core.OLD_CDM_ANCHOR = 'NRSKNUF_CDMAnchor' -- NorskenUI's name for it until 2026-12, still in old saves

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
    local x, y = primary:GetCenter()
    local width = Core:SafeValue(primary:GetWidth())
    local height = Core:SafeValue(primary:GetHeight())
    if x and width and height then
        local scale = primary:GetEffectiveScale() / UIParent:GetEffectiveScale()
        x, y = x * scale, y * scale
    else
        x = nil
    end

    local shown = primary:IsShown() and (not secondary or secondary:IsShown())
    if shown and x then
        local secondaryWidth = secondary and Core:SafeValue(secondary:GetWidth()) or 0
        saved.CDMAnchor = { x = x, y = y, width = max(width, secondaryWidth, minWidth), height = height }
    end

    local rect = saved.CDMAnchor
    if rect then
        x, y, width, height = rect.x, rect.y, rect.width, rect.height
    elseif x then
        -- Never seen shown on this character, so where it waits at the minimum width
        width = max(width, minWidth)
    else
        return
    end

    anchor:NCSetSize(width, height)
    anchor:ClearAllPoints()
    anchor:NCSetGridPoint('CENTER', UIParent, 'BOTTOMLEFT', x, y)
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

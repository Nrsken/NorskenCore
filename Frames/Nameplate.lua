---@class NorskenCore
local Core = select(2, ...)
local L = Core.L

--[[
# Nameplate anchors

One frame per unit that sits on that unit's nameplate, so what hangs off it follows without being placed again

## Example

frame:NCApplyPosition({ anchorFrameType = 'NAMEPLATE', AnchorUnit = 'target', Position = position })
]]

local CreateFrame = CreateFrame
local UnitExists = UnitExists
local UIParent = UIParent
local ipairs = ipairs
local pairs = pairs
local next = next

local GetNamePlateForUnit = C_NamePlate.GetNamePlateForUnit
local GetNamePlateSize = C_NamePlate.GetNamePlateSize

local UNITS = { 'target', 'focus' }
local EVENTS = { 'PLAYER_TARGET_CHANGED', 'PLAYER_FOCUS_CHANGED', 'NAME_PLATE_UNIT_ADDED' }

---@class NorskenCore.NameplateAnchor : Frame
---@field standIn Frame a made up nameplate for the options
---@field plate Frame? the nameplate it's on

local anchors = {} ---@type table<string, NorskenCore.NameplateAnchor>
local events = Core:EmbedEvents({})
local standsIn = false
local listening = false

-- Stand-in --

local STANDIN_BAR_HEIGHT = 26
local STANDIN_TEXT_INSET = 4
local STANDIN_TEXT_SIZE = 11

-- From the middle of the screen, apart so both can show
local STANDIN_X_OFFSET = 400
local STANDIN_Y_OFFSET = { target = -60, focus = 180 }

---@param anchor NorskenCore.NameplateAnchor
---@param unit string
---@return Frame
local function CreateStandIn(anchor, unit)
    local bar = CreateFrame('Frame', nil, anchor)
    bar:SetFrameStrata('LOW')
    bar:NCSetHeight(STANDIN_BAR_HEIGHT)
    bar:NCSetPoint('LEFT')
    bar:NCSetPoint('RIGHT')
    bar:NCCreateBackdrop()
    bar:NCAddBorders()
    bar:SetBackgroundColor(0.45, 0.06, 0.06, 1)
    bar:SetBorderColor(0, 0, 0, 1)

    local name = bar:CreateFontString(nil, 'OVERLAY')
    name:SetFontStyle(nil, STANDIN_TEXT_SIZE, 'OUTLINE')
    name:NCSetPoint('LEFT', STANDIN_TEXT_INSET, 0)
    name:SetText(unit == 'target' and L['Target Nameplate'] or L['Focus Nameplate'])

    local percent = bar:CreateFontString(nil, 'OVERLAY')
    percent:SetFontStyle(nil, STANDIN_TEXT_SIZE, 'OUTLINE')
    percent:NCSetPoint('RIGHT', -STANDIN_TEXT_INSET, 0)
    percent:SetText('100%')
    return bar
end

-- Following --

---@param unit string
---@param anchor NorskenCore.NameplateAnchor
---@param plate Frame?
local function MoveAnchor(unit, anchor, plate)
    if plate then
        anchor:SetParent(plate)
        anchor:ClearAllPoints()
        anchor:SetAllPoints(plate)
    else
        anchor:SetParent(UIParent)
        anchor:ClearAllPoints()
        anchor:NCSetSize(GetNamePlateSize())
        anchor:NCSetGridPoint('CENTER', UIParent, 'CENTER', STANDIN_X_OFFSET, STANDIN_Y_OFFSET[unit])
    end
    anchor.plate = plate
end

---@param unit string
---@param plate Frame?
local function UpdateAnchor(unit, plate)
    local anchor = anchors[unit]
    if plate ~= anchor.plate then
        MoveAnchor(unit, anchor, plate)
        -- The settings window can only put its box on a stand-in
        if standsIn then
            Core.Ace:SendMessage('NRSKNUI_NAMEPLATE_ANCHOR_MOVED')
        end
    end
    anchor.standIn:SetShown(standsIn and not plate)
    anchor:SetShown(plate ~= nil or standsIn)
end

---@param unit string
---@return Frame?
local function GetPlate(unit)
    return UnitExists(unit) and GetNamePlateForUnit(unit) or nil
end

local function FollowUnits()
    for unit in pairs(anchors) do
        UpdateAnchor(unit, GetPlate(unit))
    end
end

-- Its unit still has the nameplate during this event
---@param unitToken string
local function OnPlateRemoved(_, unitToken)
    local plate = GetNamePlateForUnit(unitToken)
    for unit, anchor in pairs(anchors) do
        if plate and anchor.plate == plate then
            UpdateAnchor(unit, nil)
        end
    end
end

---Follow the units again or stop once nothing hangs off them, for after a frame left one
function Core:UpdateNameplateAnchors()
    if next(anchors) == nil then return end

    local used = false
    for _, anchor in pairs(anchors) do
        -- The stand-in is always there
        used = used or anchor:GetNumChildren() > 1
    end
    if used ~= listening then
        listening = used
        if used then
            for _, event in ipairs(EVENTS) do
                events:RegisterEvent(event, FollowUnits)
            end
            events:RegisterEvent('NAME_PLATE_UNIT_REMOVED', OnPlateRemoved)
        else
            events:UnregisterAllEvents()
        end
    end

    for unit, anchor in pairs(anchors) do
        if anchor:GetNumChildren() > 1 then
            UpdateAnchor(unit, GetPlate(unit))
        else
            anchor:Hide()
        end
    end
end

---The frame that sits on a unit's nameplate, hidden while the unit has none
---@param unit string one of Core.NAMEPLATE_UNITS
---@return NorskenCore.NameplateAnchor
function Core:GetNameplateAnchor(unit)
    local anchor = anchors[unit]
    if not anchor then
        -- A plain frame until its stand-in is on it
        anchor = CreateFrame('Frame', nil, UIParent) --[[@as NorskenCore.NameplateAnchor]]
        -- Or what hangs off it would take the nameplate's
        anchor:SetFixedFrameStrata(true)
        anchor:SetFixedFrameLevel(true)
        anchor.standIn = CreateStandIn(anchor, unit)
        anchors[unit] = anchor
        MoveAnchor(unit, anchor, nil)
    end
    return anchor
end

---Show a made up nameplate for each anchor whose unit has none, while the options are open
---@param shown boolean
function Core:SetNameplateStandIn(shown)
    standsIn = shown
    self:UpdateNameplateAnchors()
end

-- Exports --

Core.NAMEPLATE_UNITS = UNITS

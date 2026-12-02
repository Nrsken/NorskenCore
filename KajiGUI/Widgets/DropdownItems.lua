---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
local LSM = Core.Libs.LSM

--[[
The rows of an open dropdown list and the media swatches they preview with, pooled per GUI
instance. Dropdown.lua builds the list from them
]]

local tinsert = table.insert
local tremove = table.remove
local ipairs = ipairs

local TEXT_RIGHT_INSET = 24
local SWATCH_INSET = 4
local SWATCH_WIDTH = 56
local SPARK_FILL_WIDTH = 35 -- How far the bar under a spark preview runs
local SPARK_FILL_ALPHA = 0.2
local ACTION_SIZE = 14

-- Swatches --

-- Explicit non-media options like "Flat" can share a media dropdown and must get no swatch
local function IsMediaKey(mediaType, key)
    return key ~= nil and LSM ~= nil and LSM:IsValid(mediaType, key)
end

---@param height number explicit, since measured geometry can still read 0 here
local function CreateSwatch(parent, rightInset, height)
    -- Over the row selection's tint and edge lines
    local backing = parent:CreateTexture(nil, 'BACKGROUND', nil, 3)
    backing:SetColorTexture(0, 0, 0, 0.6)
    backing:NCSetWidth(SWATCH_WIDTH)
    backing:NCSetPoint('TOPRIGHT', parent, 'TOPRIGHT', -rightInset, -SWATCH_INSET)
    backing:NCSetPoint('BOTTOMRIGHT', parent, 'BOTTOMRIGHT', -rightInset, SWATCH_INSET)
    backing:Hide()

    local swatch = parent:CreateTexture(nil, 'BORDER')
    swatch:SetAllPoints(backing)
    swatch:NCDisablePixelSnap()
    swatch:Hide()

    local fill = parent:CreateTexture(nil, 'BORDER')
    fill:SetTexture(Core.WhiteTexture)
    fill:NCSetWidth(SPARK_FILL_WIDTH)
    fill:NCSetPoint('TOPLEFT', backing, 'TOPLEFT', 0, 0)
    fill:NCSetPoint('BOTTOMLEFT', backing, 'BOTTOMLEFT', 0, 0)
    fill:Hide()

    local spark = parent:CreateTexture(nil, 'BORDER', nil, 1)
    spark:NCSetPoint('CENTER', fill, 'RIGHT', 0, 0)
    spark:Hide()

    swatch._backing, swatch._fill, swatch._spark = backing, fill, spark
    swatch._height = height - SWATCH_INSET * 2
    return swatch
end

---@param alpha number 0..1, how lit the preview is
local function PaintSwatch(swatch, alpha)
    swatch:SetVertexColor(1, 1, 1, alpha)
    swatch._fill:SetVertexColor(1, 1, 1, SPARK_FILL_ALPHA * alpha)
    swatch._spark:SetVertexColor(1, 1, 1, alpha)
end

-- A spark rides a short bar as it does in use, other media fill the strip
---@param mediaType string
---@param key string
local function ShowSwatch(swatch, mediaType, key)
    local isSpark = mediaType == 'spark'
    swatch._backing:Show()
    swatch:SetShown(not isSpark)
    swatch._fill:SetShown(isSpark)
    swatch._spark:SetShown(isSpark)
    if isSpark then
        Core:DrawSpark(swatch._spark, key, swatch._height)
    else
        swatch:SetTexture(Core:ResolveMediaPath(mediaType, key))
    end
    PaintSwatch(swatch, 1)
end

local function HideSwatch(swatch)
    swatch:Hide()
    swatch._backing:Hide()
    swatch._fill:Hide()
    swatch._spark:Hide()
end

-- Rows --

-- The swatch comes up to full as its row is hovered
local function PaintItemSwatch(btn)
    if not btn._previewBar._backing:IsShown() then return end
    local rest = btn._swatchRest or 1
    local _, hover = Kaji.RowSelectionProgress(btn)
    PaintSwatch(btn._previewBar, rest + (1 - rest) * hover)
end

local function AcquireItemButton(gui, parent)
    local pool = gui._dropdownPool
    local btn = tremove(pool)
    if btn then
        btn:SetParent(parent)
        gui:SetRowSelection(btn, 0, 0, true)
        gui:ApplyFont(btn._text, 'normal')
        btn:Show()
        return btn
    end

    btn = gui:CreatePopupRow(parent, PaintItemSwatch)
    btn._previewBar = CreateSwatch(btn, TEXT_RIGHT_INSET, gui.theme.popupRowHeight)
    btn._text = btn.text
    btn._text:NCSetPoint('RIGHT', btn, 'RIGHT', -TEXT_RIGHT_INSET, 0)

    local indicator = btn:CreateFontString(nil, 'OVERLAY')
    indicator:NCSetPoint('RIGHT', btn, 'RIGHT', -gui.theme.popupTextInset, 0)
    gui:ApplyFont(indicator, 'large')
    indicator:SetText('•')
    indicator:Hide()
    btn._indicator = indicator
    btn._actions = {}

    return btn
end

local function AcquireItemAction(gui, btn, index)
    if btn._actions[index] then
        return btn._actions[index]
    end

    ---@type KajiGUIDropdownActionButton
    local action = gui:CreateIconButton(btn, nil, ACTION_SIZE)
    -- Its row stays lit under it
    action._onEnter = function()
        gui:SetRowSelection(btn, btn.selection.litTo, 1)
    end
    action._onLeave = function()
        gui:SetRowSelection(btn, btn.selection.litTo, 0)
    end
    -- Reads the click set per open, so a pooled row never runs another list's action
    action:SetScript('OnClick', function(self)
        Core:SafeCall(self._onClick)
    end)

    btn._actions[index] = action
    return action
end

local function ReleaseItemButton(gui, btn)
    btn:Hide()
    -- Parked on the pool host rather than orphaned, matching Pool.lua
    btn:SetParent(gui._poolHost)
    btn:SetScript('OnClick', nil)
    btn:SetScript('OnEnter', nil)
    btn:SetScript('OnLeave', nil)
    gui:SetRowSelection(btn, 0, 0, true)
    btn._itemValue = nil
    btn._itemText = nil
    btn._swatchRest = nil
    btn._updateState = nil
    btn._index = nil
    HideSwatch(btn._previewBar)
    if btn._indicator then
        btn._indicator:Hide()
    end
    for _, action in ipairs(btn._actions) do
        action:Hide()
        action._onClick = nil
        Kaji.ClearTooltip(action)
        action.icon:SetRotation(0)
    end
    tinsert(gui._dropdownPool, btn)
end

-- Exports --

Kaji.DropdownItems = {
    TEXT_RIGHT_INSET = TEXT_RIGHT_INSET,
    ACTION_SIZE = ACTION_SIZE,
    IsMediaKey = IsMediaKey,
    CreateSwatch = CreateSwatch,
    ShowSwatch = ShowSwatch,
    HideSwatch = HideSwatch,
    PaintItemSwatch = PaintItemSwatch,
    AcquireItemButton = AcquireItemButton,
    AcquireItemAction = AcquireItemAction,
    ReleaseItemButton = ReleaseItemButton,
}

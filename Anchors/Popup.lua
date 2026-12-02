---@class NorskenCore
local Core = select(2, ...)
---@class NorskenCore.Anchors
local Anchors = Core.Anchors
local Pixel = Core.Pixel
local L = Core.L
local ToPixelGrid = Pixel.ToPixelGrid
local ToTenths = Pixel.ToTenths
local DefaultPosition = Anchors._DefaultPosition
local MovedSinceOpen = Anchors._MovedSinceOpen
local ARROW_TEXTURE = Anchors._ARROW_TEXTURE
local BUTTON_HEIGHT = Anchors._BUTTON_HEIGHT
local GetEntryFrame = Anchors._GetEntryFrame
local FormatOffset = Anchors._FormatOffset
local decorHost = Anchors._decorHost
local GetTables = Anchors._GetTables
local NumPoints = Anchors._NumPoints
local RevertKey = Anchors._RevertKey
local NewStrip = Anchors._NewStrip
local Reapply = Anchors._Reapply
local ARROWS = Anchors._ARROWS
local GAP = Anchors._GAP

--[[
The strip beside the selected box, its flyout and arrows, and what they do
]]

local scrubsecretvalues = scrubsecretvalues
local IsControlKeyDown = IsControlKeyDown
local CreateFrame = CreateFrame
local tonumber = tonumber
local UIParent = UIParent
local ipairs = ipairs
local max = math.max
local rad = math.rad
local type = type

-- Popup --

local BOX_ARROW_SIZE = 16
local BOX_ARROW_IMAGE = 12
local ICON_SIZE, ICON_GAP = 24, 3
local STRIP_PAD, GROUP_GAP = 4, 6
local FIELD_WIDTH, PICKER_WIDTH = 63, 120
local CENTER_X_TEXTURE = Core.Media.GUITextures .. 'align-center-vertical.png'
local CENTER_Y_TEXTURE = Core.Media.GUITextures .. 'align-center-horizontal.png'
local ANCHOR_TEXTURE = Core.Media.GUITextures .. 'anchor.png'
local UNDO_TEXTURE = Core.Media.GUITextures .. 'undo-2.png'

---@class NorskenCore.BoxArrows
---@field column Frame up and down, right of the box
---@field row Frame left and right, under it
---@field buttons Button[]

-- Made on the first box
---@type NorskenCore.BoxArrows?
local boxArrows

-- Per side of the box, the strip's point on the box's and the gap's direction
local STRIP_SIDES = {
    right = { point = 'LEFT', relPoint = 'RIGHT', x = 1, y = 0 },
    left = { point = 'RIGHT', relPoint = 'LEFT', x = -1, y = 0 },
    above = { point = 'BOTTOM', relPoint = 'TOP', x = 0, y = 1 },
    below = { point = 'TOP', relPoint = 'BOTTOM', x = 0, y = -1 },
}
-- The flyout on the strip, further from the box
local FLYOUT_SIDES = {
    right = { point = 'TOPLEFT', relPoint = 'TOPRIGHT', x = 1, y = 0 },
    left = { point = 'TOPRIGHT', relPoint = 'TOPLEFT', x = -1, y = 0 },
    above = { point = 'BOTTOMLEFT', relPoint = 'TOPLEFT', x = 0, y = 1 },
    below = { point = 'TOPLEFT', relPoint = 'BOTTOMLEFT', x = 0, y = -1 },
}

-- Made on the first Enter
---@type NorskenCore.AnchorsWindow?
local popup

---@param gui KajiGUIInstance
---@param parent Frame
---@param image string
---@param rotation number
---@param title string?
---@param tooltip string?
---@param onClick fun()
---@param size number? ICON_SIZE by default
---@param imageSize number? 8 under the size by default
local function IconButton(gui, parent, image, rotation, title, tooltip, onClick, size, imageSize)
    size = size or ICON_SIZE
    local button = gui:CreateButton(parent, '', {
        width = size,
        height = size,
        image = image,
        imageSize = imageSize or size - 8,
        imageRotation = rad(rotation),
        imageColor = gui.theme.accent,
        bgColor = gui.theme.bgDark,
        callback = onClick,
    })
    if title then
        button:SetTooltip(title, tooltip)
    end
    return button
end

-- The strip's and the box's arrows, one pixel or ten with Ctrl
---@param gui KajiGUIInstance
---@param parent Frame
---@param arrow NorskenCore.AnchorArrow
---@param size number?
---@param imageSize number?
local function ArrowButton(gui, parent, arrow, size, imageSize)
    return IconButton(gui, parent, ARROW_TEXTURE, arrow.rotation, L[arrow.name], L['One pixel, with Ctrl ten.'],
        function()
            local step = IsControlKeyDown() and 10 or 1
            Anchors:Nudge(arrow.dx * step, arrow.dy * step)
        end,
        size,
        imageSize)
end

-- Down the side of a box in the outer thirds, across everywhere else
---@param strip NorskenCore.AnchorsWindow
---@param vertical boolean
local function LayoutStrip(strip, vertical)
    if strip.vertical == vertical then return end
    strip.vertical = vertical

    -- Rows of widget and width cells, false is a wider gap between groups
    local arrows = strip.arrows
    local half = (FIELD_WIDTH - ICON_GAP) / 2
    local rows
    if vertical then
        rows = {
            { { strip.xBox, FIELD_WIDTH } },
            { { strip.yBox, FIELD_WIDTH } },
            false,
            { { arrows[1], half }, { arrows[4], half } },
            { { arrows[2], half }, { arrows[3], half } },
            false,
            { { strip.centerX, half }, { strip.centerY, half } },
            { { strip.points, half },  { strip.undo, half } },
        }
    else
        -- The vertical blocks turned on their side
        rows = {
            {
                { strip.xBox, FIELD_WIDTH }, false,
                { arrows[1],  half }, { arrows[4], half }, false,
                { strip.centerX, half }, { strip.centerY, half },
            },
            {
                { strip.yBox, FIELD_WIDTH }, false,
                { arrows[2],  half }, { arrows[3], half }, false,
                { strip.points, half }, { strip.undo, half },
            },
        }
    end

    -- Pinned from the top left, as centred in a strip of odd pixels they'd sit on half ones
    local width, y = 0, STRIP_PAD
    for _, row in ipairs(rows) do
        if row then
            local x = STRIP_PAD
            for _, cell in ipairs(row) do
                if cell then
                    cell[1]:ClearAllPoints()
                    cell[1]:NCSetPoint('TOPLEFT', strip, 'TOPLEFT', x, -y)
                    cell[1]:NCSetSize(cell[2], ICON_SIZE)
                    x = x + cell[2] + ICON_GAP
                else
                    x = x + GROUP_GAP
                end
            end
            width = max(width, x - ICON_GAP + STRIP_PAD)
            y = y + ICON_SIZE + ICON_GAP
        else
            y = y + GROUP_GAP
        end
    end
    strip:NCSetSize(width, y - ICON_GAP + STRIP_PAD)
end

function Anchors:CreatePopup()
    if popup then return end

    local gui = Anchors._activeAddon.GUI
    local strip = NewStrip(gui, true)
    popup = strip

    -- To the box they were filled for, a new selection's focus loss commits too
    local function CommitOffsets()
        local x, y = tonumber(strip.xBox:GetValue()), tonumber(strip.yBox:GetValue())
        local entry = strip.key and Anchors.registry[strip.key]
        if not (entry and not entry.locked and x and y) then
            Anchors:UpdatePopup()
            return
        end

        -- Untouched, so nothing re-applies
        local oldX, oldY = Anchors:GetOffsets(strip.key)
        if x == ToTenths(oldX) and y == ToTenths(oldY) then return end

        Anchors:SetOffsets(strip.key, x, y)
    end

    strip.xBox = gui:CreateEditBox(strip, 'X', {
        inlineLabel = true,
        labelWidth = 16,
        tooltip = L['Its offset left to right. Type a number and press Enter.'],
        callback = CommitOffsets,
    })
    strip.yBox = gui:CreateEditBox(strip, 'Y', {
        inlineLabel = true,
        labelWidth = 16,
        tooltip = L['Its offset up and down. Type a number and press Enter.'],
        callback = CommitOffsets,
    })
    strip.arrows = {}
    for index, arrow in ipairs(ARROWS) do
        strip.arrows[index] = ArrowButton(gui, strip, arrow)
    end
    strip.centerX = IconButton(gui, strip, CENTER_X_TEXTURE, 0, L['Center Horizontally'], L['Moves it to the middle of the screen, on the horizontal axis.'],
        function()
            Anchors:CenterSelected(true)
        end)
    strip.centerY = IconButton(gui, strip, CENTER_Y_TEXTURE, 0, L['Center Vertically'], L['Moves it to the middle of the screen, on the vertical axis.'],
        function()
            Anchors:CenterSelected(false)
        end)
    strip.points = IconButton(gui, strip, ANCHOR_TEXTURE, 0, L['Anchor Points'], L['Choose which points it is anchored by or reset it to its default.'],
        function()
            Anchors.pointsOpen = not Anchors.pointsOpen
            Anchors:UpdatePopup()
        end)
    strip.undo = IconButton(gui, strip, UNDO_TEXTURE, 0, L['Undo'], L['Back to where it was when anchors opened.'],
        function()
            Anchors:RevertSelected()
        end)

    -- The anchor points and the way back to the default, one click away
    local flyout = NewStrip(gui, true)
    strip.flyout = flyout
    strip.from = gui:CreateAnchorPicker(flyout, L['Anchor From'], {
        callback = function(point)
            Anchors:SetAnchorPoints(point, nil)
        end,
    })
    strip.from:NCSetPoint('TOPLEFT', flyout, 'TOPLEFT', STRIP_PAD, -STRIP_PAD)
    strip.from:NCSetWidth(PICKER_WIDTH)
    strip.to = gui:CreateAnchorPicker(flyout, L["To Frame's"], {
        callback = function(point)
            Anchors:SetAnchorPoints(nil, point)
        end,
    })
    strip.to:NCSetPoint('TOPLEFT', strip.from, 'TOPRIGHT', GAP, 0)
    strip.to:NCSetWidth(PICKER_WIDTH)
    strip.reset = gui:CreateButton(flyout, L['Reset to Default'], {
        height = BUTTON_HEIGHT,
        callback = function()
            Anchors:ResetSelected()
        end,
    })
    strip.reset:NCSetPoint('TOPLEFT', strip.from, 'BOTTOMLEFT', 0, -GAP)
    strip.reset:NCSetPoint('TOPRIGHT', strip.to, 'BOTTOMRIGHT', 0, -GAP)
    flyout:NCSetSize(PICKER_WIDTH * 2 + GAP + STRIP_PAD * 2, strip.from:GetHeight() + GAP + BUTTON_HEIGHT + STRIP_PAD * 2)
end

-- Up and down beside the box, left and right under it, greyed out on one that can't move
---@param overlay Frame?
---@param movable boolean
---@param fixedX boolean only up and down move it
local function PlaceBoxArrows(overlay, movable, fixedX)
    -- Hidden arrows still on the box would lay out with every resize of its display
    if not overlay then
        if boxArrows then
            boxArrows.column:Hide()
            boxArrows.column:ClearAllPoints()
            boxArrows.row:Hide()
            boxArrows.row:ClearAllPoints()
        end
        return
    end

    -- Each pair clamped on its own, so a box at the screen's edge can still be nudged back
    if not boxArrows then
        local long = BOX_ARROW_SIZE * 2 + ICON_GAP
        boxArrows = {
            column = CreateFrame('Frame', nil, decorHost),
            row = CreateFrame('Frame', nil, decorHost),
            buttons = {}
        }
        boxArrows.column:NCSetSize(BOX_ARROW_SIZE, long)
        boxArrows.row:NCSetSize(long, BOX_ARROW_SIZE)
        for index, arrow in ipairs(ARROWS) do
            local pair = arrow.pair == 'row' and boxArrows.row or boxArrows.column
            pair:SetClampedToScreen(true)
            local button = ArrowButton(Anchors._activeAddon.GUI, pair, arrow, BOX_ARROW_SIZE, BOX_ARROW_IMAGE)
            button:NCSetPoint(arrow.point, pair, arrow.point, 0, 0)
            boxArrows.buttons[index] = button
        end
    end
    for index, button in ipairs(boxArrows.buttons) do
        button:SetEnabled(movable and not (fixedX and ARROWS[index].pair == 'row'))
    end
    boxArrows.column:ClearAllPoints()
    boxArrows.column:NCSetGridPoint('LEFT', overlay, 'RIGHT', GAP, 0)
    boxArrows.column:Show()
    boxArrows.row:ClearAllPoints()
    boxArrows.row:NCSetGridPoint('TOP', overlay, 'BOTTOM', 0, -GAP)
    boxArrows.row:Show()
end

---Fills the strip and puts it beside the box towards the centre, in box mode the arrows
function Anchors:UpdatePopup()
    local key = Anchors.selectedKey
    local entry = key and Anchors.registry[key]
    local frame = entry and GetEntryFrame(entry)
    local overlay = key and Anchors.overlays[key]
    -- The box can still be fading out when the session closed a frame ago
    local live = Anchors.isActive and frame and overlay and overlay:IsShown()
    PlaceBoxArrows(live and Anchors.boxKey and overlay or nil, entry ~= nil and not entry.locked, entry ~= nil and entry.fixedX ~= nil)
    local shown = live and NumPoints(frame) == 1
    if not popup then return end

    if not shown or Anchors.boxKey then
        popup.fader(0)
        popup.flyout.fader(0)
        return
    end

    -- Read first, as clearing the focus commits and can come back in here
    local previousKey = popup.key
    popup.xBox.editBox:ClearFocus()
    popup.yBox.editBox:ClearFocus()
    popup.key = key
    local movable = not entry.locked
    local posTable = GetTables(entry)
    local _, relTo = frame:GetPoint(1)
    for _, widget in ipairs({ popup.xBox, popup.yBox, popup.centerX, popup.centerY, popup.points }) do
        widget:SetEnabled(movable)
    end
    for _, arrow in ipairs(popup.arrows) do
        arrow:SetEnabled(movable)
    end
    popup.undo:SetEnabled(movable and MovedSinceOpen(key))

    -- A dynamic group hangs from the point it grows from
    popup.from:SetEnabled(movable and not frame.UpdateGroupPosition)
    popup.to:SetEnabled(movable)
    popup.reset:SetEnabled(movable and DefaultPosition(entry) ~= nil)

    local x, y = self:GetOffsets(key)
    popup.xBox:SetValue(movable and FormatOffset(x) or '--')
    popup.yBox:SetValue(movable and FormatOffset(y) or '--')
    popup.from:SetValue(posTable[entry.fromKey])
    popup.to:SetValue(posTable[entry.toKey])
    popup.to.label:SetText((relTo or UIParent) == UIParent and L["To Screen's"] or L["To Frame's"])

    -- Beside a box in the outer thirds, above or below one in the middle
    local centerX, centerY = scrubsecretvalues(overlay:GetCenter())
    local width, height = UIParent:GetSize()
    local side = 'below'
    if centerX and centerX <= width / 3 then
        side = 'right'
    elseif centerX and centerX >= width * 2 / 3 then
        side = 'left'
    elseif centerY and centerY < height / 2 then
        side = 'above'
    end
    LayoutStrip(popup, side == 'left' or side == 'right')

    popup:ClearAllPoints()
    local placement = STRIP_SIDES[side]
    popup:NCSetGridPoint(placement.point, overlay, placement.relPoint, placement.x * GAP, placement.y * GAP)
    popup.fader(1)

    -- The flyout opens away from the box
    local open = Anchors.pointsOpen and movable
    popup.points:SetSelected(open)
    local flyout = popup.flyout
    flyout:ClearAllPoints()
    placement = FLYOUT_SIDES[side]
    flyout:NCSetGridPoint(placement.point, popup, placement.relPoint, placement.x * GAP, placement.y * GAP)
    -- A new selection shuts it at once, a fade would play out beside the next box
    if open or key == previousKey then
        flyout.fader(open and 1 or 0)
    else
        flyout:Hide()
    end
end

local function HidePopup()
    if not popup then return end

    popup.fader(0)
end

-- Popup actions --

---Keeps the box where it is on screen
---@param from string? nil keeps the current one
---@param to string?
function Anchors:SetAnchorPoints(from, to)
    local key = Anchors.selectedKey
    local entry = key and Anchors.registry[key]
    local frame = entry and GetEntryFrame(entry)
    local posTable = entry and GetTables(entry)
    if not (frame and posTable and NumPoints(frame) == 1) then return end

    local point, region, relPoint = frame:GetPoint(1)
    -- The stubs give GetPoint's ScriptRegion no GetEffectiveScale, every real one has it
    local relTo = (region or UIParent) --[[@as Frame]]
    from, to = from or point, to or relPoint
    local _, _, oldLeft, oldBottom, step = Pixel.GetAnchorBase(frame, point, relTo, relPoint)
    local _, _, newLeft, newBottom = Pixel.GetAnchorBase(frame, from, relTo, to)
    if not (oldLeft and oldBottom and newLeft and newBottom) then return end

    -- Each anchor spot snaps on its own, so its snapped difference keeps the pixel
    -- Switching back then gives the same offsets
    local x, y = self:GetOffsets(key)
    x = ToPixelGrid(x, step) + oldLeft - newLeft
    y = ToPixelGrid(y, step) + oldBottom - newBottom
    posTable[entry.fromKey], posTable[entry.toKey] = from, to
    self:SetOffsets(key, x, y)
end

---@param across boolean
function Anchors:CenterSelected(across)
    local key = Anchors.selectedKey
    local entry = key and Anchors.registry[key]
    local frame = entry and GetEntryFrame(entry)
    local overlay = key and Anchors.overlays[key]
    if not (frame and overlay) then return end

    local centerX, centerY = scrubsecretvalues(overlay:GetCenter())
    if not (centerX and centerY) then return end

    -- Whole pixels, as an odd size can't sit on the centre and its half would add up per click
    local ratio = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local step = Pixel.GetStep(frame)
    local x, y = self:GetOffsets(key)
    if across then
        x = x + ToPixelGrid((Anchors._gridCenterX - centerX) / ratio, step)
    else
        y = y + ToPixelGrid((Anchors._gridCenterY - centerY) / ratio, step)
    end
    self:SetOffsets(key, x, y)
end

function Anchors:ResetSelected()
    local key = Anchors.selectedKey
    local entry = key and Anchors.registry[key]
    local defaults = entry and not entry.locked and DefaultPosition(entry)
    local posTable = defaults and GetTables(entry)
    if not posTable then return end

    for _, field in ipairs(entry.fields) do
        for _, source in ipairs(defaults) do
            if source[field] ~= nil then
                posTable[field] = source[field]
                break
            end
        end
    end
    Reapply(key)
end

function Anchors:RevertSelected()
    if Anchors.selectedKey then
        RevertKey(Anchors.selectedKey)
    end
end

function Anchors:OpenSelectedSettings()
    if not Anchors.selectedKey then
        Anchors._activeAddon:Print(L['No anchor selected.'])
        return
    end

    local entry = Anchors.registry[Anchors.selectedKey]
    if not entry then return end

    -- ShowPage expects a { tabId, itemKey } target, a bare context names the item
    local context = entry.guiContext
    if type(context) == 'string' then
        context = { itemKey = context }
    end

    -- The window can't sit on top of the anchors
    self:Exit()

    -- ShowPage resolves and expands the owning sidebar header itself
    entry.addon:OpenOptions(entry.guiPath, context)
end

-- Exports --

Anchors._HidePopup = HidePopup

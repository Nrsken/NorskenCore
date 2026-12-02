---@class NorskenCore
local Core = select(2, ...)
---@class NorskenCore.Anchors
local Anchors = Core.Anchors
local Pixel = Core.Pixel
local L = Core.L
local ToPixelGrid = Pixel.ToPixelGrid
local ToTenths = Pixel.ToTenths
local GetEntryFrame = Anchors._GetEntryFrame
local IsGridShown = Anchors._IsGridShown
local gridLinesX = Anchors._gridLinesX
local gridLinesY = Anchors._gridLinesY
local decorHost = Anchors._decorHost
local NumPoints = Anchors._NumPoints
local PlaceRect = Anchors._PlaceRect
local InView = Anchors._InView

--[[
Dragging a box with its snapping and what the mouse does on one
]]

local GetCursorPosition = GetCursorPosition
local scrubsecretvalues = scrubsecretvalues
local IsControlKeyDown = IsControlKeyDown
local IsShiftKeyDown = IsShiftKeyDown
local CreateFrame = CreateFrame
local GameTooltip = GameTooltip
local format = string.format
local UIParent = UIParent
local floor = math.floor
local sort = table.sort
local wipe = table.wipe
local ipairs = ipairs
local abs = math.abs
local max = math.max
local pairs = pairs
local type = type

-- Drag --

local SNAP_RANGE = 8
local SNAP_RELEASE = 12 -- So a held snap can't flicker

local isDragging = false
local dragSnap = true
local dragRatio = 1
local dragStep = 1
local dragEntry
local dragBox
local dragCursorX, dragCursorY = 0, 0
local dragMoveX, dragMoveY = 0, 0
local dragDBX, dragDBY = 0, 0
local dragPoint, dragRelPoint
local dragOriginX, dragOriginY
---@type Frame
local dragRelTo

-- Snap search
-- Each other box's left, right, bottom, top
local snapBoxes = {}
-- Low edge, high edge, center
local probes = { 0, 0, 0 }
local noLines = {}
local edgesX, edgesY = {}, {}
local centersX, centersY = {}, {}
local screenX, screenY = {}, {}

-- The line each axis is held on
---@class NorskenCore.AnchorSnapHold
---@field line number? the line the axis is snapped to
---@field index number? the probe that caught it
---@field ctrl boolean?
---@field grid boolean?
---@type NorskenCore.AnchorSnapHold
local heldX = {}
---@type NorskenCore.AnchorSnapHold
local heldY = {}

-- The guide lines and offset readout, made on the first drag
local guideX, guideY
local readout

local dragUpdateFrame = CreateFrame('Frame')
dragUpdateFrame:Hide()

-- A region's rect in UIParent's units, nil while it's secret or not laid out
---@param region Region
---@return number? left
---@return number? bottom
---@return number? width
---@return number? height
local function ScreenRect(region)
    -- A display holding an aura can have a secret rect
    local x, y, width, height = scrubsecretvalues(region:GetRect())
    if not (x and y and width and height) then return end

    local ratio = region:GetEffectiveScale() / UIParent:GetEffectiveScale()
    return x * ratio, y * ratio, width * ratio, height * ratio
end

---@param region Region
---@param other Region
---@return boolean
local function IsInside(region, other)
    local parent = region:GetParent()
    while parent do
        if parent == other then return true end
        parent = parent:GetParent()
    end
    return false
end

---@param moving NorskenCore.AnchorEntry the dragged entry
local function CollectSnapLines(moving)
    wipe(snapBoxes)
    wipe(centersX)
    wipe(centersY)

    local dragKey, dragged = moving.key, GetEntryFrame(moving)
    for key, entry in pairs(Anchors.registry) do
        local left, bottom, width, height
        local overlay = Anchors.overlays[key]
        local frame = GetEntryFrame(entry)
        local other = key ~= dragKey and entry.addon == Anchors._activeAddon and frame and dragged
        if other and not Anchors.boxKey then
            if overlay and overlay:IsShown() and InView(entry) then
                left, bottom, width, height = ScreenRect(overlay)
            end
            -- The box is alone on screen, so the other displays themselves but not what moves with it
        elseif other and frame:IsVisible() and not IsInside(frame, dragged) and not IsInside(dragged, frame) then
            local right, top
            if entry.bounds then
                left, bottom, right, top = entry.bounds(entry.module)
            end
            if left and bottom and right and top then
                width, height = right - left, top - bottom
            else
                left, bottom, width, height = ScreenRect(frame)
            end
        end
        if left and bottom and width and height then
            snapBoxes[#snapBoxes + 1] = { left, left + width, bottom, bottom + height }
            centersX[#centersX + 1] = left + width / 2
            centersY[#centersY + 1] = bottom + height / 2
        end
    end
    screenX[1], screenY[1] = Anchors._gridCenterX, Anchors._gridCenterY
end

-- Far boxes would pull from across the screen
---@param edges number[]
---@param low number the dragged box's low edge on the other axis
---@param high number
---@param across number 1 for vertical lines (left, right), 3 for horizontal ones
local function CollectNearEdges(edges, low, high, across)
    wipe(edges)
    local other = across == 1 and 3 or 1
    for _, box in ipairs(snapBoxes) do
        local gap = max(box[other] - high, low - box[other + 1], 0)
        if gap <= Anchors._gridStep then
            edges[#edges + 1], edges[#edges + 2] = box[across], box[across + 1]
        end
    end
end

---@param index number
---@param lines number[]
---@param range number
---@param shift number?
---@param line number?
---@param won number? the probe holding the best so far
---@return number? shift
---@return number? line
---@return number? won
local function Catch(index, lines, range, shift, line, won)
    local from = probes[index]
    for i = 1, #lines do
        local gap = lines[i] - from
        if abs(gap) <= range and (not shift or abs(gap) < abs(shift)) then
            shift, line, won = gap, lines[i], index
        end
    end
    return shift, line, won
end

---@param edges number[]
---@param centers number[]
---@param screen number[]
---@param gridLines number[]
---@param held NorskenCore.AnchorSnapHold
---@return number? shift
---@return number? line
local function SnapAxis(edges, centers, screen, gridLines, held)
    local mult = Pixel.GetMult()
    local ctrl = IsControlKeyDown()
    local heldGap
    if held.line and held.ctrl == ctrl then
        heldGap = held.line - probes[held.index]
        if abs(heldGap) > SNAP_RELEASE * mult then
            heldGap = nil
        elseif not held.grid then
            return heldGap, held.line
        end
    end

    local range = SNAP_RANGE * mult
    local shift, line, won
    if ctrl then
        shift, line, won = Catch(3, centers, range, shift, line, won)
    else
        shift, line, won = Catch(1, edges, range, shift, line, won)
        shift, line, won = Catch(2, edges, range, shift, line, won)
    end
    shift, line, won = Catch(3, screen, range, shift, line, won)

    -- Lining up with another box beats a grid line, even one already held
    local grid = false
    if not line and heldGap then
        return heldGap, held.line
    elseif not line then
        shift, line, won = Catch(1, gridLines, range, shift, line, won)
        shift, line, won = Catch(2, gridLines, range, shift, line, won)
        grid = true
    end

    held.line, held.index, held.ctrl, held.grid = line, won, ctrl, grid
    return shift, line
end

---@param x number? where the vertical guide sits, nil hides it
---@param y number?
local function ShowGuides(x, y)
    -- From the line out, centred on it a guide would straddle two pixels
    local pixel = Pixel.GetMult()
    local width, height = decorHost:GetSize()
    guideX:Hide()
    guideY:Hide()
    if x then
        PlaceRect(guideX, x, 0, x + pixel, height)
    end
    if y then
        PlaceRect(guideY, 0, y, width, y + pixel)
    end
end

-- Take down what a drag draws, whether it ended or was cut short
local function EndDragVisuals()
    if not guideX then return end

    ShowGuides(nil, nil)
    readout:Hide()
    readout:ClearAllPoints()
end

---@param value number
---@return string
local function FormatOffset(value)
    value = ToTenths(value)
    return value == floor(value) and format('%d', value) or format('%.1f', value)
end

local function UpdateDrag()
    if not isDragging or not dragEntry then return end

    local frame = GetEntryFrame(dragEntry)
    if not frame then return end

    local scale = UIParent:GetEffectiveScale()
    local cursorX, cursorY = GetCursorPosition()
    local moveX, moveY = cursorX / scale - dragCursorX, cursorY / scale - dragCursorY

    local lineX, lineY
    if dragBox and dragSnap and not IsShiftKeyDown() then
        local grid = IsGridShown()
        local shiftX, shiftY
        CollectNearEdges(edgesX, dragBox[3] + moveY, dragBox[4] + moveY, 1)
        CollectNearEdges(edgesY, dragBox[1] + moveX, dragBox[2] + moveX, 3)
        probes[1], probes[2], probes[3] = dragBox[1] + moveX, dragBox[2] + moveX, dragBox[5] + moveX
        shiftX, lineX = SnapAxis(edgesX, centersX, screenX, grid and gridLinesX or noLines, heldX)
        probes[1], probes[2], probes[3] = dragBox[3] + moveY, dragBox[4] + moveY, dragBox[6] + moveY
        shiftY, lineY = SnapAxis(edgesY, centersY, screenY, grid and gridLinesY or noLines, heldY)
        moveX, moveY = moveX + (shiftX or 0), moveY + (shiftY or 0)
    else
        heldX.line, heldY.line = nil, nil
    end
    ShowGuides(lineX, lineY)

    -- Placed like the modules' apply, so nothing hops on release
    local x = ToPixelGrid(dragDBX + moveX / dragRatio, dragStep) - dragDBX
    local y = ToPixelGrid(dragDBY + moveY / dragRatio, dragStep) - dragDBY
    if x == dragMoveX and y == dragMoveY then return end

    dragMoveX, dragMoveY = x, y
    readout:SetText(FormatOffset(dragDBX + x) .. ', ' .. FormatOffset(dragDBY + y))
    frame:ClearAllPoints()
    frame:NCSetGridPoint(dragPoint, dragRelTo, dragRelPoint, dragOriginX + x, dragOriginY + y)
    Anchors:UpdateMarkers()
end

dragUpdateFrame:SetScript('OnUpdate', UpdateDrag)

---@param overlay NorskenCore.AnchorOverlay
local function OnDragStart(overlay)
    -- Overlays stay mouse-live while they fade out, so re-check the session is open
    if not Anchors.isActive or Core:InCombat() then return end

    local entry = overlay.entry
    if entry.locked or entry.fixedX then return end
    local frame = GetEntryFrame(entry)
    if not frame then return end

    -- Anchors drives frames positioned by ApplyPosition, which always sets exactly one point
    local points = NumPoints(frame)
    if points ~= 1 then
        if points then
            Anchors._activeAddon:Print(format(L["Anchor '%s' has %d anchor points and cannot be dragged."], entry.displayName, points))
        end
        return
    end

    local relTo
    dragPoint, relTo, dragRelPoint, dragOriginX, dragOriginY = frame:GetPoint(1)
    -- The stubs give GetPoint's ScriptRegion no GetEffectiveScale, every real one has it
    dragRelTo = (relTo or UIParent) --[[@as Frame]]
    -- The drag places through NCSetGridPoint too, which adds its own snap back on
    local baseLeft, baseBottom, gridLeft, gridBottom = Pixel.GetAnchorBase(frame, dragPoint, dragRelTo, dragRelPoint)
    if baseLeft and baseBottom and gridLeft and gridBottom then
        dragOriginX = dragOriginX - (gridLeft - baseLeft)
        dragOriginY = dragOriginY - (gridBottom - baseBottom)
    end

    dragCursorX, dragCursorY = overlay.downX, overlay.downY
    dragRatio = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    dragStep = Pixel.GetStep(frame)

    -- The box is what snaps, it can be bigger than the frame (a group's area)
    local boxLeft, boxBottom, boxWidth, boxHeight = scrubsecretvalues(overlay:GetRect())
    if boxLeft and boxBottom and boxWidth and boxHeight then
        dragBox = { boxLeft, boxLeft + boxWidth, boxBottom, boxBottom + boxHeight, boxLeft + boxWidth / 2, boxBottom + boxHeight / 2 }
    else
        dragBox = nil
    end
    CollectSnapLines(entry)

    if not guideX then
        guideX = decorHost:CreateTexture(nil, 'OVERLAY')
        guideX:NCDisablePixelSnap()
        guideY = decorHost:CreateTexture(nil, 'OVERLAY')
        guideY:NCDisablePixelSnap()
        readout = decorHost:CreateFontString(nil, 'OVERLAY')
        readout:SetFont(Core.Media.Fonts.Expressway, 12, 'OUTLINE')
    end
    guideX:SetColorTexture(Anchors._theme.accent[1], Anchors._theme.accent[2], Anchors._theme.accent[3], 0.8)
    guideY:SetColorTexture(Anchors._theme.accent[1], Anchors._theme.accent[2], Anchors._theme.accent[3], 0.8)
    readout:SetTextColor(1, 1, 1, 1)
    readout:ClearAllPoints()
    readout:SetPoint('TOP', overlay, 'BOTTOM', 0, -4)
    readout:Show()

    dragDBX, dragDBY = Anchors:GetOffsets(entry.key)
    dragMoveX, dragMoveY = 0, 0
    heldX.line, heldY.line = nil, nil
    dragSnap = Core:GetAnchorsSettings().Snap
    readout:SetText(FormatOffset(dragDBX) .. ', ' .. FormatOffset(dragDBY))

    isDragging = true
    dragEntry = entry
    overlay.didDrag = true
    Anchors:RefreshOverlayState(entry.key)
    dragUpdateFrame:Show()
end

---@param overlay NorskenCore.AnchorOverlay
local function OnDragStop(overlay)
    if not isDragging then return end

    isDragging = false
    dragUpdateFrame:Hide()
    EndDragVisuals()

    local entry = dragEntry
    dragEntry = nil
    if not entry then return end

    -- A drag can end off the box, where no OnLeave fires
    Anchors.hoverKey = overlay:IsMouseOver() and entry.key or nil
    Anchors:SetOffsets(entry.key, dragDBX + dragMoveX, dragDBY + dragMoveY)
    Anchors:Select(entry.key)
end

---@param overlay NorskenCore.AnchorOverlay
local function OnOverlayEnter(overlay)
    if isDragging then return end
    overlay.isHovered = true
    Anchors.hoverKey = overlay.entry.key
    Anchors:RefreshOverlayStates()

    -- What a box does that its look doesn't say
    local entry = overlay.entry
    if entry.locked or entry.fixedX then
        GameTooltip:SetOwner(overlay, 'ANCHOR_TOP')
        GameTooltip:SetText(entry.displayName, 1, 1, 1)
        local why = entry.fixedX or entry.locked
        if type(why) ~= 'string' then
            why = L['Its group places it, move the group instead.']
        end
        ---@cast why string
        GameTooltip:AddLine(why, Anchors._theme.textSecondary[1], Anchors._theme.textSecondary[2], Anchors._theme.textSecondary[3], true)
        GameTooltip:Show()
    end
end

---@param overlay NorskenCore.AnchorOverlay
local function OnOverlayLeave(overlay)
    overlay.isHovered = false
    if GameTooltip:IsOwned(overlay) then
        GameTooltip:Hide()
    end
    if Anchors.hoverKey == overlay.entry.key then
        Anchors.hoverKey = nil
    end
    if isDragging then return end

    Anchors:RefreshOverlayStates()
end

---@param overlay NorskenCore.AnchorOverlay
---@param button string
local function OnOverlayMouseDown(overlay, button)
    if button ~= 'LeftButton' then return end

    overlay.didDrag = false
    local scale = UIParent:GetEffectiveScale()
    local x, y = GetCursorPosition()
    overlay.downX, overlay.downY = x / scale, y / scale
end

---@param overlay NorskenCore.AnchorOverlay
---@param button string
local function OnOverlayMouseUp(overlay, button)
    -- Boxes stay mouse-live while they fade out
    if not Anchors.isActive or isDragging then return end

    -- The box's settings are the window it was picked in
    if button == 'RightButton' and not Anchors.boxKey then
        Anchors:Select(overlay.entry.key)
        if IsControlKeyDown() then
            Anchors:ResetSelected()
        else
            Anchors:OpenSelectedSettings()
        end
        return
    end
    if button ~= 'LeftButton' or overlay.didDrag then return end

    local key = overlay.entry.key
    local stacked = {}
    for _, other in pairs(Anchors.overlays) do
        if other:IsShown() and other:IsMouseEnabled() and other:IsMouseOver() then
            stacked[#stacked + 1] = other
        end
    end
    if not stacked[2] then
        Anchors:Select(key)
        return
    end

    -- Several boxes under the cursor, so pick one by name
    sort(stacked, function(a, b) return a.area < b.area end)
    local entries = {}
    for index, other in ipairs(stacked) do
        local otherKey = other.entry.key
        entries[index] = { text = other.entry.displayName, onClick = function() Anchors:Select(otherKey) end }
    end
    Anchors._activeAddon.GUI:ShowContextMenu(entries)
end

-- Up and down, Shift for sideways
---@param overlay NorskenCore.AnchorOverlay
---@param delta number
local function OnOverlayMouseWheel(overlay, delta)
    if not Anchors.isActive or isDragging then return end

    Anchors:Select(overlay.entry.key)
    if IsShiftKeyDown() then
        Anchors:Nudge(delta, 0)
    else
        Anchors:Nudge(0, delta)
    end
end

-- What the mouse does on a box
---@param overlay NorskenCore.AnchorOverlay
local function HandleMouse(overlay)
    overlay:EnableMouse(true)
    overlay:RegisterForDrag('LeftButton')
    overlay:SetScript('OnDragStart', OnDragStart)
    overlay:SetScript('OnDragStop', OnDragStop)
    overlay:SetScript('OnEnter', OnOverlayEnter)
    overlay:SetScript('OnLeave', OnOverlayLeave)
    overlay:SetScript('OnMouseDown', OnOverlayMouseDown)
    overlay:SetScript('OnMouseUp', OnOverlayMouseUp)
    overlay:EnableMouseWheel(true)
    overlay:SetScript('OnMouseWheel', OnOverlayMouseWheel)
end

-- A drag cut short saved nothing, so it goes back as REGEN_DISABLED still allows it
local function CancelDrag()
    local cut = isDragging and dragEntry and GetEntryFrame(dragEntry)
    if cut then
        cut:ClearAllPoints()
        cut:NCSetGridPoint(dragPoint, dragRelTo, dragRelPoint, dragOriginX, dragOriginY)
    end
    isDragging = false
    dragUpdateFrame:Hide()
    dragEntry = nil
    EndDragVisuals()
end

---@return string? key
local function DraggedKey()
    return isDragging and dragEntry and dragEntry.key or nil
end

-- Exports --

Anchors._FormatOffset = FormatOffset
Anchors._CancelDrag = CancelDrag
Anchors._DraggedKey = DraggedKey
Anchors._HandleMouse = HandleMouse

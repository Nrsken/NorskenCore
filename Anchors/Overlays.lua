---@class NorskenCore
local Core = select(2, ...)
---@class NorskenCore.Anchors
local Anchors = Core.Anchors
local Animations = Core.Animations
local Pixel = Core.Pixel
local L = Core.L
local ToPixelGrid = Pixel.ToPixelGrid
local GetEntryFrame = Anchors._GetEntryFrame
local spareOverlays = Anchors._spareOverlays
local CreateFader = Anchors._CreateFader
local NumPoints = Anchors._NumPoints
local InView = Anchors._InView

--[[
The grid, the boxes on every anchor, their look and the selected box's markers
]]

local GetPhysicalScreenSize = GetPhysicalScreenSize
local scrubsecretvalues = scrubsecretvalues
local IsShiftKeyDown = IsShiftKeyDown
local CreateFrame = CreateFrame
local UIParent = UIParent
local floor = math.floor
local sort = table.sort
local wipe = table.wipe
local ceil = math.ceil
local ipairs = ipairs
local max = math.max
local min = math.min
local pairs = pairs

Anchors._gridCenterX = 0
Anchors._gridCenterY = 0
Anchors._gridStep = 0

local overlayHost = CreateFrame('Frame', 'NRSKNUI_AnchorsOverlays', UIParent)
overlayHost:SetAllPoints(UIParent)
overlayHost:Hide()

-- Guides, readout and anchor markers draw above every box
-- Regions of overlayHost itself would sit under its child frames
local decorHost = CreateFrame('Frame', nil, overlayHost)
decorHost:SetAllPoints()
decorHost:SetFrameLevel(overlayHost:GetFrameLevel() + 500)

-- Once faded out nothing of ours stays on a display, so its geometry is only its own
local FadeOverlays = CreateFader(overlayHost, nil, function()
    for _, overlay in pairs(Anchors.overlays) do
        overlay:ClearAllPoints()
    end
end)

-- A texture over a screen rect, in UIParent's units from the bottom left
---@param texture Texture
---@param left number
---@param bottom number
---@param right number
---@param top number
local function PlaceRect(texture, left, bottom, right, top)
    texture:ClearAllPoints()
    texture:SetPoint('BOTTOMLEFT', decorHost, 'BOTTOMLEFT', left, bottom)
    texture:SetPoint('TOPRIGHT', decorHost, 'BOTTOMLEFT', right, top)
    texture:Show()
end

-- Grid --

local GRID_SIZE = 64
local GRID_LINE_WIDTH = 1
local GRID_COLOR = { 0, 0, 0, 0.4 }
local GRID_CENTER_ALPHA = 0.4

local gridFrame
local gridFader
local BuildGridLines
-- From the bottom left
local gridLinesX, gridLinesY = {}, {}
local events = Core:EmbedEvents({})

local function OnPixelScaleChanged()
    if not Anchors.isActive then return end

    BuildGridLines()
    Anchors:OnExternalPositionChange()
end

local function CreateGrid()
    if gridFrame then return end

    gridFrame = CreateFrame('Frame', 'NRSKNUI_AnchorsGrid', UIParent)
    gridFrame:SetFrameStrata('BACKGROUND')
    gridFrame:SetAllPoints(UIParent)
    gridFrame.lines = {}

    events:RegisterMessage('NRSKNUI_PIXEL_SCALE_CHANGED', OnPixelScaleChanged)
    gridFrame:Hide()
    gridFader = CreateFader(gridFrame)
end

-- Pulls a line out of the pool, creating it on first use
---@param index number
---@param isCenter boolean
---@return Texture
local function GetLine(index, isCenter)
    local line = gridFrame.lines[index]
    if not line then
        line = gridFrame:CreateTexture()
        gridFrame.lines[index] = line
    end

    if isCenter then
        line:SetColorTexture(Anchors._theme.accent[1], Anchors._theme.accent[2], Anchors._theme.accent[3], GRID_CENTER_ALPHA)
        line:SetDrawLayer('BACKGROUND', 1)
    else
        line:SetColorTexture(GRID_COLOR[1], GRID_COLOR[2], GRID_COLOR[3], GRID_COLOR[4])
        line:SetDrawLayer('BACKGROUND', 0)
    end

    line:ClearAllPoints()
    line:Show()
    return line
end

function BuildGridLines()
    local width, height = UIParent:GetSize()
    local physWidth, physHeight = GetPhysicalScreenSize()
    if not physWidth or physWidth == 0 or physHeight == 0 then return end

    local pixel = Pixel.GetMult()
    local step = floor(physWidth / GRID_SIZE + 0.5) * pixel
    Anchors._gridStep = step
    local lineWidth = GRID_LINE_WIDTH * pixel

    -- Drawn from the top, snapped from the bottom
    local centerFromTop = floor(physHeight * 0.5 + 0.5) * pixel
    Anchors._gridCenterX = floor(physWidth * 0.5 + 0.5) * pixel
    Anchors._gridCenterY = ToPixelGrid(height - centerFromTop)
    wipe(gridLinesX)
    wipe(gridLinesY)

    local index = 0
    for i = -ceil(Anchors._gridCenterX / step), ceil((width - Anchors._gridCenterX) / step) do
        local x = Anchors._gridCenterX + i * step
        local isCenter = i == 0
        index = index + 1
        local line = GetLine(index, isCenter)
        local thickness = isCenter and lineWidth * 2 or lineWidth
        local left = isCenter and x - lineWidth or x
        line:SetPoint('TOPLEFT', gridFrame, 'TOPLEFT', left, 0)
        line:SetPoint('BOTTOMRIGHT', gridFrame, 'BOTTOMLEFT', left + thickness, 0)
        gridLinesX[#gridLinesX + 1] = x
    end

    for i = -ceil(centerFromTop / step), ceil((height - centerFromTop) / step) do
        local y = centerFromTop + i * step
        local isCenter = i == 0
        index = index + 1
        local line = GetLine(index, isCenter)
        local thickness = isCenter and lineWidth * 2 or lineWidth
        local top = isCenter and y - lineWidth or y
        line:SetPoint('TOPLEFT', gridFrame, 'TOPLEFT', 0, -top)
        line:SetPoint('BOTTOMRIGHT', gridFrame, 'TOPRIGHT', 0, -(top + thickness))
        gridLinesY[#gridLinesY + 1] = ToPixelGrid(height - y)
    end

    for i = index + 1, #gridFrame.lines do
        gridFrame.lines[i]:Hide()
    end
end

local function ShowGrid()
    CreateGrid()
    BuildGridLines()
    gridFader(1)
end

-- Every session opens through Open, which builds the grid
local function HideGrid()
    gridFader(0)
end

local function IsGridShown()
    return gridFrame and gridFrame:IsShown()
end

-- Boxes --

local FILL_ALPHA = 0.8
local BOUNDS_FILL_ALPHA = 0.2
local SELECTED_FILL_ALPHA = 0.15
local BOUNDS_LABEL_INSET = 6
local BORDER_SIZE = 2
local TEXT_FONT_SIZE = 14
local DIM_DURATION = 0.75
local STATE_DURATION = 0.25

-- The selected box fades its fill so what it moves shows through, its border stays
---@param overlay NorskenCore.AnchorOverlay
---@param selected boolean?
---@return number
local function FillAlpha(overlay, selected)
    -- A box alone is only a frame around the display it moves
    if Anchors.boxKey then
        return 0
    elseif selected then
        return SELECTED_FILL_ALPHA
    end
    return overlay.entry.bounds and BOUNDS_FILL_ALPHA or FILL_ALPHA
end

-- The resting fill at once, for a box made or taken back out of the spares
---@param overlay NorskenCore.AnchorOverlay
local function PaintFill(overlay)
    local bg, alpha = Anchors._theme.bgDark, FillAlpha(overlay)
    overlay.setFill(bg[1], bg[2], bg[3], alpha)
    overlay.fill:SetColorTexture(bg[1], bg[2], bg[3], alpha)
end

-- Each edge's two corners it runs between and the side it's thick along
local EDGES = {
    { 'TOPLEFT',    'TOPRIGHT',    'height' },
    { 'BOTTOMLEFT', 'BOTTOMRIGHT', 'height' },
    { 'TOPLEFT',    'BOTTOMLEFT',  'width' },
    { 'TOPRIGHT',   'BOTTOMRIGHT', 'width' },
}

---@param key string
function Anchors:CreateOverlay(key)
    local entry = Anchors.registry[key]
    if not entry then return end

    if Anchors.overlays[key] then
        self:UpdateOverlay(key)
        return
    end

    local frame = GetEntryFrame(entry)
    if not frame then return end

    local spare = spareOverlays[key]
    if spare then
        spareOverlays[key] = nil
        spare.entry = entry
        spare.isHovered = false
        spare.text:SetText(entry.displayName)
        PaintFill(spare)
        Anchors.overlays[key] = spare
        self:UpdateOverlay(key)
        return
    end

    -- No backdrop, as its arithmetic fails on a secret size
    ---@type NorskenCore.AnchorOverlay
    local overlay = CreateFrame('Frame', 'NRSKNUI_Anchor_' .. key, overlayHost)
    overlay.entry = entry
    local fill = overlay:CreateTexture(nil, 'BACKGROUND')
    fill:SetAllPoints()
    overlay.fill = fill
    overlay.animateFill, overlay.setFill = Animations:CreateColorAnimator(overlay, function(r, g, b, a)
        fill:SetColorTexture(r, g, b, a)
    end, Anchors._theme.bgDark, STATE_DURATION)
    PaintFill(overlay)

    overlay.edges = {}
    for index, edge in ipairs(EDGES) do
        local texture = overlay:CreateTexture(nil, 'BORDER')
        texture:NCDisablePixelSnap()
        texture:SetPoint(edge[1])
        texture:SetPoint(edge[2])
        texture:SetColorTexture(Anchors._theme.accent[1], Anchors._theme.accent[2], Anchors._theme.accent[3], 1)
        overlay.edges[index] = texture
    end

    local text = overlay:CreateFontString(nil, 'OVERLAY')
    text:SetFont(Core.Media.Fonts.Expressway, TEXT_FONT_SIZE, 'OUTLINE')
    text:SetShadowOffset(0, 0)
    text:SetShadowColor(0, 0, 0, 0)
    text:SetText(entry.displayName)
    text:SetTextColor(Anchors._theme.textSecondary[1], Anchors._theme.textSecondary[2], Anchors._theme.textSecondary[3], 1)
    overlay.text = text

    overlay.didDrag = false
    overlay.isHovered = false
    overlay.animateBorder = Animations:CreateColorAnimator(
        overlay,
        function(r, g, b, a)
            for _, texture in ipairs(overlay.edges) do
                texture:SetColorTexture(r, g, b, a)
            end
        end,
        Anchors._theme.accent,
        STATE_DURATION
    )
    overlay.fadeTo = CreateFader(overlay, DIM_DURATION)

    Anchors._HandleMouse(overlay)

    Anchors.overlays[key] = overlay
    self:UpdateOverlay(key)
end

---@param key string
function Anchors:UpdateOverlay(key)
    local overlay = Anchors.overlays[key]
    if not overlay then return end

    local frame = GetEntryFrame(overlay.entry)
    if not frame then
        overlay:Hide()
        return
    end

    local mult = Pixel.GetMult()
    for index, texture in ipairs(overlay.edges) do
        if EDGES[index][3] == 'height' then
            texture:SetHeight(BORDER_SIZE * mult)
        else
            texture:SetWidth(BORDER_SIZE * mult)
        end
    end

    overlay:ClearAllPoints()
    overlay.text:ClearAllPoints()

    local entry = overlay.entry
    local left, bottom, right, top
    if entry.bounds then
        left, bottom, right, top = entry.bounds(entry.module)
    end
    local hasBounds = left ~= nil

    -- Only the box follows overlayFrame, a drag still moves the entry's own frame
    local target = hasBounds and frame or entry.overlayFrame or frame
    local x, y, width, height = scrubsecretvalues(target:GetRect())
    if x and y and width and height then
        local ratio = target:GetEffectiveScale() / UIParent:GetEffectiveScale()
        x, y, width, height = x * ratio, y * ratio, width * ratio, height * ratio
        if not hasBounds then
            left, bottom, right, top = x, y, x + width, y + height
        end

        -- Hangs off the frame so it follows a drag
        overlay:SetPoint('BOTTOMLEFT', target, 'BOTTOMLEFT', ToPixelGrid(left) - x, ToPixelGrid(bottom) - y)
        if hasBounds then
            overlay:SetPoint('TOPRIGHT', target, 'BOTTOMLEFT', ToPixelGrid(right) - x, ToPixelGrid(top) - y)
        else
            overlay:SetPoint('TOPRIGHT', target, 'TOPRIGHT', ToPixelGrid(right) - right, ToPixelGrid(top) - top)
        end
    else
        overlay:SetAllPoints(target)
    end

    if hasBounds then
        overlay.text:SetPoint('TOP', overlay, 'TOP', 0, -BOUNDS_LABEL_INSET)
    else
        overlay.text:SetPoint('CENTER')
    end

    overlay:Show()
end

-- Smaller boxes on top, so one inside another can be grabbed
local function StackOverlays()
    local stack = {}
    for _, overlay in pairs(Anchors.overlays) do
        if overlay:IsShown() then
            local width, height = scrubsecretvalues(overlay:GetSize())
            overlay.area = (width or 0) * (height or 0)
            stack[#stack + 1] = overlay
        end
    end
    sort(stack, function(a, b) return a.area > b.area end)

    local base = overlayHost:GetFrameLevel() + 1
    for index, overlay in ipairs(stack) do
        overlay:SetFrameLevel(base + index)
    end
end

-- Selection --

local WHITE = { 1, 1, 1 }
local DRAG_ALPHA = 0.7
local HOVER_DIM_ALPHA = 0.5
local UNSELECTED_ALPHA = 0.8
local MARKER_SIZE = 6

-- Made on the first selection
local markers

-- Animates one overlay to the look its state calls for
---@param key string
---@param overlay NorskenCore.AnchorOverlay
local function ApplyOverlayState(key, overlay)
    local entry = overlay.entry
    local selected = (Anchors.selectedKey == key)
    -- Shift shows what the boxes cover, but never mid-drag where it turns snapping off
    -- The frame stays up so the wheel still reaches it
    local faded = IsShiftKeyDown() and not Anchors._DraggedKey()

    -- The border marks the selection, hover only lights the name
    -- A box alone needs no white or grey to stand out, its greyed arrows say it can't move
    local color = Anchors._theme.accent
    if selected and not Anchors.boxKey then
        color = WHITE
    elseif entry.locked and not Anchors.boxKey then
        color = Anchors._theme.textMuted
    end
    overlay.animateBorder(color[1], color[2], color[3], faded and 0 or 1)
    local bg = Anchors._theme.bgDark
    overlay.animateFill(bg[1], bg[2], bg[3], faded and 0 or FillAlpha(overlay, selected))

    local hovered = Anchors.hoverKey == key and not selected
    if selected or hovered then
        overlay.text:SetTextColor(1, 1, 1, 1)
    else
        overlay.text:SetTextColor(Anchors._theme.textSecondary[1], Anchors._theme.textSecondary[2], Anchors._theme.textSecondary[3], 1)
    end

    -- The window it was picked in names it, an icon sized box would only be covered
    overlay.text:SetShown(not (Anchors.boxKey or faded))

    -- The box pointed at fades, so what it covers shows through
    local alpha = 1
    if Anchors._DraggedKey() == key then
        alpha = DRAG_ALPHA
    elseif selected then
        alpha = 1
    elseif hovered then
        alpha = HOVER_DIM_ALPHA
    elseif Anchors.selectedKey then
        alpha = UNSELECTED_ALPHA
    end
    overlay.fadeTo(alpha)
end

---Re-applies the state look to one overlay
---@param key string
function Anchors:RefreshOverlayState(key)
    local overlay = Anchors.overlays[key]
    if overlay then
        ApplyOverlayState(key, overlay)
    end
end

---Re-applies the state look to every live overlay in the view
function Anchors:RefreshOverlayStates()
    for key, overlay in pairs(Anchors.overlays) do
        -- The fade shows what it fades in, so a box put away for one module's view would come back
        if InView(overlay.entry) then
            ApplyOverlayState(key, overlay)
        end
    end
end

---@param key string?
function Anchors:Select(key)
    -- The flyout belonged to the old selection
    if key ~= Anchors.selectedKey then
        Anchors.pointsOpen = false
    end
    Anchors.selectedKey = key

    self:RefreshOverlayStates()
    self:UpdateMarkers()
    self:UpdatePopup()
end

---@param region Region
---@param point string
---@return number? x on whole pixels, in UIParent's units
---@return number? y
local function PointOnScreen(region, point)
    local left, bottom, width, height = scrubsecretvalues(region:GetRect())
    local fraction = Pixel.POINT_FRACTION[point]
    if not (left and bottom and width and height and fraction) then return end

    local ratio = region:GetEffectiveScale() / UIParent:GetEffectiveScale()
    return ToPixelGrid((left + width * fraction[1]) * ratio), ToPixelGrid((bottom + height * fraction[2]) * ratio)
end

---Mark the selected box's own anchor point and the point it hangs from, with a line between
function Anchors:UpdateMarkers()
    local entry = Anchors.isActive and Anchors.selectedKey and Anchors.registry[Anchors.selectedKey]
    local frame = entry and GetEntryFrame(entry)
    -- Only where its own position settings place it
    local ownX, ownY, targetX, targetY
    if frame and not entry.locked and NumPoints(frame) == 1 then
        local point, region, relPoint = frame:GetPoint(1)
        -- Only a link to another frame we're allowed to touch
        if region and region ~= UIParent and Core:CanAccessObject(region) then
            ownX, ownY = PointOnScreen(frame, point)
            -- The stubs give GetPoint's ScriptRegion no GetEffectiveScale, every real one has it
            targetX, targetY = PointOnScreen(region --[[@as Frame]], relPoint)
        end
    end
    if not (ownX and targetX) then
        if markers then
            for _, texture in pairs(markers) do
                texture:Hide()
            end
        end
        return
    end

    if not markers then
        markers = {
            own = decorHost:CreateTexture(nil, 'OVERLAY', nil, 7),
            target = decorHost:CreateTexture(nil, 'OVERLAY', nil, 7),
            across = decorHost:CreateTexture(nil, 'OVERLAY', nil, 6),
            upDown = decorHost:CreateTexture(nil, 'OVERLAY', nil, 6),
        }
        for _, texture in pairs(markers) do
            texture:NCDisablePixelSnap()
        end
    end
    markers.own:SetColorTexture(1, 1, 1, 1)
    markers.target:SetColorTexture(Anchors._theme.accent[1], Anchors._theme.accent[2], Anchors._theme.accent[3], 1)
    markers.across:SetColorTexture(Anchors._theme.accent[1], Anchors._theme.accent[2], Anchors._theme.accent[3], 0.6)
    markers.upDown:SetColorTexture(Anchors._theme.accent[1], Anchors._theme.accent[2], Anchors._theme.accent[3], 0.6)

    local pixel = Pixel.GetMult()
    local half = MARKER_SIZE / 2 * pixel
    PlaceRect(markers.own, ownX - half, ownY - half, ownX + half, ownY + half)
    PlaceRect(markers.target, targetX - half, targetY - half, targetX + half, targetY + half)

    -- Across to the target's column, then up or down to it
    PlaceRect(markers.across, min(ownX, targetX), ownY, max(ownX, targetX) + pixel, ownY + pixel)
    PlaceRect(markers.upDown, targetX, min(ownY, targetY), targetX + pixel, max(ownY, targetY) + pixel)
end

---Moves the selected anchor by whole physical pixels
---@param deltaX number
---@param deltaY number
function Anchors:Nudge(deltaX, deltaY)
    if not Anchors.selectedKey then
        Anchors._activeAddon:Print(L['No anchor selected. Click an overlay to select it.'])
        return
    end
    local entry = Anchors.registry[Anchors.selectedKey]
    local frame = entry and not entry.locked and GetEntryFrame(entry)
    if not frame then return end

    if entry.fixedX then
        deltaX = 0
    end
    local step = Pixel.GetStep(frame)
    local x, y = self:GetOffsets(Anchors.selectedKey)
    self:SetOffsets(Anchors.selectedKey, Pixel.StepOffset(x, deltaX, step), Pixel.StepOffset(y, deltaY, step))
end

-- Exports --

Anchors._CreateGrid = CreateGrid
Anchors._ShowGrid = ShowGrid
Anchors._HideGrid = HideGrid
Anchors._BuildGridLines = BuildGridLines
Anchors._IsGridShown = IsGridShown
Anchors._gridLinesX = gridLinesX
Anchors._gridLinesY = gridLinesY
Anchors._overlayHost = overlayHost
Anchors._FadeOverlays = FadeOverlays
Anchors._decorHost = decorHost
Anchors._PlaceRect = PlaceRect
Anchors._StackOverlays = StackOverlays

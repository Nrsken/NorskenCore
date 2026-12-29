---@class NorskenCore
local Core = select(2, ...)
---@class NorskenPixel
local Pixel = {}

local GetPhysicalScreenSize = GetPhysicalScreenSize
local InCombatLockdown = InCombatLockdown
local canaccessvalue = canaccessvalue
local hooksecurefunc = hooksecurefunc
local issecrettable = issecrettable
local issecretvalue = issecretvalue
local setmetatable = setmetatable
local floor = math.floor
local abs = math.abs
local pairs = pairs
local pcall = pcall
local type = type
local _G = _G

local After = C_Timer.After

local UIParent = UIParent

local WEAK_KEYS = { __mode = 'k' }

-- A text sits this part of a pixel right and up of the grid, off the edge a glyph rounds on
local TEXT_OFFSET = 0.25

local physH, perfectPixel, bestPixel
local mult = 1

-- Snaps a coordinate to the nearest physical pixel
-- At mult 1 the grid is whole units, so a measured GetWidth after a drag still rounds
---@param value number
---@param step number? a region's own pixel (GetStep), UIParent's by default
---@return number
local function ToPixelGrid(value, step)
    if value == 0 then
        return value
    end
    step = step or mult
    -- Halves always up, never away from zero, so a centred row's spacing stays even across 0
    return floor(value / step + 0.5) * step
end

---@param scale number? an effective scale, nil while unreadable
---@return number
local function StepFor(scale)
    if not (scale and scale > 0) then
        return mult
    end
    local step = perfectPixel / scale
    -- An unscaled region can be a float step off UIParent's scale
    if abs(step / mult - 1) < 0.0001 then
        return mult
    end
    return step
end

-- Sets the point of a frame to the nearest pixel grid, a text a quarter pixel off it
---@param object Frame|Texture|FontString|MaskTexture
---@param point string
---@param arg2 Frame|Texture|FontString|MaskTexture|string|number? frame, name or xOffset
---@param arg3 string|number? the relative point, else an offset
---@param arg4 number?
---@param arg5 number?
local function SetPixelPoint(object, point, arg2, arg3, arg4, arg5)
    -- The short forms leave out the relative frame or only its point
    if type(arg2) == 'number' then
        arg2, arg3, arg4, arg5 = nil, nil, arg2, arg3
    elseif type(arg3) == 'number' then
        arg3, arg4, arg5 = nil, arg3, arg4
    end
    local relativeTo = arg2 or object:GetParent()
    local x = ToPixelGrid(arg4 or 0)
    local y = ToPixelGrid(arg5 or 0)

    -- Every text we place carries the quarter, so one hung off a text has it already
    -- Read from the type, not from what was placed first, as a bound can name a later text
    local relative = type(relativeTo) == 'string' and _G[relativeTo] or relativeTo
    local carried = type(relative) == 'table' and not issecrettable(relative)
        and relative:GetObjectType() == 'FontString'
    local quarter = TEXT_OFFSET * mult
    if object:GetObjectType() == 'FontString' then
        if not carried then
            x, y = x + quarter, y + quarter
        end
    elseif carried then
        x, y = x - quarter, y - quarter
    end

    -- A name for the relative frame can't match SetPoint's typed overloads
    ---@diagnostic disable-next-line: param-type-mismatch
    object:SetPoint(point, relativeTo, arg3 or point, x, y)
end

-- Scale --

local events = Core:EmbedEvents({})

-- The scale last seen, so a SetScale that changes nothing tells nobody
local seenScale, seenHeight
local sendQueued = false

local function SendScaleChanged()
    sendQueued = false
    Core.Ace:SendMessage('NRSKNUI_PIXEL_SCALE_CHANGED')
end

local function Recompute()
    -- A display mode change can briefly report 0, keep the last good height
    local _, h = GetPhysicalScreenSize()
    physH = h and h > 0 and h or physH or 768
    perfectPixel = 768 / physH

    bestPixel = perfectPixel
    if bestPixel > 1.15 then
        bestPixel = 1.15
    elseif bestPixel < 0.4 then
        bestPixel = 0.4
    end

    local scale = UIParent:GetEffectiveScale()
    if not canaccessvalue(scale) then return end

    mult = perfectPixel / scale

    -- A perfect scale is stored as a float, that noise must not reach every coordinate
    if abs(mult - 1) < 0.0005 then
        mult = 1
    end

    -- Frames built while a scale lasted only through the loading screen stay on its grid,
    -- so a change counts even when the next one undoes it
    local changed = seenScale and (scale ~= seenScale or physH ~= seenHeight)
    seenScale, seenHeight = scale, physH
    if not changed or sendQueued then return end

    -- What's drawn from the new size waits for this, as its scale event could run first
    sendQueued = true
    After(0, SendScaleChanged)
end

Recompute()

events:RegisterEvent('UI_SCALE_CHANGED', Recompute)
events:RegisterEvent('DISPLAY_SIZE_CHANGED', Recompute)

-- SetScale fires no UI_SCALE_CHANGED, this catches it whoever calls it
hooksecurefunc(UIParent, 'SetScale', Recompute)

-- The auto scale factor for the current resolution, clamped to a sane range
---@return number
local function GetBestPixelSize()
    return bestPixel
end

-- The raw perfect pixel factor, 768 over the physical height
---@return number
local function GetPerfectPixel()
    return perfectPixel
end

-- The pixel grid multiplier, 1 means coordinates already land on whole pixels
---@return number
local function GetMult()
    return mult
end

-- Grid maths --

-- Positions are stored in tenths, as whole units skip pixels at most UI scales
---@param value number
---@return number
local function ToTenths(value)
    return floor(value * 10 + 0.5) / 10
end

-- One physical pixel in a region's own units, mult unless it has a scale of its own
---@param region Region|Frame
---@return number
local function GetStep(region)
    return StepFor(Core:SafeValue(region:GetEffectiveScale()))
end

-- Moves an offset by whole physical pixels from the pixel it sits on, in tenths
---@param value number
---@param pixels number
---@param step number? the frame's pixel (GetStep), UIParent's by default
---@return number
local function StepOffset(value, pixels, step)
    step = step or mult
    -- From the tenths a slider shows, so its arrows and a nudge start on the same pixel
    return ToTenths((floor(ToTenths(value) / step + 0.5) + pixels) * step)
end

-- The offset from a corner that centres inner in outer, on whole pixels
-- Floored, so an odd leftover pixel goes after the inner box, never half to each side
---@param outer number
---@param inner number
---@return number
local function CenterOffset(outer, inner)
    -- A leftover measured as 9.99998 mustn't floor a pixel short
    return floor((outer - inner) / 2 / mult + 0.001) * mult
end

-- The width of piece index when total is split into count pieces gap apart, on whole pixels
-- The pixels left over widen the first pieces by one each
---@param total number
---@param count number
---@param gap number
---@param index number
---@return number width
---@return number gap on the grid
local function SplitLength(total, count, gap, index)
    local gapPixels = floor(gap / mult + 0.5)
    local pixels = floor(total / mult + 0.5) - gapPixels * (count - 1)
    local base = floor(pixels / count)
    local width = index <= pixels - base * count and base + 1 or base
    return width * mult, gapPixels * mult
end

-- A slider's arrows stepping an offset one physical pixel of region, as a nudge does
---@param region (Region|Frame)? UIParent's pixel when nil
---@return fun(value: number, direction: number): number
local function PixelStepper(region)
    return function(value, direction)
        return StepOffset(value, direction, region and GetStep(region))
    end
end

-- Placement --

-- Turn off Blizzard's grid snapping and texel bias so our pixel math decides
-- Works on textures and on status bars through their fill, once per object
---@param object Frame|Texture|FontString|MaskTexture|Line
local function SetPixelSnap(object)
    if object._pixelSnapDisabled then return end
    if issecrettable(object) then return end

    -- Can read secret under ObjectSecurity, so an unreadable object is left alone
    local forbidden = object:IsForbidden()
    if issecretvalue(forbidden) or forbidden then return end

    local target = object
    if not object.SetSnapToPixelGrid and object.GetStatusBarTexture then
        target = object:GetStatusBarTexture()
    end

    if type(target) == 'table' and target.SetSnapToPixelGrid then
        target:SetSnapToPixelGrid(false)
        target:SetTexelSnappingBias(0)
    end

    -- Not native round layout too, as it rounds again over NCSetGridPoint's correction
    object._pixelSnapDisabled = true
end

-- Sets the size of a frame to the nearest pixel grid
---@param object Frame|Texture|FontString|MaskTexture
---@param width number
---@param height number? width by default
---@param ... any passed on to SetSize
local function SetPixelSize(object, width, height, ...)
    local w = ToPixelGrid(width)

    object:SetSize(w, height and ToPixelGrid(height) or w, ...)
end

-- Sets the width of a frame to the nearest pixel grid
---@param object Frame|Texture|FontString|MaskTexture
---@param width number
---@param ... any passed on to SetWidth
local function SetPixelWidth(object, width, ...)
    object:SetWidth(ToPixelGrid(width), ...)
end

-- Sets the height of a frame to the nearest pixel grid
---@param object Frame|Texture|FontString|MaskTexture
---@param height number
---@param ... any passed on to SetHeight
local function SetPixelHeight(object, height, ...)
    object:SetHeight(ToPixelGrid(height), ...)
end

-- Sets the point of a frame to the nearest pixel grid, inset from another frame's corners
---@param object Frame|Texture|FontString|MaskTexture
---@param anchor Frame|Texture|FontString|MaskTexture? parent by default
---@param xOffset number? 1 by default
---@param yOffset number? 1 by default
---@param anchor2 Frame|Texture|FontString|MaskTexture? the bottom right anchor
local function SetPixelInside(object, anchor, xOffset, yOffset, anchor2)
    anchor = anchor or object:GetParent()
    local x = ToPixelGrid(xOffset or 1)
    local y = ToPixelGrid(yOffset or 1)

    -- Some Blizzard frames error on ClearAllPoints while they have no points yet
    if pcall(object.GetPoint, object) then
        object:ClearAllPoints()
    end
    SetPixelSnap(object)
    object:SetPoint('TOPLEFT', anchor, 'TOPLEFT', x, -y)
    object:SetPoint('BOTTOMRIGHT', anchor2 or anchor, 'BOTTOMRIGHT', -x, y)
end

-- Sets an edit box's text insets on the pixel grid, its text a quarter pixel off it
---@param object EditBox
---@param left number
---@param right number
---@param top number
---@param bottom number
local function SetPixelTextInsets(object, left, right, top, bottom)
    local quarter = TEXT_OFFSET * mult
    -- More on the left and bottom, less on the right and top, so the text moves right and up
    object:SetTextInsets(
        ToPixelGrid(left) + quarter,
        ToPixelGrid(right) - quarter,
        ToPixelGrid(top) - quarter,
        ToPixelGrid(bottom) + quarter
    )
end

-- Draws a line one pixel thick between two 1px hairlines, from relativeTo's top left
-- Each end goes through its hairline's centre, so the corners meet without a notch
---@param object Line
---@param relativeTo Region|Frame
---@param startX number
---@param startY number the bottom edge of the hairline the line starts on
---@param endX number
---@param endY number the bottom edge of the hairline it ends on
local function SetPixelDiagonal(object, relativeTo, startX, startY, endX, endY)
    local px = ToPixelGrid(1)

    object:SetThickness(px)
    object:SetStartPoint('TOPLEFT', relativeTo, ToPixelGrid(startX), ToPixelGrid(startY) + px / 2)
    object:SetEndPoint('TOPLEFT', relativeTo, ToPixelGrid(endX), ToPixelGrid(endY) + px / 2)
end

-- Grid point --

-- Where each anchor point sits in a frame, x and y from 0 at the left and bottom to 1
local POINT_FRACTION = {
    TOPLEFT     = { 0, 1 },
    TOP         = { 0.5, 1 },
    TOPRIGHT    = { 1, 1 },
    LEFT        = { 0, 0.5 },
    CENTER      = { 0.5, 0.5 },
    RIGHT       = { 1, 0.5 },
    BOTTOMLEFT  = { 0, 0 },
    BOTTOM      = { 0.5, 0 },
    BOTTOMRIGHT = { 1, 0 },
}

-- What NCSetGridPoint placed against each region and what each one hangs from
local children = setmetatable({}, WEAK_KEYS)
local parentOf = setmetatable({}, WEAK_KEYS)

---@class NorskenCore.GridSpot
---@field point string
---@field relativePoint string
---@field x number
---@field y number
---@field width number?
---@field height number?
---@field setX number?
---@field setY number?

-- Whether a remembered region still hangs where NCSetGridPoint put it and may move now
---@param object Frame|Texture|FontString|MaskTexture
---@param parent Region|Frame
---@param spot NorskenCore.GridSpot
---@return boolean movable
---@return boolean? moved placed some other way since, so it's no longer ours to move
local function StillPlaced(object, parent, spot)
    if Core:IsUnmeasurable(object) then return false end

    -- Hung off secret geometry this reads back secret too
    local secret = object:IsAnchoringSecret()
    if not canaccessvalue(secret) or secret then return false end

    local point, relativeTo, _, x, y = object:GetPoint(1)
    if relativeTo ~= parent or point ~= spot.point then
        return false, true
    end
    -- Same point on the same parent but other offsets means it was set by hand since
    if spot.setX and (abs(x - spot.setX) > 0.01 or abs(y - spot.setY) > 0.01) then
        return false, true
    end
    if InCombatLockdown() then
        local protected = object:IsProtected()
        return canaccessvalue(protected) and not protected or false
    end
    return true
end

-- Where an anchor puts a region's bottom left before its offset, nil if unreadable
---@param object Frame|Texture|FontString|MaskTexture
---@param point string
---@param relativeTo Region|Frame
---@param relativePoint string
---@return number? left in the object's own units
---@return number? bottom
---@return number? gridLeft the same spot snapped to a pixel
---@return number? gridBottom
---@return number? step the object's pixel, see GetStep
local function GetAnchorBase(object, point, relativeTo, relativePoint)
    if Core:IsUnmeasurable(relativeTo) then return end

    local objF = POINT_FRACTION[point]
    local relF = POINT_FRACTION[relativePoint]
    local relLeft = objF and relF and Core:SafeValue(relativeTo:GetLeft())
    local relBottom = relLeft and Core:SafeValue(relativeTo:GetBottom())
    local relW = relBottom and Core:SafeValue(relativeTo:GetWidth())
    local relH = relW and Core:SafeValue(relativeTo:GetHeight())
    -- A text sized to its bounds reads secret while its text is
    local width = relH and Core:SafeValue(object:GetWidth())
    local height = width and Core:SafeValue(object:GetHeight())
    if not height then return end

    -- The relative frame measures in its own scale's units
    local scale = Core:SafeValue(object:GetEffectiveScale())
    local relScale = Core:SafeValue(relativeTo:GetEffectiveScale())
    local convert = 1
    if scale and relScale and scale > 0 and abs(relScale / scale - 1) >= 0.0001 then
        convert = relScale / scale
    end
    local left = (relLeft + relF[1] * relW) * convert - objF[1] * width
    local bottom = (relBottom + relF[2] * relH) * convert - objF[2] * height
    local step = StepFor(scale)
    -- Ties go up, as an odd size centred lands on .5 and size readback noise would pick the side
    return left, bottom, floor(left / step + 0.51) * step, floor(bottom / step + 0.51) * step, step
end

-- Sets the point of a frame so its edges land on the pixel grid
---@param object Frame|Texture|FontString|MaskTexture
---@param point string
---@param relativeTo Frame|Texture|FontString|MaskTexture|string? parent by default
---@param relativePoint string? point by default
---@param offsetX number?
---@param offsetY number?
local function SetGridPoint(object, point, relativeTo, relativePoint, offsetX, offsetY)
    if type(relativeTo) == 'string' then
        relativeTo = _G[relativeTo]
    end
    relativeTo = relativeTo or object:GetParent()
    relativePoint = relativePoint or point
    offsetX = offsetX or 0
    offsetY = offsetY or 0

    -- Remembered, so moving the parent later places this again
    local previous = parentOf[object]
    if previous and previous ~= relativeTo and children[previous] then
        children[previous][object] = nil
    end
    parentOf[object] = relativeTo
    local siblings = children[relativeTo] or setmetatable({}, WEAK_KEYS)
    children[relativeTo] = siblings
    local spot = siblings[object] or {}
    siblings[object] = spot
    spot.point, spot.relativePoint, spot.x, spot.y = point, relativePoint, offsetX, offsetY
    spot.width, spot.height = Core:SafeValue(object:GetWidth()), Core:SafeValue(object:GetHeight())

    -- Only the offsets get rounded on an unknown point or secret or unlaid-out geometry
    local baseLeft, baseBottom, gridLeft, gridBottom, step = GetAnchorBase(object, point, relativeTo, relativePoint)
    if baseLeft and baseBottom and gridLeft and gridBottom then
        -- Snapped apart, as in the sum an offset's float noise picks which way a .5 rounds
        local x = gridLeft - baseLeft + ToPixelGrid(offsetX, step)
        local y = gridBottom - baseBottom + ToPixelGrid(offsetY, step)
        object:SetPoint(point, relativeTo, relativePoint, x, y)
        spot.setX, spot.setY = x, y
    else
        SetPixelPoint(object, point, relativeTo, relativePoint, offsetX, offsetY)
        spot.setX, spot.setY = nil, nil
    end

    -- Each child's snap was worked out against where this was
    local own = children[object]
    if not own then return end

    for child, childSpot in pairs(own) do
        local movable, moved = StillPlaced(child, object, childSpot)
        if moved then
            own[child] = nil
        elseif movable then
            SetGridPoint(child, childSpot.point, object, childSpot.relativePoint, childSpot.x, childSpot.y)
        end
    end
end

-- Places a region again where its last NCSetGridPoint put it, for after it resized
-- Does nothing while its size is the one it was placed at, unless given a new relativeTo
---@param object Frame|Texture|FontString|MaskTexture
---@param relativeTo Frame? hang it off this frame instead, at the same points and offsets
local function RefreshGridPoint(object, relativeTo)
    local parent = parentOf[object]
    local spot = parent and children[parent] and children[parent][object]
    if not spot then return end

    local width, height = Core:SafeValue(object:GetWidth()), Core:SafeValue(object:GetHeight())
    if not relativeTo and width and width == spot.width and height == spot.height then return end

    local movable, moved = StillPlaced(object, parent, spot)
    if moved then
        children[parent][object] = nil
    end
    if not movable then return end

    SetGridPoint(object, spot.point, relativeTo or parent, spot.relativePoint, spot.x, spot.y)
end

-- Exports --

-- What InjectAPI puts on every region as the NC methods
local methods = Core.FrameMethods
methods.NCDisablePixelSnap = SetPixelSnap
methods.NCSetSize = SetPixelSize
methods.NCSetWidth = SetPixelWidth
methods.NCSetHeight = SetPixelHeight
methods.NCSetPoint = SetPixelPoint
methods.NCSetInside = SetPixelInside
methods.NCSetTextInsets = SetPixelTextInsets
methods.NCSetDiagonal = SetPixelDiagonal
methods.NCSetGridPoint = SetGridPoint
methods.NCRefreshGridPoint = RefreshGridPoint

-- The grid values and number maths, as placing a region goes through the NC methods
Pixel.ToPixelGrid = ToPixelGrid
Pixel.GetStep = GetStep
Pixel.ToTenths = ToTenths
Pixel.StepOffset = StepOffset
Pixel.PixelStepper = PixelStepper
Pixel.CenterOffset = CenterOffset
Pixel.SplitLength = SplitLength
Pixel.GetMult = GetMult
Pixel.GetPerfectPixel = GetPerfectPixel
Pixel.GetBestPixelSize = GetBestPixelSize
Pixel.POINT_FRACTION = POINT_FRACTION
Pixel.GetAnchorBase = GetAnchorBase
Core.Pixel = Pixel

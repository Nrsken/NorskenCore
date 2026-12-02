---@class NorskenCore
local Core = select(2, ...)
local CenterOffset = Core.Pixel.CenterOffset

local CreateObjectPool = CreateObjectPool
local CreateFrame = CreateFrame
local format = string.format
local tinsert = table.insert
local tremove = table.remove
local UIParent = UIParent
local floor = math.floor
local sort = table.sort
local wipe = table.wipe
local ipairs = ipairs
local select = select
local max = math.max
local min = math.min
local error = error
local Mixin = Mixin
local pairs = pairs
local type = type
local _G = _G

local GROW_POINTS = {
    DOWN = { CENTER = 'TOP', LEFT = 'TOPLEFT', RIGHT = 'TOPRIGHT', },
    UP = { CENTER = 'BOTTOM', LEFT = 'BOTTOMLEFT', RIGHT = 'BOTTOMRIGHT' },
    RIGHT = { CENTER = 'LEFT', TOP = 'TOPLEFT', BOTTOM = 'BOTTOMLEFT' },
    LEFT = { CENTER = 'RIGHT', TOP = 'TOPRIGHT', BOTTOM = 'BOTTOMRIGHT' },
    VERTICAL = { CENTER = 'CENTER', LEFT = 'LEFT', RIGHT = 'RIGHT' },
    HORIZONTAL = { CENTER = 'CENTER', TOP = 'TOP', BOTTOM = 'BOTTOM' },
}

---@type table<string, NorskenCore.DynamicGroupGrower>
local growers = {}

---@class NorskenCore.DynamicGroup
---@field onLayout fun(group: NorskenCore.DynamicGroup)? runs after every layout pass
local GroupMixin = {}

-- Growers --

local LINEAR_DIRS = {
    RIGHT = { horizontal = true, sign = 1, },
    LEFT = { horizontal = true, sign = -1, },
    UP = { horizontal = false, sign = 1, },
    DOWN = { horizontal = false, sign = -1, },
}

---@param grow string
---@return fun(config: NorskenCore.DynamicGroupConfig): string
local function ResolveAlignPoint(grow)
    return function(config)
        local points = GROW_POINTS[grow]
        return points[config.Align] or points.CENTER
    end
end

---@param dir { horizontal: boolean, sign: number }
local function LinearFactory(dir)
    return function(config)
        local spacing = config.Spacing or 1
        return function(positions, active, numVisible)
            local main, cross = 0, 0
            for i = 1, numVisible do
                local rec = active[i]
                local mainDim = dir.horizontal and rec.width or rec.height
                local crossDim = dir.horizontal and rec.height or rec.width
                if dir.horizontal then
                    positions[rec] = { main * dir.sign, 0 }
                else
                    positions[rec] = { 0, main * dir.sign }
                end
                main = main + mainDim + spacing
                if crossDim > cross then
                    cross = crossDim
                end
            end
            local total = numVisible > 0 and (main - spacing) or 0
            if dir.horizontal then
                return total, cross
            end
            return cross, total
        end
    end
end

-- From the group's top left, as offsets from its middle put an odd row on a half pixel
---@param horizontal boolean
local function CenteredFactory(horizontal)
    return function(config)
        local spacing = config.Spacing or 1
        local align = config.Align
        local near = horizontal and 'TOP' or 'LEFT'
        local far = horizontal and 'BOTTOM' or 'RIGHT'
        local minWidth = config.MinWidth or 1
        local minHeight = config.MinHeight or 1
        local minMain = horizontal and minWidth or minHeight
        local minCross = horizontal and minHeight or minWidth
        return function(positions, active, numVisible)
            local total, cross = 0, 0
            for i = 1, numVisible do
                local rec = active[i]
                total = total + (horizontal and rec.width or rec.height)
                local crossDim = horizontal and rec.height or rec.width
                if crossDim > cross then
                    cross = crossDim
                end
            end
            if numVisible > 0 then
                total = total + (numVisible - 1) * spacing
            end

            -- The group takes at least its minimum size, which the row centres in
            local cursor = CenterOffset(max(total, minMain), total)
            local crossSize = max(cross, minCross)
            for i = 1, numVisible do
                local rec = active[i]
                local size = horizontal and rec.height or rec.width
                local across = 0
                if align == far then
                    across = crossSize - size
                elseif align ~= near then
                    across = CenterOffset(crossSize, size)
                end
                if horizontal then
                    positions[rec] = { cursor, -across }
                    cursor = cursor + rec.width + spacing
                else
                    positions[rec] = { across, -cursor }
                    cursor = cursor + rec.height + spacing
                end
            end
            if horizontal then
                return total, cross
            end
            return cross, total
        end
    end
end

---Parse a grid type string into its row/column orientation, axis signs and anchor point
---@param gridType string|nil
---@return boolean rowFirst, number xSign, number ySign, string point
function Core:ParseGridType(gridType)
    gridType = type(gridType) == 'string' and gridType:upper() or 'RD'
    local c1, c2 = gridType:sub(1, 1), gridType:sub(2, 2)
    local horiz = (c1 == 'R' or c1 == 'L') and c1 or ((c2 == 'R' or c2 == 'L') and c2)
    local vert = (c1 == 'U' or c1 == 'D') and c1 or ((c2 == 'U' or c2 == 'D') and c2)
    if not horiz or not vert then
        c1, horiz, vert = 'R', 'R', 'D'
    end
    local rowFirst = c1 == 'R' or c1 == 'L'
    local xSign = horiz == 'R' and 1 or -1
    local ySign = vert == 'U' and 1 or -1
    local point = (vert == 'D' and 'TOP' or 'BOTTOM') .. (horiz == 'R' and 'LEFT' or 'RIGHT')
    return rowFirst, xSign, ySign, point
end

---@param config NorskenCore.DynamicGroupConfig
local function GridFactory(config)
    local spacing = config.Spacing or 1
    local rowSpacing = config.RowSpacing or spacing
    local gridWidth = max(1, floor(config.GridWidth or 5))
    local rowFirst, xSign, ySign = Core:ParseGridType(config.GridType)

    return function(positions, active, numVisible)
        local primary, secondary = 0, 0
        local runMax, count = 0, 0
        local maxPrimary = 0
        for i = 1, numVisible do
            local rec = active[i]
            local primaryDim = rowFirst and rec.width or rec.height
            local secondaryDim = rowFirst and rec.height or rec.width
            if rowFirst then
                positions[rec] = { primary * xSign, secondary * ySign }
            else
                positions[rec] = { secondary * xSign, primary * ySign }
            end
            if primary + primaryDim > maxPrimary then
                maxPrimary = primary + primaryDim
            end
            if secondaryDim > runMax then
                runMax = secondaryDim
            end
            count = count + 1
            if count >= gridWidth and i < numVisible then
                count, primary = 0, 0
                secondary = secondary + runMax + rowSpacing
                runMax = 0
            else
                primary = primary + primaryDim + spacing
            end
        end
        local totalSecondary = secondary + runMax
        if rowFirst then
            return maxPrimary, totalSecondary
        end
        return totalSecondary, maxPrimary
    end
end

growers.RIGHT = {
    point = ResolveAlignPoint('RIGHT'),
    factory = LinearFactory(LINEAR_DIRS.RIGHT),
}
growers.LEFT = {
    point = ResolveAlignPoint('LEFT'),
    factory = LinearFactory(LINEAR_DIRS.LEFT),
}
growers.UP = {
    point = ResolveAlignPoint('UP'),
    factory = LinearFactory(LINEAR_DIRS.UP),
}
growers.DOWN = {
    point = ResolveAlignPoint('DOWN'),
    factory = LinearFactory(LINEAR_DIRS.DOWN),
}
growers.HORIZONTAL = {
    point = ResolveAlignPoint('HORIZONTAL'),
    childPoint = 'TOPLEFT',
    factory = CenteredFactory(true),
}
growers.VERTICAL = {
    point = ResolveAlignPoint('VERTICAL'),
    childPoint = 'TOPLEFT',
    factory = CenteredFactory(false),
}
growers.GRID = {
    point = function(config)
        local point = select(4, Core:ParseGridType(config.GridType))
        return point
    end,
    factory = GridFactory,
}

-- The built-in ones in the order the options list them in
Core.GROW_TYPES = { 'DOWN', 'UP', 'RIGHT', 'LEFT', 'HORIZONTAL', 'VERTICAL', 'GRID' }

---Register a custom grow type entry
---@param growType string
---@param entry NorskenCore.DynamicGroupGrower
function Core:RegisterDynamicGroupGrower(growType, entry)
    growers[growType] = entry
end

---Whether a grow type has a grower, built in or registered
---@param growType any a saved value, so maybe not a string
---@return boolean
function Core:HasDynamicGroupGrower(growType)
    return growType ~= nil and growers[growType] ~= nil
end

-- Sorting --

-- By order, then attach index
---@param a NorskenCore.DynamicGroupChildRecord
---@param b NorskenCore.DynamicGroupChildRecord
---@return boolean
local function DefaultCompare(a, b)
    if a.order ~= b.order then
        return a.order < b.order
    end
    return a.index < b.index
end

-- Ties under a caller's comparator fall back to order, so every sort comes out the same
local function WrapComparator(fn)
    return function(a, b)
        if fn(a, b) then
            return true
        end
        if fn(b, a) then
            return false
        end
        return DefaultCompare(a, b)
    end
end

-- Layout pipeline --

---@param group NorskenCore.DynamicGroup
local function PositionChildren(group)
    local config = group._config
    local numVisible = #group._active
    if config.UseLimit then
        numVisible = min(numVisible, config.Limit or 5)
    end

    local positions = wipe(group._positions)
    local width, height = group._growFunc(positions, group._active, numVisible)
    group._contentW, group._contentH = width, height

    local point = group._childPoint
    for _, rec in ipairs(group._active) do
        local controlPoint = rec.controlPoint
        local pos = positions[rec]
        if pos then
            controlPoint:NCSetSize(max(rec.width, 1), max(rec.height, 1))
            controlPoint:ClearAllPoints()
            controlPoint:NCSetPoint(point, group, point, pos[1], pos[2])
            controlPoint:Show()
        else
            controlPoint:Hide()
        end
    end

    group:NCSetSize(max(width, config.MinWidth or 1), max(height, config.MinHeight or 1))
    -- The grid snap was worked out for the old size
    group:NCRefreshGridPoint()
end

---@param group NorskenCore.DynamicGroup
local function RunLayout(group)
    if group._needSort then
        sort(group._active, group._comparator or DefaultCompare)
        group._needSort = false
    end
    group._needPosition = false
    PositionChildren(group)
    if group.onLayout then
        group.onLayout(group)
    end
end

---@param group NorskenCore.DynamicGroup
---@param needSort boolean?
local function MarkDirty(group, needSort)
    if needSort then
        group._needSort = true
    end
    group._needPosition = true

    -- Resume lays out what piled up while suspended
    if group._suspend > 0 then return end

    group:NCScheduleUpdate()
end

---@param group NorskenCore.DynamicGroup
---@param childOrKey Frame|string
---@return NorskenCore.DynamicGroupChildRecord?
local function ResolveRecord(group, childOrKey)
    if type(childOrKey) == 'table' then
        return group._byChild[childOrKey]
    end
    return group._byKey[childOrKey]
end

-- Public API --

---Attach a child frame to the group, laid out only once ActivateChild is called
---@param child Frame
---@param key? string keyed lookup handle for the other methods
---@param order? number sort priority (default = attach sequence)
function GroupMixin:AttachChild(child, key, order)
    if self._byChild[child] then return end

    if key ~= nil and self._byKey[key] then
        error(format('DynamicGroup: key already in use: %s', key), 2)
    end

    self._counter = self._counter + 1
    local controlPoint = self._pool:Acquire()

    local rec = {
        child = child,
        key = key or false,
        order = order or self._counter,
        index = self._counter,
        width = child:GetWidth(),
        height = child:GetHeight(),
        controlPoint = controlPoint,
        active = false,
    }

    child:SetParent(controlPoint)
    child:ClearAllPoints()
    child:NCSetPoint('CENTER', controlPoint, 'CENTER')

    tinsert(self._children, rec)
    self._byChild[child] = rec
    if key ~= nil then
        self._byKey[key] = rec
    end
end

---Detach a child frame from the group, which takes it out of the layout and hides it
---@param childOrKey Frame|string
function GroupMixin:DetachChild(childOrKey)
    local rec = ResolveRecord(self, childOrKey)
    if not rec then return end

    if rec.active then
        self:DeactivateChild(childOrKey)
    end

    local child = rec.child
    child:ClearAllPoints()
    child:SetParent(Core.HiddenFrame)
    self._pool:Release(rec.controlPoint)

    self._byChild[child] = nil
    if rec.key then
        self._byKey[rec.key] = nil
    end
    for i, entry in ipairs(self._children) do
        if entry == rec then
            tremove(self._children, i)
            break
        end
    end
end

---Activate a child and include it in the layout
---@param childOrKey Frame|string
function GroupMixin:ActivateChild(childOrKey)
    local rec = ResolveRecord(self, childOrKey)
    if not rec or rec.active then return end

    rec.active = true
    rec.controlPoint:ClearAllPoints()
    tinsert(self._active, rec)
    MarkDirty(self, true)
end

---Deactivate a child and remove it from the layout
---@param childOrKey Frame|string
function GroupMixin:DeactivateChild(childOrKey)
    local rec = ResolveRecord(self, childOrKey)
    if not rec or not rec.active then return end

    rec.active = false
    rec.controlPoint:Hide()
    for i, entry in ipairs(self._active) do
        if entry == rec then
            tremove(self._active, i)
            break
        end
    end
    MarkDirty(self)
end

---Whether a child is currently active in the layout
---@param childOrKey Frame|string
---@return boolean
function GroupMixin:IsChildActive(childOrKey)
    local rec = ResolveRecord(self, childOrKey)
    return rec ~= nil and rec.active
end

---Get a child frame by its keyed handle
---@param key string
---@return Frame?
function GroupMixin:GetChild(key)
    local rec = self._byKey[key]
    return rec and rec.child
end

---Update a child's sort priority
---@param childOrKey Frame|string
---@param order number
function GroupMixin:SetChildOrder(childOrKey, order)
    local rec = ResolveRecord(self, childOrKey)
    if not rec or rec.order == order then return end

    rec.order = order
    if rec.active then
        MarkDirty(self, true)
    end
end

---Tell the group a child was resized, reading the size off the child when none is passed
---@param childOrKey Frame|string
---@param w? number
---@param h? number
function GroupMixin:NotifyChildResized(childOrKey, w, h)
    local rec = ResolveRecord(self, childOrKey)
    if not rec then return end

    rec.width = w or rec.child:GetWidth()
    rec.height = h or rec.child:GetHeight()
    if rec.active then
        MarkDirty(self)
    end
end

---Set a custom comparator function for sorting active children
---@param fn? NorskenCore.DynamicGroupComparator
function GroupMixin:SetSortComparator(fn)
    self._comparator = fn and WrapComparator(fn) or nil
    MarkDirty(self, true)
end

---Set the layout configuration for the group
---@param config NorskenCore.DynamicGroupConfig
function GroupMixin:SetConfig(config)
    self._config = config

    local entry = growers[config.Grow] or growers.DOWN
    self._growFunc = entry.factory(config)
    local point = entry.point
    if type(point) == 'function' then
        self._growPoint = point(config)
    else
        self._growPoint = point
    end
    self._childPoint = entry.childPoint or self._growPoint

    self._comparator = config.Comparator and WrapComparator(config.Comparator) or nil
    MarkDirty(self, true)
end

---Set the most active children to position, nil for no limit
---@param limit? number
function GroupMixin:SetLimit(limit)
    self._config.UseLimit = limit ~= nil
    self._config.Limit = limit
    MarkDirty(self)
end

---Force an immediate layout pass, bypassing any scheduled update
function GroupMixin:ForceLayout()
    self._needSort = true
    RunLayout(self)
end

---Lay the group out on the next frame, unless it's suspended
function GroupMixin:ScheduleLayout()
    MarkDirty(self)
end

---Suspend layout updates
function GroupMixin:Suspend()
    self._suspend = self._suspend + 1
end

---Resume layout updates, laying out what changed once the last Suspend is resumed
function GroupMixin:Resume()
    if self._suspend > 0 then
        self._suspend = self._suspend - 1
    end
    if self._suspend == 0 and (self._needSort or self._needPosition) then
        self:NCScheduleUpdate()
    end
end

---Iterate the active children in layout order, as i, child, record
---@return fun(): number?, Frame?, NorskenCore.DynamicGroupChildRecord?
function GroupMixin:IterateActive()
    local i = 0
    return function()
        i = i + 1
        local rec = self._active[i]
        if rec then
            return i, rec.child, rec
        end
    end
end

---Iterate all attached children in attach order, as i, child, record
---@return fun(): number?, Frame?, NorskenCore.DynamicGroupChildRecord?
function GroupMixin:IterateChildren()
    local i = 0
    return function()
        i = i + 1
        local rec = self._children[i]
        if rec then
            return i, rec.child, rec
        end
    end
end

---Get the current content size of the group, the bounding box of all active children
---@return number width, number height
function GroupMixin:GetContentSize()
    return self._contentW, self._contentH
end

---The control points at the left and right ends of the laid out children
---as the group's own edges are snapped apart from them
---@return Frame? left, Frame? right
function GroupMixin:GetHorizontalEnds()
    local point = self._childPoint
    local shift = point:find('LEFT') and 0 or point:find('RIGHT') and 1 or 0.5
    local left, right, minX, maxX
    for rec, pos in pairs(self._positions) do
        local x = pos[1] - rec.width * shift
        if not minX or x < minX then
            minX, left = x, rec.controlPoint
        end
        if not maxX or x + rec.width > maxX then
            maxX, right = x + rec.width, rec.controlPoint
        end
    end
    return left, right
end

---Resolve the anchor point for a grow type
---@param grow string
---@return string|nil
function GroupMixin:GetResolvedAnchor(grow)
    if grow == 'GRID' then
        local point = select(4, Core:ParseGridType(self._config.GridType))
        return point
    end
    local points = GROW_POINTS[grow]
    return points and points.CENTER
end

---Update the group's position from its settings and an optional grow direction
---@param source NorskenCore.PositionedSettings
---@param grow string
---@param extraX? number added to the saved offset, not stored
---@param extraY? number
function GroupMixin:UpdateGroupPosition(source, grow, extraX, extraY)
    local posConfig = source.Position

    -- A picked frame that doesn't exist yet leaves the group on UIParent
    local parent = UIParent
    if source.anchorFrameType == 'SELECTFRAME' and source.ParentFrame then
        parent = _G[source.ParentFrame] or UIParent
    end

    local point = posConfig.SelfPoint or self:GetResolvedAnchor(grow)
    local x, y = posConfig.XOffset + (extraX or 0), posConfig.YOffset + (extraY or 0)
    self:ClearAllPoints()
    self:NCSetGridPoint(point, parent, posConfig.AnchorTo, x, y)
    self:SetFrameStrata(source.Strata or 'MEDIUM')
end

-- Constructor --

---Create a new DynamicGroup frame, laid out DOWN until its owner calls SetConfig
---@param name? string global frame name
---@param parent? Frame defaults to UIParent
---@return NorskenCore.DynamicGroup
function Core:CreateDynamicGroup(name, parent)
    ---@class NorskenCore.DynamicGroup
    local group = CreateFrame('Frame', name, parent or UIParent)
    Mixin(group, GroupMixin)

    group._children = {}
    group._byKey = {}
    group._byChild = {}
    group._active = {}
    group._positions = {}
    group._suspend = 0
    group._counter = 0
    group._contentW, group._contentH = 0, 0

    group._pool = CreateObjectPool(function()
        local controlPoint = CreateFrame('Frame', nil, group)
        controlPoint:Hide()
        return controlPoint
    end, function(_, controlPoint)
        controlPoint:Hide()
        controlPoint:ClearAllPoints()
    end)

    group:NCSetScheduledUpdate(function()
        if group._needSort or group._needPosition then
            RunLayout(group)
        end
    end)

    group:SetConfig({ Grow = 'DOWN' })
    group:ForceLayout()

    return group
end

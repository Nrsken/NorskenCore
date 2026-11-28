---@class NorskenCore
local Core = select(2, ...)

local floor = math.floor
local ceil = math.ceil
local max = math.max
local min = math.min

local AuraContainerSortDirection = AuraContainerSortDirection
local AuraContainerSortMethod = AuraContainerSortMethod
local FlowLayoutAxis = AnchorUtil.FlowLayoutAxis
local FlowDirection = AnchorUtil.FlowDirection

-- Each other Grow as the first letter of a Grid Fill, so one parser reads them all
local GROW_FILL = {
    RIGHT = 'R',
    LEFT = 'L',
    HORIZONTAL = 'R',
    DOWN = 'D',
    UP = 'U',
    VERTICAL = 'D'
}

---The flow layout a dynamic group's Layout asks for, so an aura group grows like one
---@param layout NorskenCore.DynamicGroupConfig
---@param width number one button's width
---@param height number one button's height
---@return NorskenCore.AuraContainerConfig flow the container config's layout keys
function Core:ResolveAuraFlow(layout, width, height)
    local grow = layout.Grow
    local grid = grow == 'GRID'
    local fill = layout.GridType
    if not grid then
        local first = GROW_FILL[grow] or 'D' -- A dynamic group's default
        if first == 'R' or first == 'L' then
            fill = first .. (layout.Align == 'BOTTOM' and 'U' or 'D')
        else
            fill = first .. (layout.Align == 'RIGHT' and 'L' or 'R')
        end
    end
    local rowFirst, xSign, ySign, corner = Core:ParseGridType(fill)

    -- The container sizes itself to its auras, so a centre anchor keeps them centred
    local centred = grow == 'HORIZONTAL' or grow == 'VERTICAL'
    local alignCentre = not grid and (layout.Align or 'CENTER') == 'CENTER'
    local centreV = rowFirst and alignCentre or not rowFirst and centred
    local centreH = rowFirst and centred or not rowFirst and alignCentre
    local pointV = centreV and '' or (ySign > 0 and 'BOTTOM' or 'TOP')
    local pointH = centreH and '' or (xSign > 0 and 'LEFT' or 'RIGHT')
    local containerPoint = pointV .. pointH

    local spacing = layout.Spacing or 1
    local maximumLineSize
    if grid then
        maximumLineSize = (layout.GridWidth or 5) * ((rowFirst and width or height) + spacing)
    end

    return {
        layoutAxis = rowFirst and FlowLayoutAxis.Horizontal or FlowLayoutAxis.Vertical,
        anchorPoint = corner,
        containerPoint = containerPoint ~= '' and containerPoint or 'CENTER',
        horizontalGrowthDirection = xSign > 0 and FlowDirection.Right or FlowDirection.Left,
        verticalGrowthDirection = ySign > 0 and FlowDirection.Up or FlowDirection.Down,
        elementSpacing = spacing,
        lineSpacing = grid and layout.RowSpacing or spacing,
        maximumLineSize = maximumLineSize,
    }
end

---How a count of buttons falls into lines, the way the native flow layout wraps them
---@param config NorskenCore.AuraContainerConfig a group's, from GetAuraGroupConfig
---@param count number most buttons that can be placed
---@return number width
---@return number height
---@return number perLine
---@return number lines
function Core:GetAuraGridSize(config, count)
    count = max(1, count)
    local width, height = config.width, config.height
    local spacing, lineSpacing = config.elementSpacing, config.lineSpacing
    local vertical = config.layoutAxis == FlowLayoutAxis.Vertical
    local primary, cross = width, height
    if vertical then
        primary, cross = height, width
    end

    local perLine = count
    if config.maximumLineSize then
        perLine = max(1, floor((config.maximumLineSize + spacing) / (primary + spacing)))
    end
    local lines = ceil(count / perLine)
    local along = min(perLine, count)

    local primarySize = along * primary + (along - 1) * spacing
    local crossSize = lines * cross + (lines - 1) * lineSpacing
    if vertical then
        return crossSize, primarySize, perLine, lines
    end
    return primarySize, crossSize, perLine, lines
end

---An aura group's container config, grown like a dynamic group with the same Layout
---@param db NorskenCore.AuraGroupSettings
---@param style NorskenCore.IconStyle read through its template
---@return NorskenCore.AuraContainerConfig
function Core:GetAuraGroupConfig(db, style)
    local config = Core:ResolveAuraFlow(db.Layout, style.Width, style.Height)
    config.width, config.height = style.Width, style.Height
    -- Else the layout reads each button's size, which a restyle changes after it ran
    config.elementWidth, config.elementHeight = style.Width, style.Height
    config.maxFrameCount = db.maxFrameCount
    config.sortMethod = AuraContainerSortMethod[db.sortMethod]
    config.sortDirection = AuraContainerSortDirection[db.sortDirection]
    return config
end

---Most auras an aura group can put on screen, one group per trigger
---@param db NorskenCore.AuraGroupSettings
---@return number
function Core:GetAuraPreviewCount(db)
    return min(db.maxFrameCount * Core:CountTriggerBranches(db.Trigger), db.previewLimit)
end

---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin

--[[
# Pool

Every widget comes from a pool per type and goes back to it, as a frame is never destroyed and
pages built fresh on each visit would leak for the session. The contract is in kaji.md

## Example

Kaji:RegisterWidgetType('Button', function(gui)
    return CreateFrame('Button', nil, gui._poolHost)
end)
]]

local CreateFrame = CreateFrame
local tostring = tostring
local UIParent = UIParent
local error = error
local next = next

local WidgetRegistry = {}

-- Registry --

---Registers a widget constructor, which takes the instance and returns a blank widget
---@param widgetType string
---@param constructor fun(gui: KajiGUIInstance): table
function Kaji:RegisterWidgetType(widgetType, constructor)
    WidgetRegistry[widgetType] = constructor
end

---Whether a widget is still on the acquisition it was on when this was called
---@param widget table
---@return fun(): boolean
function Kaji.Generation(widget)
    local generation = widget._generation
    return function() return widget._generation == generation end
end

-- Pool --

---Sets up the per-instance pool state, called from Kaji:New
function InstanceMixin:_InitPool()
    self._pools = {} -- [widgetType] = { [widget] = true }, released and parked
    self._acquired = {} -- [widget] = widgetType, currently in use

    -- Parked under a hidden frame rather than orphaned, so they stay reachable and hidden
    -- and cost nothing to draw
    self._poolHost = CreateFrame('Frame', nil, UIParent)
    self._poolHost:Hide()
end

---Takes a widget of the given type from the pool, building one if the pool is empty
---@param widgetType string
---@return table widget
function InstanceMixin:AcquireWidget(widgetType)
    local constructor = WidgetRegistry[widgetType]
    if not constructor then
        error("Attempt to acquire unknown widget type '" .. tostring(widgetType) .. "'", 2)
    end

    local pool = self._pools[widgetType]
    if not pool then
        pool = {}
        self._pools[widgetType] = pool
    end

    local widget = next(pool)
    if widget then
        pool[widget] = nil
    else
        widget = constructor(self)
        widget._widgetType = widgetType
        widget._generation = 0
    end

    self._acquired[widget] = widgetType
    return widget
end

---Acquires a widget and configures it, the single path behind every public Create*
---@param widgetType string
---@param parent Frame
---@param label? string
---@param config? table
---@return table widget
function InstanceMixin:BuildWidget(widgetType, parent, label, config)
    local widget = self:AcquireWidget(widgetType)
    widget:OnAcquire(parent, label, config or {})
    return widget
end

---Returns a widget to its pool, a widget not acquired is left alone
---so a container can release its children without tracking which it already handed back
---@param widget table
function InstanceMixin:ReleaseWidget(widget)
    local widgetType = widget and self._acquired[widget]
    if not widgetType then return end

    -- Cleared first so a re-entrant release from OnRelease (a container releasing a
    -- child that points back at it) terminates instead of recursing
    self._acquired[widget] = nil
    widget._generation = (widget._generation or 0) + 1

    if widget.OnRelease then
        widget:OnRelease()
    end

    widget:ClearAllPoints()
    widget:Hide()
    widget:SetParent(self._poolHost)

    self._pools[widgetType][widget] = true
end

---Releases every widget in a list and empties it
---Containers use it on their children, which makes release recurse down a card
---@param widgets table[]
function InstanceMixin:ReleaseAll(widgets)
    if not widgets then return end
    for i = #widgets, 1, -1 do
        self:ReleaseWidget(widgets[i])
        widgets[i] = nil
    end
end

---@class NorskenCore
local Core = select(2, ...)
local Animations = Core.Animations
local Pixel = Core.Pixel
local ToTenths = Pixel.ToTenths
-- One system for every addon, each handle reads this table through __index
-- So state goes on Anchors itself, on self it would land on that one handle
---@class NorskenCore.Anchors
local Anchors = {}

--[[
The shared table, what an anchor saves and how one registers + each addon's handle
]]

local setmetatable = setmetatable
local format = string.format
local ipairs = ipairs
local error = error
local pairs = pairs
local type = type

local After = C_Timer.After

Anchors.isActive = false
Anchors.registry = {}
Anchors.overlays = {}

-- Groups lay out on the next frame, the boxes around them read that layout
local LAYOUT_SETTLE_DELAY = 0.1
local FADE_DURATION = 0.25

local addons = {}

-- Named frames, so one per key is reused
local spareOverlays = {}

---@param frame Frame
---@param duration? number defaults to FADE_DURATION
---@param onHidden fun(frame: Frame)? runs when a fade out has hidden the frame
---@return fun(toAlpha: number)
local function CreateFader(frame, duration, onHidden)
    -- An Alpha animation reads back the resting alpha, not the one on screen
    local target
    local animate, setCurrent = Animations:CreateColorAnimator(frame, function(_, _, _, alpha)
        frame:SetAlpha(alpha)
        -- A fade in starts at 0 too
        if alpha == 0 and target == 0 then
            frame:Hide()
            if onHidden then
                onHidden(frame)
            end
        end
    end, { 0, 0, 0, frame:GetAlpha() }, duration or FADE_DURATION)

    return function(toAlpha)
        if not frame:IsShown() then
            if toAlpha == 0 then return end

            frame:SetAlpha(0)
            setCurrent(0, 0, 0, 0)
            frame:Show()
        end
        target = toAlpha
        animate(0, 0, 0, toAlpha)
    end
end

-- Descriptor resolution --

-- Resolves a descriptor field that may be a literal or a function of the module
---@param value any
---@param aceModule table
---@return any
local function Resolve(value, aceModule)
    if type(value) == 'function' then
        return value(aceModule)
    end
    return value
end

-- The table the offsets live in, matching PositionCard's getPositionTable
---@param entry NorskenCore.AnchorEntry
---@return table? posTable
---@return table? db
local function GetTables(entry)
    -- Read live, as modules reassign self.db in UpdateDB on a profile switch
    local db
    if entry.db ~= nil then
        db = Resolve(entry.db, entry.module)
    else
        db = entry.module.db
    end
    if not db then return end

    return db[Resolve(entry.positionKey, entry.module)], db
end

-- Reads an offset as PositionCard does, the position table first, then the db root, then 0
---@param entry NorskenCore.AnchorEntry
---@param key string
---@return number
local function ReadOffset(entry, key)
    local posTable, db = GetTables(entry)
    if posTable and posTable[key] ~= nil then
        return posTable[key]
    elseif db and db[key] ~= nil then
        return db[key]
    end
    return 0
end

---@param key string
---@return number x
---@return number y
function Anchors:GetOffsets(key)
    local entry = Anchors.registry[key]
    if not entry then
        return 0, 0
    end
    return ReadOffset(entry, entry.xKey), ReadOffset(entry, entry.yKey)
end

-- A drag or nudge only moved the frame
---@param aceModule AceModule
local function ApplyPosition(aceModule)
    aceModule:ApplySettings(Core.Enum.Apply.Position)
end

-- The module and every view of its position, its box, popup and settings sliders
---@param key string
local function Reapply(key)
    local entry = Anchors.registry[key]
    local apply = entry.apply
    if type(apply) == 'function' then
        apply(entry.module)
    else
        entry.module[apply](entry.module)
    end

    -- A box out of view or a closed session stays off its display
    After(0, function()
        local overlay = Anchors.overlays[key]
        if Anchors.isActive and overlay and overlay:IsShown() then
            Anchors:UpdateOverlay(key)
        end
        Anchors:UpdateMarkers()
        -- Snapped against the box, so only once the box has moved
        Anchors:UpdatePopup()
        Anchors:UpdateUndoAll()
    end)

    local addon = entry.addon
    if addon.GUI and addon.GUIFrame and addon.GUIFrame:IsShown() then
        addon.GUI:RefreshPositionCards()
    end
end

---Writes both offsets and re-applies the module
---@param key string
---@param x number
---@param y number
function Anchors:SetOffsets(key, x, y)
    local entry = Anchors.registry[key]
    if not entry then return end

    local posTable, db = GetTables(entry)
    local target = posTable or db
    if not target then return end

    target[entry.xKey] = ToTenths(x)
    target[entry.yKey] = ToTenths(y)
    Reapply(key)
end

---@param root table
---@param target table
---@param path any[]
---@param depth number
---@return any[]? path the keys from root down to target
local function FindPath(root, target, path, depth)
    if root == target then
        return path
    end
    if depth > 8 then return end

    for key, value in pairs(root) do
        if type(value) == 'table' then
            path[#path + 1] = key
            if FindPath(value, target, path, depth + 1) then
                return path
            end
            path[#path] = nil
        end
    end
end

-- AceDB copies defaults into the profile, so a field set to nil doesn't fall back to them
---@param entry NorskenCore.AnchorEntry
---@return table[]? sources the defaults to read, wildcards after the named key
local function DefaultPosition(entry)
    local namespace = entry.module.namespace
    local defaults = namespace and namespace.defaults and namespace.defaults.profile
    if not defaults then return end

    -- The keys don't change with the profile, so the search runs once
    if entry.defaultPath == nil then
        local posTable = GetTables(entry)
        entry.defaultPath = posTable and FindPath(namespace.profile, posTable, {}, 0) or false
    end
    if not entry.defaultPath then return end

    -- '**' covers every key, '*' only keys the defaults don't name
    local sources = { defaults }
    for _, key in ipairs(entry.defaultPath) do
        local below = {}
        for _, source in ipairs(sources) do
            local named = source[key]
            if type(named) == 'table' then
                below[#below + 1] = named
            elseif type(source['*']) == 'table' then
                below[#below + 1] = source['*']
            end
            if type(source['**']) == 'table' then
                below[#below + 1] = source['**']
            end
        end
        sources = below
    end
    return sources[1] and sources or nil
end

---@param entry NorskenCore.AnchorEntry
---@return Frame?
local function GetEntryFrame(entry)
    return entry.frame or entry.frameName and _G[entry.frameName]
end

-- Its anchor count, nil off secret geometry or on a nameplate, where anchors can't be read
---@param frame Frame
---@return number?
local function NumPoints(frame)
    if Core:IsUnmeasurable(frame) then return nil end

    return Core:SafeValue(frame:GetNumPoints())
end

-- Registration --

-- Whether an anchor belongs in the open view, all of them, one module's or the one box
---@param entry NorskenCore.AnchorEntry
---@return boolean
local function InView(entry)
    if entry.addon ~= Anchors._activeAddon then return false end
    if Anchors.boxKey then
        return entry.key == Anchors.boxKey
    end
    if entry.shown and not entry.shown(entry.module) then return false end
    if Anchors.onlyModule ~= nil and entry.module ~= Anchors.onlyModule then return false end

    -- A view opened for one module ignores the Show group
    local show = Anchors.onlyModule == nil and Core:GetAnchorsSettings().Show[Anchors._activeAddon.shortName]
    return not show or show == 'all' or (entry.groups and entry.groups[show]) == true
end

---@class NorskenCore.AnchorOptions
---@field frame Frame?
---@field frameName string? looked up in _G when there's no frame
---@field db (table|fun(module: table): table)? read live from module.db without it
---@field positionKey (string|fun(module: table): string)?
---@field xKey string?
---@field yKey string?
---@field fromKey string?
---@field toKey string?
---@field apply (string|fun(module: table))? a module method name, ApplySettings(Position) without it
---@field displayName string?
---@field guiPath string?
---@field guiContext (string|table)?
---@field overlayFrame Frame? what the box covers when bigger than what the drag moves
---@field shown (fun(module: table): boolean)? whether it means anything right now
---@field bounds (fun(module: table): number?, number?, number?, number?)? what a handle carries
---@field locked (string|boolean)? something else places it, a string says what
---@field fixedX string? something else places it across but Y nudges, the string says what
---@field groups (string|string[])? the panel's Show groups it's listed under

---Registers a frame as a draggable anchor
---@param aceModule NorskenCore.ModuleBase
---@param key string
---@param frame Frame? module.frame without it
---@param guiPath string? the sidebar item a right-click on its box opens
---@param opts NorskenCore.AnchorOptions?
function Anchors:Register(aceModule, key, frame, guiPath, opts)
    opts = opts or {}
    if type(opts.apply) == 'string' and type(aceModule[opts.apply]) ~= 'function' then
        error(format("Anchors:Register: apply '%s' for anchor '%s' is not a method on the module", opts.apply, key), 2)
    end

    frame = frame or opts.frame or aceModule.frame
    if not frame and not opts.frameName then return end

    local entry = Anchors.registry[key]
    if not entry then
        entry = { key = key }
        Anchors.registry[key] = entry
    end

    entry.addon = self.addon
    entry.module = aceModule
    entry.frame = frame
    entry.frameName = opts.frameName
    entry.db = opts.db
    entry.positionKey = opts.positionKey or 'Position'
    entry.xKey = opts.xKey or 'XOffset'
    entry.yKey = opts.yKey or 'YOffset'
    entry.fromKey = opts.fromKey or 'AnchorFrom'
    entry.toKey = opts.toKey or 'AnchorTo'
    entry.fields = { entry.xKey, entry.yKey, entry.fromKey, entry.toKey }
    entry.defaultPath = nil
    entry.apply = opts.apply or ApplyPosition
    entry.displayName = opts.displayName or (key:gsub('(%l)(%u)', '%1 %2'))
    entry.guiPath = guiPath or opts.guiPath
    entry.guiContext = opts.guiContext
    entry.overlayFrame = opts.overlayFrame
    entry.shown = opts.shown
    -- Left, bottom, right, top in UIParent's units, the box shows that but hangs off the frame
    entry.bounds = opts.bounds
    entry.locked = opts.locked
    entry.fixedX = opts.fixedX

    -- The panel's Show groups it's listed under, one name or several
    local groups = opts.groups
    entry.groups = nil
    if groups then
        entry.groups = {}
        for _, group in ipairs(type(groups) == 'table' and groups or { groups }) do
            entry.groups[group] = true
        end
    end

    if Anchors.isActive and InView(entry) then
        self:CreateOverlay(key)
        -- A box made mid session takes the look its state calls for
        self:RefreshOverlayState(key)
        Anchors._StackOverlays()
        -- A display built again keeps its box
        if key == Anchors.boxKey and Anchors.selectedKey ~= key then
            self:Select(key)
        end
    end
end

---@param key string
function Anchors:Unregister(key)
    local overlay = Anchors.overlays[key]
    if overlay then
        overlay:Hide()
        overlay:ClearAllPoints()
        overlay.entry = nil
        Anchors.overlays[key] = nil
        spareOverlays[key] = overlay
    end

    Anchors.registry[key] = nil
    if Anchors.selectedKey == key then
        self:Select(nil)
    end
end

---An addon's own handle on the anchors, opening on its theme with what it registered
---@param addon table needs GUI, Theme, Print, OpenOptions and PreviewManager
---@return NorskenCore.Anchors
function Core:NewAnchors(addon)
    addons[#addons + 1] = addon
    local handle = setmetatable({ addon = addon }, { __index = Anchors })
    addon.GUI.RegisterCallback(handle, 'ThemeChanged', function()
        if handle:IsActive() then
            handle:RefreshTheme()
        end
    end)
    return handle
end

-- Exports --

Core.Anchors = Anchors
Anchors._LAYOUT_SETTLE_DELAY = LAYOUT_SETTLE_DELAY
Anchors._CreateFader = CreateFader
Anchors._GetTables = GetTables
Anchors._Reapply = Reapply
Anchors._DefaultPosition = DefaultPosition
Anchors._GetEntryFrame = GetEntryFrame
Anchors._NumPoints = NumPoints
Anchors._InView = InView
Anchors._addons = addons
Anchors._spareOverlays = spareOverlays

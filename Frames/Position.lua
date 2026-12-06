---@class NorskenCore
local Core = select(2, ...)
local methods = Core.FrameMethods

local UIParent = UIParent
local pairs = pairs
local next = next
local _G = _G

-- What a frame on its picked frame came off, its own parent
local homes = {} ---@type table<Frame, Frame>
-- Frames whose picked frame doesn't exist yet, until a load on demand addon makes it
local waiting = {} ---@type table<Frame, NorskenCore.PositionedSettings>
local events = Core:EmbedEvents({})

-- A picked frame's own scale is left out, so a frame on it stays UIParent's size
local function MatchUIScale()
    local scale = UIParent:GetScale()
    for frame in pairs(homes) do
        frame:SetScale(scale)
    end
end

-- Take a frame onto its picked frame as parent or back off it, as its settings ask
---@param self Frame
---@param Config NorskenCore.PositionedSettings
---@param home Frame? its parent while not on its picked frame, nil for the one it had before
---@return Frame? picked nil while not on a picked frame or before that frame exists
local function ParentToAnchor(self, Config, home)
    local selected = Config.anchorFrameType == 'SELECTFRAME'
    local picked = selected and _G[Config.ParentFrame] or nil
    if selected and Config.ParentFrame and not picked then
        waiting[self] = Config
        events:RegisterEvent('ADDON_LOADED')
    else
        waiting[self] = nil
    end

    if picked and Config.anchorFrameParent then
        if not homes[self] then
            homes[self] = home or self:GetParent()
            self:SetIgnoreParentScale(true)
            self:SetScale(UIParent:GetScale())
            events:RegisterMessage('NRSKNUI_PIXEL_SCALE_CHANGED', MatchUIScale)
        end
        self:SetParent(picked)
        return picked
    end

    if homes[self] then
        home = home or homes[self]
        self:SetIgnoreParentScale(false)
        self:SetScale(1)
        homes[self] = nil
        if not next(homes) then
            events:UnregisterMessage('NRSKNUI_PIXEL_SCALE_CHANGED')
        end
    end
    if home then
        self:SetParent(home)
    end

    return picked
end

-- Place the frames whose picked frame now exists against it
local function PlaceWaiting()
    for frame, Config in pairs(waiting) do
        local picked = _G[Config.ParentFrame]
        if picked then
            ParentToAnchor(frame, Config)
            frame:NCRefreshGridPoint(picked)
        end
    end
    if not next(waiting) then
        events:UnregisterEvent('ADDON_LOADED')
    end
end

function events:ADDON_LOADED()
    Core:RunWhenSafe(PlaceWaiting)
end

-- Place a frame from a module's saved position, with its anchor, parent and strata
---@param self Frame
---@param Config NorskenCore.PositionedSettings
---@param extraX number? added to the saved offset, not stored
---@param extraY number?
local function ApplyPosition(self, Config, extraX, extraY)
    local position = Config.Position
    local parent = ParentToAnchor(self, Config) or UIParent

    self:ClearAllPoints()
    -- An odd size centred on a point lands on half pixels
    self:NCSetGridPoint(position.AnchorFrom, parent, position.AnchorTo, position.XOffset + (extraX or 0), position.YOffset + (extraY or 0))
    self:SetFrameStrata(Config.Strata or 'MEDIUM')
end

-- Exports --

methods.NCParentToAnchor = ParentToAnchor
methods.NCApplyPosition = ApplyPosition

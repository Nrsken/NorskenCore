---@class NorskenCore
local Core = select(2, ...)
local methods = Core.FrameMethods

local UIParent = UIParent
local _G = _G

-- Place a frame from a module's saved position, with its anchor, parent and strata
---@param self Frame
---@param Config NorskenCore.PositionedSettings
---@param setParent boolean? also reparent to the anchor frame
---@param extraX number? added to the saved offset, not stored
---@param extraY number?
local function ApplyPosition(self, Config, setParent, extraX, extraY)
    local position = Config.Position
    local parent = Config.anchorFrameType == 'SELECTFRAME' and _G[Config.ParentFrame] or UIParent
    if setParent then
        self:SetParent(parent)
    end

    self:ClearAllPoints()
    -- An odd size centred on a point lands on half pixels
    self:NCSetGridPoint(position.AnchorFrom, parent, position.AnchorTo, position.XOffset + (extraX or 0), position.YOffset + (extraY or 0))
    self:SetFrameStrata(Config.Strata or 'MEDIUM')
end

-- Exports --

methods.NCApplyPosition = ApplyPosition

---@class NorskenCore
local Core = select(2, ...)
local methods = Core.FrameMethods
local ToPixelGrid = Core.Pixel.ToPixelGrid
local GetMult = Core.Pixel.GetMult
local GetStep = Core.Pixel.GetStep

local CreateFrame = CreateFrame
local ipairs = ipairs
local Mixin = Mixin

-- Not frame:CreateTexture, as aura preview dummies replace theirs with a pool
local CreateTexture = CreateFrame('Frame').CreateTexture

-- Mixins --

-- Two halves, so bordering a Blizzard frame keeps its own SetBackgroundColor

---@class PublicBackdropMixin : Frame
---@field backdropBackground Texture?
---@field Borders Texture[]?
---@field _backgroundInsetX number?
---@field _backgroundInsetY number?
---@field _borderInset number?

---@type PublicBackdropMixin
local BackgroundMixin = {}

---@type PublicBackdropMixin
local BorderMixin = {}

---@param r number
---@param g number
---@param b number
---@param a? number
function BackgroundMixin:SetBackgroundColor(r, g, b, a)
    local background = self.backdropBackground
    if not background then return end

    if self._backgroundTexture then
        background:SetTexture(self._backgroundTexture)
        background:SetVertexColor(r, g, b, a)
    else
        background:SetColorTexture(r, g, b, a)
        background:SetVertexColor(1, 1, 1, 1)
    end
end

---A nil path goes back to a flat fill
---Applies on the next SetBackgroundColor, so call this first
---@param path string?
function BackgroundMixin:SetBackgroundTexture(path)
    self._backgroundTexture = path
end

---@param r number
---@param g number
---@param b number
---@param a? number
function BorderMixin:SetBorderColor(r, g, b, a)
    if not self.Borders then return end

    for _, edge in ipairs(self.Borders) do
        edge:SetVertexColor(r, g, b, a)
    end
end

---@param db table
function BackgroundMixin:UpdateBackdropFromDB(db)
    if self.backdropBackground then
        local background = Core:GetBackdropColor(db, 'BackgroundColor')
        self:SetBackgroundColor(background[1], background[2], background[3], background[4])
    end
    if self.Borders then
        local border = Core:GetBorderColor(db)
        self:SetBorderColor(border[1], border[2], border[3], border[4])
    end
end

---@param shown boolean
function BackgroundMixin:SetBackdropShown(shown)
    if self.backdropBackground then
        self.backdropBackground:SetShown(shown)
    end
    if self.Borders then
        self:SetBorderShown(shown)
    end
end

---@param shown boolean
function BorderMixin:SetBorderShown(shown)
    if not self.Borders then return end

    for _, edge in ipairs(self.Borders) do
        edge:SetShown(shown)
    end
end

---@param parent Frame
function BorderMixin:SetBorderParent(parent)
    if not self.Borders then return end

    for _, edge in ipairs(self.Borders) do
        edge:SetParent(parent)
    end
end

---@param layer DrawLayer
---@param sublevel number?
function BorderMixin:SetBorderLayer(layer, sublevel)
    if not self.Borders then return end

    for _, edge in ipairs(self.Borders) do
        edge:SetDrawLayer(layer, sublevel)
    end
end

-- Builders --

-- Insets and edges count UIParent's pixels, step units each, so a scaled frame takes its own
---@param frame Frame & PublicBackdropMixin
---@param step number
local function PlaceBackground(frame, step)
    local x = ToPixelGrid(frame._backgroundInsetX) / GetMult() * step
    local y = ToPixelGrid(frame._backgroundInsetY) / GetMult() * step
    local background = frame.backdropBackground
    background:SetPoint('TOPLEFT', frame, 'TOPLEFT', x, -y)
    background:SetPoint('BOTTOMRIGHT', frame, 'BOTTOMRIGHT', -x, y)
end

---@param frame Frame & PublicBackdropMixin
---@param step number
local function PlaceEdges(frame, step)
    local i = ToPixelGrid(frame._borderInset) / GetMult() * step
    local thickness = ToPixelGrid(1) / GetMult() * step
    local top, left, bottom, right = frame.Borders[1], frame.Borders[2], frame.Borders[3], frame.Borders[4]
    top:SetPoint('TOPLEFT', frame, 'TOPLEFT', i, -i)
    top:SetPoint('TOPRIGHT', frame, 'TOPRIGHT', -i, -i)
    top:SetHeight(thickness)
    bottom:SetPoint('BOTTOMLEFT', frame, 'BOTTOMLEFT', i, i)
    bottom:SetPoint('BOTTOMRIGHT', frame, 'BOTTOMRIGHT', -i, i)
    bottom:SetHeight(thickness)
    left:SetWidth(thickness)
    right:SetWidth(thickness)
end

-- The background, 0.8 black until colored and skipped on a frame that has one
---@param frame Frame
---@param inset number? from the frame's edges, default 1 so edges at 0 sit around it
---@param insetY number? vertical inset, default `inset`; negatives sit outside the frame
local function CreateBackdrop(frame, inset, insetY)
    if frame.backdropBackground then return end
    ---@cast frame Frame & PublicBackdropMixin
    Mixin(frame, BackgroundMixin, BorderMixin)

    frame._backgroundInsetX = inset or 1
    frame._backgroundInsetY = insetY or frame._backgroundInsetX
    local background = CreateTexture(frame, nil, 'BACKGROUND')
    background:NCDisablePixelSnap()
    frame.backdropBackground = background
    PlaceBackground(frame, GetMult())
    frame:SetBackgroundColor(0, 0, 0, 0.8)
end

---@param frame Frame
---@param keepPixelSnap boolean?
---@return Texture
local function CreateEdge(frame, keepPixelSnap)
    local edge = CreateTexture(frame, nil, 'OVERLAY')
    edge:SetTexture(Core.WhiteTexture)
    if not keepPixelSnap then
        edge:NCDisablePixelSnap()
    end
    return edge
end

-- Four 1px edges above the frame's art, black until colored and added once per frame
-- Placed by anchors only, so they work on a frame whose size is secret
---@param frame Frame
---@param inset number? from the frame's edges, default 0
---@param keepPixelSnap boolean? for edges on a frame we don't position
local function AddBorders(frame, inset, keepPixelSnap)
    if not frame or frame.Borders then return end
    ---@cast frame Frame & PublicBackdropMixin
    Mixin(frame, BorderMixin)

    local top = CreateEdge(frame, keepPixelSnap)
    local bottom = CreateEdge(frame, keepPixelSnap)

    -- Sides fit between top and bottom, so translucent corners aren't drawn twice
    local left = CreateEdge(frame, keepPixelSnap)
    left:SetPoint('TOPLEFT', top, 'BOTTOMLEFT')
    left:SetPoint('BOTTOMLEFT', bottom, 'TOPLEFT')
    local right = CreateEdge(frame, keepPixelSnap)
    right:SetPoint('TOPRIGHT', top, 'BOTTOMRIGHT')
    right:SetPoint('BOTTOMRIGHT', bottom, 'TOPRIGHT')

    frame.Borders = { top, left, bottom, right }
    frame._borderInset = inset or 0
    PlaceEdges(frame, GetMult())
    frame:SetBorderColor(0, 0, 0, 1)
end

---@param frame Frame
---@return boolean
local function HasBackdrop(frame)
    return frame.backdropBackground ~= nil or frame.Borders ~= nil
end

-- Draw the background inset and edges in the frame's own pixels, after its scale changes
-- Until then a frame with a scale of its own gets them a UIParent pixel thick
---@param frame Frame
local function SnapBackdrop(frame)
    ---@cast frame Frame & PublicBackdropMixin
    local step = GetStep(frame)
    if frame._backgroundInsetX then
        PlaceBackground(frame, step)
    end
    if frame._borderInset then
        PlaceEdges(frame, step)
    end
end

-- Fit to text --

-- Size a backdrop to fit a FontString's widest possible text
---@param self Frame
---@param fontString FontString measured; after a resize it holds the measuring text
---@param text string the exact (possibly coloured) text about to be shown
---@param padX number added to each side
---@param padY number added to each side
---@param force boolean? fit even when the shape is unchanged, after a font or padding edit
---@return boolean resized the caller has to set its text again
local function FitBackdropToText(self, fontString, text, padX, padY, force)
    -- Strip color escapes and mask digits, so two values of the same shape keep one width
    local bare = text:gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')
    local key = (bare:gsub('%d', '#'))
    if key == self._backdropShape and not force then return false end
    self._backdropShape = key

    -- The widest glyph in every digit slot bounds this shape, so it can't overflow
    local worst = (bare:gsub('%d', fontString:GetWidestDigit()))
    fontString:SetText(worst)
    self:NCSetSize(fontString:GetStringWidth() + padX * 2, fontString:GetStringHeight() + padY * 2)
    return true
end

-- Exports --

-- An AuraButton never gets the injected methods, so it takes its backdrop through these
Core.CreateBackdrop = CreateBackdrop
Core.AddBorders = AddBorders

methods.NCCreateBackdrop = CreateBackdrop
methods.NCAddBorders = AddBorders
methods.NCHasBackdrop = HasBackdrop
methods.NCSnapBackdrop = SnapBackdrop
methods.NCFitBackdropToText = FitBackdropToText

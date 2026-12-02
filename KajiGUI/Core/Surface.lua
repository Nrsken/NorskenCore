---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local WHITE = Core.WhiteTexture

--[[
The panel surfaces: grain textures, depth, corner ticks and the list columns' chrome
]]

local CreateColor = CreateColor
local CreateFrame = CreateFrame
local ipairs = ipairs
local min = math.min

-- Surface texture --

local SURFACE_TEXTURE_SIZE = 128

---Tiles the surface one texel per physical pixel, so grain doesn't shimmer
---@param frame Frame
---@param kind? "surface"|"page" picks the theme's Texture and Alpha keys, surface by default
---@return Texture
function InstanceMixin:AddSurfaceTexture(frame, kind)
    local gui = self
    local theme = gui.theme
    kind = kind or 'surface'
    local tex = frame:CreateTexture(nil, 'BACKGROUND', nil, kind == 'page' and 2 or 1)
    tex:SetAllPoints()
    tex:SetTexture(theme[kind .. 'Texture'], 'REPEAT', 'REPEAT')
    tex:SetAlpha(theme[kind .. 'Alpha'])
    tex:NCDisablePixelSnap()

    local function Retile()
        local w, h = frame:GetSize()
        if not w or w <= 0 or not h or h <= 0 then return end

        local step = Core.Pixel.GetStep(frame)
        tex:SetTexCoord(0, w / step / SURFACE_TEXTURE_SIZE, 0, h / step / SURFACE_TEXTURE_SIZE)
    end
    frame:HookScript('OnSizeChanged', Retile)
    Retile()

    return tex
end

---The dark ground a window's columns sit on, with the surface and page grain over it
---@param frame Frame|BackdropTemplate
function InstanceMixin:AddPageGround(frame)
    local gui = self
    gui:SetBackdrop(frame, { bg = 'bgDark' })
    gui:AddSurfaceTexture(frame)
    gui:AddSurfaceTexture(frame, 'page')

    local function Restyle()
        Kaji.RefreshBackdrop(frame)
    end
    Restyle()
    gui.RegisterCallback(frame, 'ThemeChanged', Restyle)
end

-- Depth --

---Fades a light top into the frame's fill so the band reads as raised
---@param frame Frame
---@return Texture
function InstanceMixin:AddTopSheen(frame)
    local gui = self
    local sheen = frame:CreateTexture(nil, 'BACKGROUND', nil, 2)
    sheen:SetAllPoints()
    sheen:SetTexture(WHITE)
    sheen:SetGradient('VERTICAL', CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, gui.theme.sheenAlpha))

    return sheen
end

---A 1px light line just inside a frame's top border, the edge that catches the light
---@param frame Frame
---@param layer? DrawLayer defaults to ARTWORK
---@return Texture
function InstanceMixin:AddTopHighlight(frame, layer)
    local gui = self
    local theme = gui.theme

    local line = frame:CreateTexture(nil, layer or 'ARTWORK')
    line:NCSetHeight(theme.borderSize)
    line:NCSetPoint('TOPLEFT', frame, 'TOPLEFT', theme.borderSize, -theme.borderSize)
    line:NCSetPoint('TOPRIGHT', frame, 'TOPRIGHT', -theme.borderSize, -theme.borderSize)
    line:NCDisablePixelSnap()
    line:SetColorTexture(1, 1, 1, theme.highlightAlpha)

    return line
end

-- Corner ticks --

---Registration marks on a frame's four corners, as the + marks on the page behind
---@param owner Frame draws the ticks, so a frame above a covering band can hold them
---@param target Frame whose corners they mark
---@return Texture[] ticks
function InstanceMixin:CreateCornerTicks(owner, target)
    local theme = self.theme
    local length, edge = theme.cardCornerLength, theme.borderSize
    local ticks = {}
    for _, corner in ipairs({ 'TOPLEFT', 'TOPRIGHT', 'BOTTOMLEFT', 'BOTTOMRIGHT' }) do
        for _, across in ipairs({ true, false }) do
            local tick = owner:CreateTexture(nil, 'OVERLAY')
            tick:NCSetSize(across and length or edge, across and edge or length)
            tick:NCSetPoint(corner, target, corner, 0, 0)
            tick:NCDisablePixelSnap()
            ticks[#ticks + 1] = tick
        end
    end
    return ticks
end

---Colors a frame's corner ticks in the muted text color
---@param ticks Texture[]
function InstanceMixin:PaintCornerTicks(ticks)
    local theme = self.theme
    local muted = theme.textMuted
    for _, tick in ipairs(ticks) do
        tick:SetColorTexture(muted[1], muted[2], muted[3], theme.cardCornerAlpha)
    end
end

-- Panel chrome --

local HALFTONE_COLUMNS = 128 -- The dots repeat every 128 texels
local HALFTONE_ROWS = 1024 -- Texels, one per physical pixel

---The list columns' shared panel look, so the sidebar, lists and trees read as one family
---@param panel Frame a BackdropTemplate frame
---@return fun() restyle repaints for the current theme
function InstanceMixin:CreatePanelChrome(panel)
    local gui = self
    local theme = gui.theme
    local edge = theme.borderSize
    gui:SetBackdrop(panel, { bg = 'bgMedium', border = 'border', edgeSize = 'borderSize' })
    -- Above the panel's children, so a scrollbar up its right edge doesn't cover the corners
    local corners = CreateFrame('Frame', nil, panel)
    corners:NCSetInside(panel, 0, 0)
    corners:SetFrameLevel(panel:GetFrameLevel() + 50)
    local cornerTicks = gui:CreateCornerTicks(corners, panel)

    local halftone = panel:CreateTexture(nil, 'BACKGROUND', nil, 3)
    halftone:SetTexture(theme.halftoneTexture, 'REPEAT', 'CLAMP')
    halftone:NCDisablePixelSnap()
    halftone:NCSetPoint('BOTTOMLEFT', panel, 'BOTTOMLEFT', edge, edge)
    halftone:NCSetPoint('BOTTOMRIGHT', panel, 'BOTTOMRIGHT', -edge, edge)

    -- One texel per physical pixel so the dots stay crisp, never taller than the texture
    local function LayoutHalftone()
        local step = Core.Pixel.GetStep(panel)
        local w = (panel:GetWidth() - edge * 2) / step
        local h = min((panel:GetHeight() - edge * 2) / step, HALFTONE_ROWS)
        if w <= 0 or h <= 0 then return end

        halftone:NCSetHeight(h * step)
        halftone:SetTexCoord(0, w / HALFTONE_COLUMNS, 1 - h / HALFTONE_ROWS, 1)
    end

    panel:HookScript('OnSizeChanged', LayoutHalftone)

    local function Restyle()
        Kaji.RefreshBackdrop(panel)
        gui:PaintCornerTicks(cornerTicks)

        local muted = theme.textMuted
        halftone:SetVertexColor(muted[1], muted[2], muted[3], theme.halftoneAlpha)
        LayoutHalftone()
    end
    Restyle()

    return Restyle
end

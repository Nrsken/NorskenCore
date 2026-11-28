---@class NorskenCore
local Core = select(2, ...)
local Glow = Core.Glow
local ResolveColor = Glow._ResolveColor
local Builders = Glow.Builders
local Tint = Glow._Tint

--[[
LibCustomGlow's pixel glow on native animations, lines running clockwise from the bottom left
]]

local format = string.format
local ceil = math.ceil
local ipairs = ipairs
local min = math.min

local EDGES = {
    { key = 'left',   from = 'BOTTOMLEFT',  to = 'TOPLEFT',     anchor = 'BOTTOM', dx = 0,  dy = 1 },
    { key = 'top',    from = 'TOPLEFT',     to = 'TOPRIGHT',    anchor = 'LEFT',   dx = 1,  dy = 0 },
    { key = 'right',  from = 'TOPRIGHT',    to = 'BOTTOMRIGHT', anchor = 'TOP',    dx = 0,  dy = -1 },
    { key = 'bottom', from = 'BOTTOMRIGHT', to = 'BOTTOMLEFT',  anchor = 'RIGHT',  dx = -1, dy = 0 },
}
-- Which way each corner moves out by the offsets
local CORNER_SIGNS = {
    TOPLEFT = { -1, 1 },
    TOPRIGHT = { 1, 1 },
    BOTTOMRIGHT = { 1, -1 },
    BOTTOMLEFT = { -1, -1 },
}

---@param glow NorskenCore.Glow
---@param settings NorskenCore.GlowSettings
---@param width number
---@param height number
function Builders.pixel(glow, settings, width, height)
    local th = settings.Thickness
    -- Lines as thick as the area have no room to run
    if min(width, height) <= th then return end

    local color = ResolveColor(settings, true)
    local lines = settings.Lines
    local length = min(settings.Length, width, height)
    local spacing = 2 * (width + height) / lines
    local frequency = settings.Frequency
    local way = settings.Reverse and -1 or 1
    -- Seconds for a line to reach the next one's place
    local step = 1 / frequency / lines
    local x, y = glow.x, glow.y
    local shape = format('%s:%s:%s:%s:%s:%s:%s:%s:%s', width, height, th, length, lines, frequency, way, x, y)
    -- Restyles start the glow again, only a new shape may restart the lines
    local restart = glow.pixelShape ~= shape
    local groups = {}
    local along = 0
    for _, edge in ipairs(EDGES) do
        local horizontal = edge.dx ~= 0
        local size = horizontal and width or height
        local from, to = CORNER_SIGNS[edge.from], CORNER_SIGNS[edge.to]
        local strip = glow:Frame('strip' .. edge.key)
        strip:SetClipsChildren(true)
        strip:ClearAllPoints()
        strip:SetPoint(edge.from, glow.host, edge.from, from[1] * x, from[2] * y)
        strip:SetPoint(edge.to, glow.host, edge.to, to[1] * x, to[2] * y)
        if horizontal then
            strip:SetHeight(th)
        else
            strip:SetWidth(th)
        end

        -- A line's start only runs over size - th, so its end lands on the corner
        local scale = (size - th) / size
        local gap = spacing * scale
        local dash = length * scale + th
        local phase = ((along + length / 2) * scale) % gap
        -- One spare line at each end, so the strip stays full running either way
        for j = -ceil(dash / gap) - 1, ceil(size / gap) + 1 do
            local key = 'line' .. edge.key .. j
            local line = glow:Part(key, 'ARTWORK', strip)
            line:SetTexture(Core.WhiteTexture)
            line:SetDrawLayer('ARTWORK', 7)
            line:ClearAllPoints()
            local offset = j * gap - phase
            line:SetPoint(edge.anchor, strip, edge.anchor, edge.dx * offset, edge.dy * offset)
            if horizontal then
                line:SetSize(dash, th)
            else
                line:SetSize(th, dash)
            end
            Tint(line, color)
            line:SetAlpha(1)

            local group = glow:Group(key, line, function(created)
                created:SetLooping('REPEAT')
                created.slide = created:CreateAnimation('Translation')
            end)
            group.dx, group.dy = edge.dx * gap * way, edge.dy * gap * way
            groups[#groups + 1] = group
            restart = restart or not group:IsPlaying()
        end
        along = along + size
    end
    -- Every line starts together so they stay evenly spaced
    if restart then
        for _, group in ipairs(groups) do
            group:Stop()
            group.slide:SetOffset(group.dx, group.dy)
            group.slide:SetDuration(step)
        end
        for _, group in ipairs(groups) do
            group:Play()
        end
        glow.pixelShape = shape
    end

    if settings.Border then
        local back = glow:Part('lineBack', 'ARTWORK')
        back:SetColorTexture(0.1, 0.1, 0.1, 0.8)
        back:SetDrawLayer('ARTWORK', 6)
        back:ClearAllPoints()
        back:SetPoint('TOPLEFT', glow.host, 'TOPLEFT', -x, y)
        back:SetPoint('BOTTOMRIGHT', glow.host, 'BOTTOMRIGHT', x, -y)
        local outer = glow:Mask(2, th + 1)
        if back:GetNumMaskTextures() < 1 then
            back:AddMaskTexture(outer)
        end
        back:SetAlpha(1)
    end
end

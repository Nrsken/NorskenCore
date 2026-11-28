---@class NorskenCore
local Core = select(2, ...)
local Glow = Core.Glow
local ResolveColor = Glow._ResolveColor
local Builders = Glow.Builders
local Tint = Glow._Tint

--[[
LibCustomGlow's autocast shine on native animations, four rings of sparkles running corner to corner
]]

local ipairs = ipairs
local unpack = unpack
local abs = math.abs

local SHINE = 'Interface\\Artifacts\\Artifacts'
local SHINE_COORDS = { 0.8115234375, 0.9169921875, 0.8798828125, 0.9853515625 }
local SPARKLE_SIZES = { 7, 6, 5, 4 }

---@param glow NorskenCore.Glow
---@param settings NorskenCore.GlowSettings
---@param width number
---@param height number
function Builders.autocast(glow, settings, width, height)
    local color = ResolveColor(settings, true)
    local particles = settings.Particles
    local frequency = settings.Frequency
    local perimeter = 2 * (width + height)
    -- Moves round from the top left corner, as offsets
    -- A reversed group plays its chained moves wrong, so Reverse gets its own order instead
    local moves
    if settings.Reverse then
        moves = { { 0, -height }, { width, 0 }, { 0, height }, { -width, 0 } }
    else
        moves = { { width, 0 }, { 0, -height }, { -width, 0 }, { 0, height } }
    end
    for ring, size in ipairs(SPARKLE_SIZES) do
        -- Ring n laps n times slower so the rings drift apart, ring 1 in 2 seconds at 0.25
        local lap = ring / 2 / frequency
        for dot = 1, particles do
            local key = 'spark' .. ring .. '_' .. dot
            local texture = glow:Part(key)
            texture:SetTexture(SHINE)
            texture:SetTexCoord(unpack(SHINE_COORDS))
            texture:SetBlendMode('ADD')
            texture:NCSetSize(size * settings.Scale, size * settings.Scale)
            texture:ClearAllPoints()
            texture:NCSetPoint('CENTER', glow.host, 'TOPLEFT', -glow.x, glow.y)
            Tint(texture, color)
            texture:SetAlpha(1)

            local group = glow:Group(key, texture, function(created)
                created:SetLooping('REPEAT')
                created.moves = {}
                for order = 1, 4 do
                    created.moves[order] = created:CreateAnimation('Translation')
                    created.moves[order]:SetOrder(order)
                end
            end)
            group:Stop()
            for order, move in ipairs(moves) do
                local anim = group.moves[order]
                anim:SetOffset(move[1], move[2])
                anim:SetDuration(lap * (abs(move[1]) + abs(move[2])) / perimeter)
            end
            -- Each dot starts its own share of a lap on and each ring a quarter lap more
            group:Play(false, lap * (((dot - 1) / particles + (ring - 1) / 4) % 1))
        end
    end
end

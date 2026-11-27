---@class NorskenCore
local Core = select(2, ...)
local Glow = Core.Glow
local SetFlipBookDuration = Glow._SetFlipBookDuration
local ResolveColor = Glow._ResolveColor
local FlipBook = Glow._FlipBook
local Builders = Glow.Builders
local Centre = Glow._Centre
local Tint = Glow._Tint

--[[
The glows drawn from Blizzard's flipbook art: modern, gcd, classic and button
]]

local ipairs = ipairs

local ICON_ALERT = 'Interface\\SpellActivationOverlay\\IconAlert'
local ICON_ALERT_ANTS = 'Interface\\SpellActivationOverlay\\IconAlertAnts'

-- Modern --

-- Blizzard's proc glow (ActionButtonSpellAlerts.xml), a loop 20% outside after a burst
---@param glow NorskenCore.Glow
---@param settings NorskenCore.GlowSettings
---@param width number
---@param height number
---@param starting boolean?
function Builders.modern(glow, settings, width, height, starting)
    local loop = glow:Part('procLoop')
    loop:SetAtlas('UI-HUD-ActionBar-Proc-Loop-Flipbook')
    Centre(loop, glow.host, width, height, 1.4)
    Tint(loop, ResolveColor(settings, false))
    loop:SetAlpha(1)
    local group = glow:Group('procLoop', loop, function(created)
        created:SetLooping('REPEAT')
        created.loop = FlipBook(created, 6, 5, 30, settings.Duration)
    end)
    SetFlipBookDuration(group, settings.Duration)
    group:Play()

    if settings.StartAnim and starting then
        local burst = glow:Part('procStart')
        burst:SetAtlas('UI-HUD-ActionBar-Proc-Start-Flipbook')
        burst:SetBlendMode('ADD')
        Centre(burst, glow.host, width, height, 150 / 45)
        Tint(burst, ResolveColor(settings, false))
        burst:SetAlpha(1)
        local start = glow:Group('procStart', burst, function(created)
            created:SetToFinalAlpha(true)
            FlipBook(created, 6, 5, 30, 0.7)
            local fade = created:CreateAnimation('Alpha')
            fade:SetFromAlpha(1)
            fade:SetToAlpha(0)
            fade:SetDuration(0.001)
            fade:SetOrder(2)
        end)
        start:Stop()
        start:Play()
    end
end

-- GCD --

-- Assisted combat ants (ActionButtonComponentTemplate.xml), 66px on a 45px button
---@param glow NorskenCore.Glow
---@param settings NorskenCore.GlowSettings
---@param width number
---@param height number
function Builders.gcd(glow, settings, width, height)
    local color = ResolveColor(settings, false)
    -- A second a loop at the template's speed, as Blizzard plays it
    local duration = 0.25 / settings.Frequency
    -- The blue art desaturates to dark grey, so an additive copy lifts a picked color back
    local keys = color and { 'gcdAnts', 'gcdAntsBoost' } or { 'gcdAnts' }
    local groups, restart = {}, false
    for i, key in ipairs(keys) do
        local ants = glow:Part(key)
        ants:SetAtlas('rotationhelper_ants_flipbook')
        ants:SetBlendMode(i == 2 and 'ADD' or 'BLEND')
        Centre(ants, glow.host, width, height, 66 / 45)
        Tint(ants, color)
        ants:SetAlpha(1)
        local group = glow:Group(key, ants, function(created)
            created:SetLooping('REPEAT')
            created.loop = FlipBook(created, 6, 5, 30, duration)
        end)
        groups[i] = group
        restart = restart or not group:IsPlaying() or group.duration ~= duration
    end
    -- Both copies start together so their frames line up
    if restart then
        for _, group in ipairs(groups) do
            group:Stop()
            group.duration = duration
            group.loop:SetDuration(duration)
            group:Play()
        end
    end
end

-- Ants --

---@param glow NorskenCore.Glow
---@param settings NorskenCore.GlowSettings
---@param width number
---@param height number
local function Ants(glow, settings, width, height)
    local ants = glow:Part('alertAnts')
    ants:SetTexture(ICON_ALERT_ANTS)
    Centre(ants, glow.host, width, height, 1.4 * 0.85)
    Tint(ants, ResolveColor(settings, false))
    ants:SetAlpha(1)
    -- 0.66 seconds a loop at the template's speed
    local duration = 0.165 / settings.Frequency
    local group = glow:Group('alertAnts', ants, function(created)
        created:SetLooping('REPEAT')
        -- 48px frames on a 256px sheet
        created.loop = FlipBook(created, 5, 5, 22, duration, 48, 48)
    end)
    SetFlipBookDuration(group, duration)
    group:Play()
end

Builders.classic = Ants

-- LibCustomGlow's action button glow at rest, the outer halo and the ants
---@param glow NorskenCore.Glow
---@param settings NorskenCore.GlowSettings
---@param width number
---@param height number
function Builders.button(glow, settings, width, height)
    local halo = glow:Part('alertHalo', 'ARTWORK')
    halo:SetTexture(ICON_ALERT)
    halo:SetTexCoord(0.00781250, 0.50781250, 0.27734375, 0.52734375)
    Centre(halo, glow.host, width, height, 1.4)
    Tint(halo, ResolveColor(settings, false))
    halo:SetAlpha(1)
    Ants(glow, settings, width, height)
end

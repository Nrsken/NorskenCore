---@class NorskenCore
local Core = select(2, ...)
local Pixel = Core.Pixel

--[[
What a module subscribes with: an animator playing a region's Start, Main and Finish, and the shown animations handed to an aura button
]]

local setmetatable = setmetatable
local format = string.format
local floor = math.floor
local ipairs = ipairs
local max = math.max
local pairs = pairs

-- Tracks --

---A scaling phase run from Lua, as a native Scale shrinks each piece around its own centre
---Or a moving one, as an inline texture in a text never follows a Translation
---@class NorskenCore.AnimationTrack
---@field region Region
---@field sized Frame
---@field size (fun(p: number, slot: NorskenCore.AnimationSlot): number, number, number)?
---@field move (fun(p: number, slot: NorskenCore.AnimationSlot): number, number, number)?
---@field slot NorskenCore.AnimationSlot
---@field looping boolean
---@field uniform boolean scaled as a whole frame, else sized in pixel steps on each axis
---@field onFinished fun()?
---@field playing boolean
---@field elapsed number
---@field onResize fun(scaleX: number, scaleY: number)?
---@field animator NorskenCore.Animator
---@field lastWidth number? the pixels last set, nil until the first step
---@field lastHeight number?
---@field lastAlpha number?
---@field lastX number? the offset in pixels last set
---@field lastY number?
---@field width number the region's width in pixels as it started
---@field height number
---@field step fun(frame: Frame, delta: number)
local TrackMixin = {}
local TrackMeta = { __index = TrackMixin }

-- An odd change puts the centre on a half pixel, which shook everything inside by one
---@param rest number whole pixels
---@param by number
---@return number
local function Pixels(rest, by)
    local pixels = rest - 2 * floor((rest - rest * by) / 2 + 0.5)
    return max(pixels, 2 - rest % 2)
end

---@param track NorskenCore.AnimationTrack
---@param p number
local function Apply(track, p)
    if track.move then
        local x, y, alpha = track.move(p, track.slot)
        local mult = Pixel.GetMult()
        -- Whole pixels keep 1px borders sharp
        -- Most frames land on the last one, so only a change re-anchors
        x, y = floor(x / mult + 0.5), floor(y / mult + 0.5)
        if x == track.lastX and y == track.lastY and alpha == track.lastAlpha then return end

        track.lastX, track.lastY, track.lastAlpha = x, y, alpha
        local sized, region = track.sized, track.region
        sized:SetPoint('TOPLEFT', region, 'TOPLEFT', x * mult, y * mult)
        sized:SetPoint('BOTTOMRIGHT', region, 'BOTTOMRIGHT', x * mult, y * mult)
        sized:SetAlpha(alpha)
        return
    end

    local size = track.size
    -- A track that doesn't move sizes, SetSettings gives it one or the other
    ---@cast size -nil
    local width, height, alpha = size(p, track.slot)
    -- As smooth as a native Scale but everything inside scales with it around the centre
    if track.uniform then
        track.sized:SetScale(width)
        track.sized:SetAlpha(alpha)
        return
    end

    width, height = Pixels(track.width, width), Pixels(track.height, height)
    -- Most frames land on the last two-pixel step, so only a change re-lays the display out
    if width == track.lastWidth and height == track.lastHeight and alpha == track.lastAlpha then return end

    track.lastWidth, track.lastHeight, track.lastAlpha = width, height, alpha
    local mult = Pixel.GetMult()
    track.sized:SetSize(width * mult, height * mult)
    track.sized:SetAlpha(alpha)
    if track.onResize then
        track.onResize(width / track.width, height / track.height)
    end
end

function TrackMixin:Play()
    local region, sized, animator = self.region, self.sized, self.animator
    local mult = Pixel.GetMult()
    self.width = floor(animator.restWidth / mult + 0.5)
    self.height = floor(animator.restHeight / mult + 0.5)
    self.elapsed = 0
    self.lastWidth, self.lastHeight, self.lastAlpha = nil, nil, nil
    self.lastX, self.lastY = nil, nil
    self.playing = true
    sized:ClearAllPoints()
    sized:SetScript('OnUpdate', self.step)
    if self.move then
        Apply(self, 0)
        return
    end

    if self.uniform then
        sized:SetSize(animator.restWidth, animator.restHeight)
    end
    Apply(self, 0)
    -- The region sits on whole pixels, so sizes of the same evenness keep every edge on one
    sized:SetPoint('CENTER', region, 'CENTER')
end

-- Back to filling the region
function TrackMixin:Stop()
    if not self.playing then return end

    self.playing = false
    local sized = self.sized
    sized:SetScript('OnUpdate', nil)
    sized:ClearAllPoints()
    sized:SetAllPoints(self.region)
    sized:SetScale(1)
    sized:SetAlpha(1)
    if self.onResize and self.size then
        self.onResize(1, 1)
    end
end

---@return boolean
function TrackMixin:IsPlaying()
    return self.playing
end

---@param animator NorskenCore.Animator
---@return NorskenCore.AnimationTrack
local function NewTrack(animator)
    local track = setmetatable({
        region = animator.region,
        sized = animator.sized,
        onResize = animator.onResize,
        animator = animator,
        playing = false,
        elapsed = 0,
    }, TrackMeta) ---@type NorskenCore.AnimationTrack

    ---@param _ Frame
    ---@param delta number
    track.step = function(_, delta)
        local duration = track.slot.Duration
        local elapsed = track.elapsed + delta
        if elapsed < duration or track.looping then
            track.elapsed = elapsed % duration
            Apply(track, track.elapsed / duration)
            return
        end

        track:Stop()
        if track.onFinished then
            track.onFinished()
        end
    end
    return track
end

-- Animator --

---@type table<NorskenCore.AnimationPhase, 'start'|'main'|'finish'>
local PLAYERS = { Start = 'start', Main = 'main', Finish = 'finish' }

---@alias NorskenCore.AnimationPlayer AnimationGroup|NorskenCore.AnimationTrack

---@class NorskenCore.Animator
---@field region Region
---@field sized Frame? drawn inside the region, which scaling presets size instead of a native Scale
---@field onResize fun(scaleX: number, scaleY: number)? told each size a track gives, for what doesn't follow anchors
---@field movesInLua boolean moving presets run as tracks re-anchoring sized
---@field shown boolean
---@field rest number the region's own alpha, which fades run to
---@field restWidth number the region's size as the subscriber gave it, 0 until SetRestSize
---@field restHeight number
---@field settings NorskenCore.AnimationSettings?
---@field tracks table<NorskenCore.AnimationPhase, NorskenCore.AnimationTrack> one per phase, made the first time it runs in Lua
---@field start NorskenCore.AnimationPlayer?
---@field main NorskenCore.AnimationPlayer?
---@field finish NorskenCore.AnimationPlayer?
---@field onDone fun()?
---@field startDone fun()
---@field finishDone fun()
local AnimatorMixin = {}
local AnimatorMeta = { __index = AnimatorMixin }

---@param animator NorskenCore.Animator
local function StopAll(animator)
    animator.onDone = nil
    if animator.start then
        animator.start:Stop()
    end
    if animator.main then
        animator.main:Stop()
    end
    if animator.finish then
        animator.finish:Stop()
    end
end

-- Tuned to the region's alpha as it starts, so one already playing is never changed mid-run
---@param animator NorskenCore.Animator
---@param phase NorskenCore.AnimationPhase
local function Play(animator, phase)
    local track = animator.tracks[phase]
    if track and animator[PLAYERS[phase]] == track then
        track:Play()
        return
    end

    local group = Core:GetAnimationGroup(animator.region, phase, animator.settings[phase], animator.rest)
    -- Only called for a phase SetSettings found a group for
    ---@cast group -nil
    group:Play()
end

-- A playing Start or Finish keeps its run, the loop starts over on the new values
---@param animator NorskenCore.Animator
local function RestartMain(animator)
    local main = animator.main
    if main and main:IsPlaying() then
        main:Stop()
        Play(animator, 'Main')
    end
end

---Take new settings, the shown loop carries on with them
---@param settings NorskenCore.AnimationSettings
function AnimatorMixin:SetSettings(settings)
    StopAll(self)
    self.settings = settings
    for phase, key in pairs(PLAYERS) do
        local slot = settings[phase]
        local size, uniform, move
        if self.sized then
            size, uniform = Core:GetAnimationSize(phase, slot.Preset)
            if self.movesInLua then
                move = Core:GetAnimationMove(phase, slot.Preset)
            end
        end
        local done ---@type fun()?
        if phase == 'Start' then
            done = self.startDone
        elseif phase == 'Finish' then
            done = self.finishDone
        end
        if size or move then
            local track = self.tracks[phase] or NewTrack(self)
            self.tracks[phase] = track
            track.size, track.move, track.uniform = size, move, uniform
            track.slot, track.looping = slot, phase == 'Main'
            track.onFinished = done
            self[key] = track
        else
            local group = Core:GetAnimationGroup(self.region, phase, slot, self.rest)
            if group and done then
                group:SetScript('OnFinished', done)
            end
            self[key] = group
        end
    end
    if self.shown and self.main then
        Play(self, 'Main')
    end
end

---Play moving presets by re-anchoring sized from Lua, for a region whose texts hold inline
---textures, which never follow a native Translation
---@param on boolean
function AnimatorMixin:SetMovesInLua(on)
    if on == self.movesInLua then return end

    self.movesInLua = on
    if self.settings then
        self:SetSettings(self.settings)
    end
end

---The alpha the subscriber gives the region, as fades would run to 1 and snap back
---@param alpha number
function AnimatorMixin:SetRestAlpha(alpha)
    if alpha == self.rest then return end

    self.rest = alpha
    RestartMain(self)
end

---The size the subscriber gives the region, which scaling presets size from, as a region
---anchored to something holding an aura can read it back secret
---@param width number
---@param height number
function AnimatorMixin:SetRestSize(width, height)
    if width == self.restWidth and height == self.restHeight then return end

    self.restWidth, self.restHeight = width, height
    RestartMain(self)
end

---Play Start, then loop Main, replaying Start when shown and cancelling a Finish
function AnimatorMixin:Show()
    StopAll(self)
    self.shown = true
    if self.start then
        Play(self, 'Start')
    elseif self.main then
        Play(self, 'Main')
    end
end

---Play Finish, then onDone hides the region, at once without a Finish
---@param onDone fun()
function AnimatorMixin:Hide(onDone)
    StopAll(self)
    self.shown = false
    if not self.finish then
        onDone()
        return
    end

    self.onDone = onDone
    Play(self, 'Finish')
end

---Take a shown state without Start or Finish, for one the subscriber can't call an edge
---@param shown boolean
function AnimatorMixin:Sync(shown)
    if shown == self.shown and not self.onDone then return end

    StopAll(self)
    self.shown = shown
    if shown and self.main then
        Play(self, 'Main')
    end
end

---Whether a Finish is playing and the region still waits to hide
---@return boolean
function AnimatorMixin:IsFinishing()
    return self.onDone ~= nil
end

---Stop everything without hiding, for a region released or hidden some other way
function AnimatorMixin:Stop()
    StopAll(self)
    self.shown = false
end

---An animator for a region the subscriber shows and hides, which tells it each edge
---@param region Region
---@param sized Frame? what the region draws, which scaling presets resize
---@param onResize fun(scaleX: number, scaleY: number)? each size they give, 1 and 1 when they end
---@return NorskenCore.Animator
function Core:NewAnimator(region, sized, onResize)
    local animator = setmetatable({
        region = region,
        sized = sized,
        onResize = onResize,
        movesInLua = false,
        shown = false,
        rest = 1,
        restWidth = 0,
        restHeight = 0,
        tracks = {},
    }, AnimatorMeta) ---@type NorskenCore.Animator
    animator.startDone = function()
        if animator.main then
            Play(animator, 'Main')
        end
    end
    animator.finishDone = function()
        local onDone = animator.onDone
        animator.onDone = nil
        if onDone then
            onDone()
        end
    end
    return animator
end

-- Aura buttons --

local BUTTON_PHASES = { 'Start', 'Main' }

-- A button's Start and Main as one string, telling a real change from any restyle
---@param settings NorskenCore.AnimationSettings
---@return string
local function ButtonStamp(settings)
    local start, main = settings.Start, settings.Main
    return format('%s %s %s %s %s %s|%s %s %s %s %s %s', start.Preset, start.Duration, start.Smoothing, start.Alpha,
        start.Scale, start.Distance, main.Preset, main.Duration, main.Smoothing, main.Alpha, main.Scale, main.Distance)
end

---Hand an aura button its Start and Main, which the game plays whenever its aura shows
---Only an aura display's style may call this, the button is off limits anywhere else
---@param button NorskenCore.AuraButton
---@param settings NorskenCore.AnimationSettings
function Core:ApplyAuraButtonAnimations(button, settings)
    -- Re-applying stops a shown button's loop, so only a real change gets past here
    local stamp = ButtonStamp(settings)
    if button._animationStamp == stamp then return end

    button._animationStamp = stamp
    -- Clearing the list leaves a playing loop running, the game only stops what's on it
    if button._animations then
        for _, entry in pairs(button._animations) do
            entry.group:Stop()
        end
    end
    button:ClearAuraShownAnimations()
    -- The game runs none of our scripts on these, so Start and Main play together
    for _, phase in ipairs(BUTTON_PHASES) do
        local group = self:GetAnimationGroup(button, phase, settings[phase])
        if group then
            button:AddAuraShownAnimation(group)
        end
    end
end

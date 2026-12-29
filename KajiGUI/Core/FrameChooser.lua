---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local pixel = Core.Pixel
local L = Core.L

--[[
# FrameChooser

Pick a frame on screen by hovering it and clicking, its name goes to whoever asked (PositionCard's
Select Frame). Only a frame reachable as _G[name] can be picked, as that's how the saved name is
found again, so an anonymous frame gives its nearest named parent

## Example

addon.GUI:GetFrameChooser():Start(function(name, isPreview)
    if name and not isPreview then
        db.ParentFrame = name
    end
end, db.ParentFrame)

## Frames without a name

A finder looks first, for frames only the caller knows and how it names and labels them

addon.GUI:GetFrameChooser():Start(callback, db.ParentFrame, function()
    return frame, name, label -- The one under the cursor, nothing for the usual pick
end)
]]

local IsMouseButtonDown = IsMouseButtonDown
local GetMouseFocus = GetMouseFocus
local GetMouseFoci = GetMouseFoci
local setmetatable = setmetatable
local CreateFrame = CreateFrame
local ResetCursor = ResetCursor
local WorldFrame = WorldFrame
local format = string.format
local SetCursor = SetCursor
local UIParent = UIParent
local ipairs = ipairs
local _G = _G

local BORDER_SIZE = 2
local FILL_ALPHA = 0.2
local BOX_INSET = 4
local PLATE_PADDING = 10
local PLATE_HEIGHT = 24
local PLATE_GAP = 6
local BANNER_WIDTH = 330
local BANNER_HEIGHT = 74
local BANNER_Y = -140

-- Nearest self or ancestor reachable by its global name
---@param frame Frame?
---@return Frame? named, string? name
local function ResolveNamed(frame)
    while frame do
        local name = frame.GetName and frame:GetName()
        if name and name ~= '' and _G[name] == frame then
            return frame, name
        end
        frame = frame.GetParent and frame:GetParent() or nil
    end
end

---@param frame Frame?
---@param root Frame?
---@return boolean
local function IsUnder(frame, root)
    if not root then return false end
    while frame do
        if frame == root then return true end
        frame = frame.GetParent and frame:GetParent() or nil
    end
    return false
end

---@return Frame?
local function MouseFocus()
    if GetMouseFoci then
        local foci = GetMouseFoci()
        -- Only frames take mouse focus
        return foci and foci[1] --[[@as Frame?]]
    end
    return GetMouseFocus and GetMouseFocus() or nil
end

---@class KajiGUIFrameChooser
local Chooser = {}
local ChooserMeta = { __index = Chooser }

-- Highlight --

function Chooser:_Build()
    if self.host then return end

    -- Mouse stays off so GetMouseFoci reports the frame underneath, the click reaches it too
    local host = CreateFrame('Frame', nil, UIParent)
    host:SetAllPoints(UIParent)
    host:SetFrameStrata('TOOLTIP')
    host:SetFrameLevel(100)
    host:EnableMouse(false)
    host:Hide()
    host.chooser = self
    self.host = host

    local box = CreateFrame('Frame', nil, host, 'BackdropTemplate')
    self.gui:SetBackdrop(box, {
        bg = 'accent',
        bgAlpha = FILL_ALPHA,
        border = 'accent',
        edgeSize = BORDER_SIZE,
        insets = { left = BORDER_SIZE, right = BORDER_SIZE, top = BORDER_SIZE, bottom = BORDER_SIZE },
    })
    box:Hide()
    self.box = box

    -- Parented to the host, not the box, so the box's translucent fill doesn't dim the label
    local plate = CreateFrame('Frame', nil, host, 'BackdropTemplate')
    self.gui:SetBackdrop(plate, { bg = 'bgLight', border = 'border' })
    plate:NCSetHeight(PLATE_HEIGHT)
    plate.text = plate:CreateFontString(nil, 'OVERLAY')
    plate.text:NCSetPoint('CENTER')
    plate:Hide()
    self.plate = plate

    local banner = CreateFrame('Frame', nil, host, 'BackdropTemplate')
    self.gui:SetBackdrop(banner, { bg = 'bgLight', border = 'border' })
    banner:NCSetSize(BANNER_WIDTH, BANNER_HEIGHT)
    banner:NCSetPoint('TOP', host, 'TOP', 0, BANNER_Y)

    banner.title = banner:CreateFontString(nil, 'OVERLAY')
    banner.title:NCSetPoint('TOP', banner, 'TOP', 0, -8)

    banner.confirm = banner:CreateFontString(nil, 'OVERLAY')
    banner.confirm:NCSetPoint('TOP', banner.title, 'BOTTOM', 0, -8)

    banner.cancel = banner:CreateFontString(nil, 'OVERLAY')
    banner.cancel:NCSetPoint('TOP', banner.confirm, 'BOTTOM', 0, -4)
    self.banner = banner

    host:SetScript('OnKeyDown', function(_, key)
        if key ~= 'ESCAPE' then
            host:SetPropagateKeyboardInput(true)
            return
        end
        host:SetPropagateKeyboardInput(false)
        self:Stop(true)
    end)
end

-- Read at Start rather than subscribed to, as one pick cannot span a theme change
function Chooser:_ApplyTheme()
    local gui = self.gui
    local ar, ag, ab = gui:Color('accent')

    Kaji.RefreshBackdrop(self.box)
    Kaji.RefreshBackdrop(self.plate)
    gui:ApplyFont(self.plate.text, 'small')

    local banner = self.banner
    Kaji.RefreshBackdrop(banner)

    gui:ApplyFont(banner.title, 'large')
    banner.title:SetTextColor(ar, ag, ab, 1)
    banner.title:SetText(L['Frame Chooser'])

    gui:ApplyFont(banner.confirm, 'normal')
    banner.confirm:SetTextColor(gui:Color('textSecondary'))
    banner.confirm:SetText(format(L['%s to select the highlighted frame'], gui:AccentText(L['Left-click'])))

    gui:ApplyFont(banner.cancel, 'normal')
    banner.cancel:SetTextColor(gui:Color('textSecondary'))
    banner.cancel:SetText(format(L['%s or %s to cancel'], gui:AccentText(L['Right-click']), gui:AccentText(L['Esc'])))
end

---Frames the chooser must never hand back, its own overlay and any settings window
---@param frame Frame
---@return boolean
function Chooser:_IsBlocked(frame)
    if frame == WorldFrame or IsUnder(frame, self.host) then return true end
    for _, window in ipairs(Kaji.windows) do
        if IsUnder(frame, window.frame) then return true end
    end
    return IsUnder(frame, self.gui.overlay)
end

---Places the highlight from the target's rect, so it never joins a protected anchor family
---@return number? top the box's top edge, in host coordinates
function Chooser:_UpdateBox()
    local target = self.target
    if not target or not target.GetRect then return end

    -- A nameplate can be under the cursor, which has no readable rect
    local left, bottom, width, height = Core:GetSafeRect(target)
    if not (left and bottom and width and height) or width <= 0 or height <= 0 then
        self.box:Hide()
        self.plate:Hide()
        return
    end

    local box = self.box
    local scale = target:GetEffectiveScale() / box:GetEffectiveScale()
    local inset = BOX_INSET * pixel.GetMult()

    box:ClearAllPoints()
    box:NCSetPoint('BOTTOMLEFT', self.host, 'BOTTOMLEFT', left * scale - inset, bottom * scale - inset)
    box:NCSetSize(width * scale + inset * 2, height * scale + inset * 2)
    box:Show()

    return (bottom + height) * scale + inset
end

---@param focus Frame?
---@param name string? what a finder calls it, nil to go by its global name
---@param label string? what a finder shows for it
function Chooser:_SetTarget(focus, name, label)
    local target = name and focus or nil
    if focus and not name and not self:_IsBlocked(focus) then
        target, name = ResolveNamed(focus)
    end

    -- Exact is in the key so stepping from an anonymous child onto the named frame restyles
    local exact = focus == target
    if target == self.target and name == self.targetName and exact == self.exact then return end
    self.target, self.targetName, self.exact = target, name, exact

    if not target then
        self.box:Hide()
        self.plate:Hide()
        return
    end

    -- The box has to be placed before the plate, which picks its side from the box's top edge
    local top = self:_UpdateBox()
    if not top then return end

    local text = self.plate.text
    text:SetText(label or name)
    -- Muted when the hover resolved to an ancestor rather than the frame under the cursor
    text:SetTextColor(self.gui:Color(exact and 'accent' or 'textSecondary'))
    self.plate:NCSetWidth(text:GetStringWidth() + PLATE_PADDING * 2)

    self.plate:ClearAllPoints()
    if top + PLATE_HEIGHT + PLATE_GAP > self.host:GetHeight() then
        self.plate:NCSetPoint('TOP', self.box, 'BOTTOM', 0, -PLATE_GAP)
    else
        self.plate:NCSetPoint('BOTTOM', self.box, 'TOP', 0, PLATE_GAP)
    end
    self.plate:Show()
end

local function OnUpdate(host)
    local self = host.chooser
    if not self.active then return end

    local left = IsMouseButtonDown('LeftButton')
    local right = IsMouseButtonDown('RightButton')

    -- The press that opened the chooser must not also count as the pick
    if not self.armed then
        if not left and not right then
            self.armed = true
        end
    elseif right then
        self:Stop(true)
        return
    elseif left then
        if self.targetName then
            self:Stop(false)
        end
        return
    end

    local focus, name, label
    if self.find then
        focus, name, label = self.find()
    end
    focus = focus or MouseFocus()
    if focus ~= self.lastFocus then
        self.lastFocus = focus
        -- Re-applying every frame restarts the cast cursor's glow, which reads as a flicker
        SetCursor('CAST_CURSOR')
        self:_SetTarget(focus, name, label)
        if self.callback then
            self.callback(self.targetName, true)
        end
    elseif self.target then
        self:_UpdateBox()
    end
end

-- Picking --

---Enters picking mode
---@param callback fun(frameName: string?, isPreview: boolean)
---@param initialValue? string restored through the callback when the pick is cancelled
---@param find? KajiGUIFrameFinder asked for the frame under the cursor before the usual pick
function Chooser:Start(callback, initialValue, find)
    if self.active then
        self:Stop(true)
    end

    self:_Build()
    self:_ApplyTheme()

    self.active = true
    self.armed = false
    self.callback = callback
    self.initialValue = initialValue
    self.find = find
    self.lastFocus = nil
    self.target = nil
    self.targetName = nil

    -- The windows step aside until the pick lands, suspended so previews stay up
    -- and nothing that waits for a close (a reload prompt) fires mid pick
    self.suspended = {}
    for _, window in ipairs(Kaji.windows) do
        if window:Suspend() then
            self.suspended[#self.suspended + 1] = window
        end
    end

    self.box:Hide()
    self.plate:Hide()
    self.host:EnableKeyboard(true)
    self.host:SetPropagateKeyboardInput(true)
    self.host:SetScript('OnUpdate', OnUpdate)
    self.host:Show()

    -- After the hide, which fires OnLeave on the clicked button and resets it
    SetCursor('CAST_CURSOR')
end

---Leaves picking mode, reporting the pick (or the value it started with) to the callback
---@param cancelled? boolean
function Chooser:Stop(cancelled)
    if not self.active then return end
    self.active = false

    local host = self.host
    host:SetScript('OnUpdate', nil)
    host:EnableKeyboard(false)
    host:SetPropagateKeyboardInput(true)
    host:Hide()
    self.box:Hide()
    self.plate:Hide()
    ResetCursor()

    local callback = self.callback
    local value = cancelled and self.initialValue or self.targetName

    self.callback = nil
    self.initialValue = nil
    self.find = nil
    self.lastFocus = nil
    self.target = nil
    self.targetName = nil

    -- Callback first, as reopening the window rebuilds its page which reads the committed value
    if callback then
        callback(value, false)
    end

    for _, window in ipairs(self.suspended or {}) do
        window:Resume()
    end
    self.suspended = nil
end

---@return boolean
function Chooser:IsActive()
    return self.active and true or false
end

---The instance's frame chooser, built on first use
---@return KajiGUIFrameChooser
function InstanceMixin:GetFrameChooser()
    local chooser = self._frameChooser
    if not chooser then
        chooser = setmetatable({ gui = self, active = false }, ChooserMeta)
        self._frameChooser = chooser
    end
    return chooser
end

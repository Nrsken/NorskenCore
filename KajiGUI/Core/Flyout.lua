---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin

--[[
# Flyout

A popup holding a page, hung under the widget that opened it. One per GUI, it closes on Escape, a click
outside it, its widget going away or the widget asking again

## Example

gui:ToggleFlyout(speaker, {
    width = 340,
    build = function(page)
        page:Card(L['Sounds'], 'all'):Row(rowH):Slider(L['Throttle'], { width = 1, callback = SetThrottle })
    end,
})
]]

local RunNextFrame = RunNextFrame
local CreateFrame = CreateFrame
local UIParent = UIParent
local ipairs = ipairs

local FLYOUT_GAP = 2

---@param gui KajiGUIInstance
---@return KajiFlyout
local function EnsureFlyout(gui)
    if gui._flyout then
        return gui._flyout
    end

    local inset = gui.theme.paddingSmall
    local frame, restyle = gui:CreatePopupFrame(UIParent)
    -- Over the settings window, under the lists its own dropdowns open
    frame:SetFrameStrata('FULLSCREEN')
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:Hide()
    restyle()
    gui.RegisterCallback(frame, 'ThemeChanged', function() restyle() end)

    local content = CreateFrame('Frame', nil, frame)
    content:NCSetPoint('TOPLEFT', frame, 'TOPLEFT', inset, -inset)

    ---@type KajiFlyout
    local flyout = { frame = frame, content = content, armed = false }
    gui._flyout = flyout

    frame:SetScript('OnKeyDown', function(self, key)
        self:SetPropagateKeyboardInput(key ~= 'ESCAPE')
        if key == 'ESCAPE' then
            gui:CloseFlyout()
        end
    end)
    frame:EnableKeyboard(true)

    frame:SetScript('OnShow', function(self) self:RegisterEvent('GLOBAL_MOUSE_DOWN') end)
    frame:SetScript('OnHide', function(self) self:UnregisterEvent('GLOBAL_MOUSE_DOWN') end)
    frame:SetScript('OnEvent', function()
        -- Its widget's own click toggles it
        if not flyout.armed or frame:IsMouseOver() or (flyout.owner and flyout.owner:IsMouseOver()) then return end
        -- Its dropdowns open their lists on the overlay
        for _, child in ipairs({ gui.overlay:GetChildren() }) do
            if child:IsShown() and child:IsMouseOver() then return end
        end
        gui:CloseFlyout()
    end)

    return flyout
end

---Opens a flyout under owner or closes the one already open for owner
---@param owner Frame a pooled widget, the flyout closes once it's released or hidden
---@param config KajiFlyoutConfig
function InstanceMixin:ToggleFlyout(owner, config)
    local gui = self
    local flyout = EnsureFlyout(gui)
    local same = flyout.frame:IsShown() and flyout.owner == owner
    gui:CloseFlyout()
    if same then return end

    local frame, content = flyout.frame, flyout.content
    local inset = gui.theme.paddingSmall
    flyout.owner = owner

    frame:NCSetWidth(config.width)
    content:NCSetWidth(config.width - inset * 2)
    frame:ClearAllPoints()
    frame:NCSetPoint('TOPRIGHT', owner, 'BOTTOMRIGHT', 0, -FLYOUT_GAP)

    -- A rebuild hands the widget to another row, a page change or a closed window hides it
    local alive = Kaji.Generation(owner)
    frame:SetScript('OnUpdate', function()
        if not alive() or not owner:IsVisible() then
            gui:CloseFlyout()
        end
    end)

    local page = gui:CreatePage(content, 0, {
        onLayout = function(height) frame:NCSetHeight(height + inset * 2) end,
    })
    config.build(page)
    page:Finish()

    flyout.armed = false
    frame:Show()
    -- The press that opened it would close it again
    RunNextFrame(function() flyout.armed = true end)
end

function InstanceMixin:CloseFlyout()
    local flyout = self._flyout
    if not flyout or not flyout.frame:IsShown() then return end

    flyout.armed = false
    flyout.owner = nil
    flyout.frame:Hide()
    self:ClearScrollChild(flyout.content)
end

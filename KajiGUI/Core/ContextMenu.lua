---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin

--[[
# ContextMenu

A menu at the cursor of clickable entries, submenus and divider lines, on every addon's GUI

## Example

addon.GUI:ShowContextMenu({
    { text = L['Rename'], onClick = function() Rename(key) end },
    { text = L['Copy'], submenu = { { text = L['Everything'], onClick = function() Copy(key) end } } },
    { divider = true },
    { text = L['All'], selected = true, note = 12 }, -- The current choice and a muted text at the right end
})
]]

local GetCursorPosition = GetCursorPosition
local RunNextFrame = RunNextFrame
local UIParent = UIParent
local ipairs = ipairs
local max = math.max
local min = math.min
local PI = math.pi

local DIVIDER_HEIGHT = 1
local MIN_WIDTH = 180
local MAX_WIDTH = 350
local ARROW_SIZE = 12
local CHILD_LEVEL_STEP = 10

-- Panel --

-- Submenus are child panels parented to it, so hiding the root hides them all
---@param gui table
---@param parent Frame?
---@return table panel
local function NewPanel(gui, parent)
    local theme = gui.theme

    local frame, restyleFrame = gui:CreatePopupFrame(parent or UIParent)
    frame:SetFrameStrata('TOOLTIP')
    frame:SetFrameLevel(parent and parent:GetFrameLevel() + CHILD_LEVEL_STEP or 100)
    frame:SetClampedToScreen(true)
    -- Else the padding and divider rows click through to whatever sits behind the menu
    frame:EnableMouse(true)
    frame:Hide()

    local panel = { frame = frame, items = {} }

    -- SetTextColor's alpha overrides FontString:SetAlpha, so the disabled dim rides on the color
    local function PaintLabel(item)
        local l, h = Kaji.RowSelectionProgress(item.button)
        local ac = theme.accent
        local r, g, b = gui:HoverColor(theme.textSecondary, h)
        if item.selected then
            l = 1
        end
        r, g, b = r + (ac[1] - r) * l, g + (ac[2] - g) * l, b + (ac[3] - b) * l
        local alpha = item.disabled and theme.disabledAlpha or 1
        local muted = theme.textMuted
        item.note:SetTextColor(muted[1], muted[2], muted[3], alpha)
        item.text:SetTextColor(r, g, b, alpha)
        item.arrow:SetVertexColor(r, g, b, alpha)
    end

    -- The row whose submenu is open stays lit
    local function AimItem(item, hovered, instant)
        local open = panel.child ~= nil and panel.child.owner == item
        gui:SetRowSelection(item.button, open and 1 or 0, hovered and not open and 1 or 0, instant)
        PaintLabel(item)
    end

    frame:SetScript('OnHide', function(self)
        self:UnregisterEvent('GLOBAL_MOUSE_DOWN')
        panel:CloseChild()
    end)

    ---Restyles chrome so an open menu follows a live theme change like every other widget
    function panel:Restyle()
        restyleFrame()
        for _, item in ipairs(self.items) do
            if item.divider then
                item.tex:SetColorTexture(theme.border[1], theme.border[2], theme.border[3], theme.border[4])
            else
                local s = item.button.selection
                gui:SetRowSelection(item.button, s.litTo, s.hoverTo, true)
                PaintLabel(item)
            end
        end
    end

    ---Acquires (or builds) the frame for row index, as a divider or a clickable entry
    ---@param index number
    ---@param divider boolean
    ---@return table item
    function panel:Acquire(index, divider)
        local item = self.items[index]
        if not item then
            item = {}

            item.tex = frame:CreateTexture(nil, 'ARTWORK')
            item.tex:NCSetHeight(theme.borderSize)

            item.button = gui:CreatePopupRow(frame, function() PaintLabel(item) end)
            item.button:SetFrameLevel(frame:GetFrameLevel() + 1)
            item.text = item.button.text

            item.note = item.button:CreateFontString(nil, 'OVERLAY')
            item.note:NCSetPoint('RIGHT', item.button, 'RIGHT', -theme.popupTextInset, 0)

            item.arrow = item.button:CreateTexture(nil, 'ARTWORK')
            item.arrow:NCSetSize(ARROW_SIZE, ARROW_SIZE)
            item.arrow:NCSetPoint('RIGHT', item.button, 'RIGHT', -theme.popupTextInset, 0)
            item.arrow:SetTexture(theme.stepperTexture)
            item.arrow:SetRotation(PI / 2) -- The texture points down at rotation 0
            item.arrow:NCDisablePixelSnap()

            item.button:SetScript('OnEnter', function(self)
                if item.submenu and self:IsEnabled() then
                    panel:OpenChild(item)
                else
                    panel:CloseChild()
                end
                if self:IsEnabled() then
                    AimItem(item, true)
                end
            end)
            item.button:SetScript('OnLeave', function()
                AimItem(item, false)
            end)

            self.items[index] = item
        end

        item.divider = divider
        item.tex:SetShown(divider)
        item.button:SetShown(not divider)
        gui:SetRowSelection(item.button, 0, 0, true)
        return item
    end

    ---Lays the entries out and sizes the panel, the caller places it
    ---@param entries table[]
    function panel:Fill(entries)
        self:CloseChild()
        local pad = 1
        local width, y = MIN_WIDTH, pad

        for index, entry in ipairs(entries) do
            local item = self:Acquire(index, entry.divider == true)

            if entry.divider then
                item.tex:ClearAllPoints()
                item.tex:NCSetPoint('TOPLEFT', frame, 'TOPLEFT', pad, -(y + (DIVIDER_HEIGHT - theme.borderSize) / 2))
                item.tex:NCSetPoint('TOPRIGHT', frame, 'TOPRIGHT', -pad, -(y + (DIVIDER_HEIGHT - theme.borderSize) / 2))
                y = y + DIVIDER_HEIGHT
            else
                gui:ApplyFont(item.text, 'normal')
                item.text:SetText(entry.text or '')
                gui:ApplyFont(item.note, 'normal')
                item.note:SetText(entry.note or '')
                item.button:SetEnabled(not entry.disabled)

                -- Restyle repaints the label below and SetTextColor's alpha overrides SetAlpha on a
                -- FontString, so the dim has to ride the color rather than sit beside it
                item.disabled = entry.disabled == true
                item.selected = entry.selected == true
                item.submenu = entry.submenu
                item.arrow:SetShown(entry.submenu ~= nil)
                local inset = theme.popupTextInset
                local rightInset = inset
                if entry.submenu then
                    rightInset = rightInset + ARROW_SIZE + inset
                elseif entry.note then
                    rightInset = rightInset + item.note:GetStringWidth() + inset
                end
                item.text:NCSetPoint('RIGHT', item.button, 'RIGHT', -rightInset, 0)

                local onClick = entry.onClick
                item.button:SetScript('OnClick', function()
                    if item.submenu then
                        panel:OpenChild(item)
                        return
                    end
                    -- While the clicked button still shows, a ReloadUI after it hid was blocked
                    if onClick then
                        Core:SafeCall(onClick)
                    end
                    -- A menu onClick opened isn't armed yet and stays
                    if gui._contextMenu.armed then
                        gui:CloseContextMenu()
                    end
                end)

                item.button:ClearAllPoints()
                item.button:NCSetPoint('TOPLEFT', frame, 'TOPLEFT', 1, -y)
                item.button:NCSetPoint('TOPRIGHT', frame, 'TOPRIGHT', -1, -y)

                -- Unbounded, as the row's last width may cut the text short
                width = max(width, item.text:GetUnboundedStringWidth() + inset + rightInset)
                y = y + theme.popupRowHeight
            end
        end

        -- Hide any rows left over from a longer previous menu
        for index = #entries + 1, #self.items do
            self.items[index].tex:Hide()
            self.items[index].button:Hide()
        end

        self:Restyle()
        frame:NCSetSize(min(width, MAX_WIDTH), y + pad)
    end

    ---Opens a row's submenu beside it, on the left when the right side has no room
    ---@param item table
    function panel:OpenChild(item)
        local child = self.child
        if child and child.owner == item and child.frame:IsShown() then return end
        self:CloseChild()

        child = child or NewPanel(gui, frame)
        self.child = child
        child:Fill(item.submenu)
        child.owner = item
        AimItem(item, true)

        local childFrame = child.frame
        childFrame:ClearAllPoints()
        local right = item.button:GetRight()
        if right and right + childFrame:GetWidth() > UIParent:GetRight() then
            childFrame:NCSetPoint('TOPRIGHT', item.button, 'TOPLEFT', -1, 1)
        else
            childFrame:NCSetPoint('TOPLEFT', item.button, 'TOPRIGHT', 1, 1)
        end
        childFrame:Show()
    end

    function panel:CloseChild()
        local child = self.child
        if not child then return end
        local owner = child.owner
        child.owner = nil
        child.frame:Hide()
        if owner then
            AimItem(owner, false)
        end
    end

    ---@return boolean
    function panel:ContainsMouse()
        if frame:IsMouseOver() then return true end
        local child = self.child
        return child ~= nil and child.frame:IsShown() and child:ContainsMouse()
    end

    gui.RegisterCallback(panel, 'ThemeChanged', function() panel:Restyle() end)
    return panel
end

-- Menu --

-- One root menu per instance, built on first use
---@param gui table
---@return table menu
local function EnsureMenu(gui)
    if gui._contextMenu then
        return gui._contextMenu
    end

    local menu = NewPanel(gui)
    gui._contextMenu = menu

    -- Match Blizzard's menus, which close on a click outside them
    local frame = menu.frame
    frame:SetScript('OnShow', function(self) self:RegisterEvent('GLOBAL_MOUSE_DOWN') end)
    frame:SetScript('OnEvent', function(_, _, button)
        if button ~= 'LeftButton' and button ~= 'RightButton' then return end
        -- A menu opened on mouse-down would otherwise close on that same press
        if not menu.armed then return end
        if menu:ContainsMouse() then return end
        gui:CloseContextMenu()
    end)

    return menu
end

---Opens a context menu at the cursor, an empty list only closes the open one
---@param entries KajiGUIContextMenuEntry[]
function InstanceMixin:ShowContextMenu(entries)
    local gui = self
    local menu = EnsureMenu(gui)

    gui:CloseContextMenu()
    if not entries or not entries[1] then return end

    menu:Fill(entries)

    -- Cursor position is in screen pixels, so it has to be taken back into UIParent's scale
    local frame = menu.frame
    local scale = UIParent:GetEffectiveScale()
    local cursorX, cursorY = GetCursorPosition()
    frame:ClearAllPoints()
    frame:SetPoint('TOPLEFT', UIParent, 'BOTTOMLEFT', cursorX / scale, cursorY / scale)

    menu.armed = false
    frame:Show()
    RunNextFrame(function() menu.armed = true end)
end

---Closes the open context menu, if any
function InstanceMixin:CloseContextMenu()
    local menu = self._contextMenu
    if not menu then return end
    menu.armed = false
    menu.frame:Hide()
end

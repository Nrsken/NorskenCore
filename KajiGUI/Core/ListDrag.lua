---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin

--[[
# ListDrag

Dragging rows within a scrolling list: a ghost follows the cursor, the list scrolls near its edges, a
closed section the drag rests on opens and the drop lands on mouse up. Escape cancels. The list finds
and marks the spot under the cursor, a line before or after a row comes from ShowLine

## Example

local drag = gui:CreateListDrag({ owner = frame, scrollFrame = sf, scrollChild = sc, scrollbar = bar,
    iconSize = 26, iconInset = 2, find = Find, mark = Mark, onDrop = Move, onChange = Repaint })
drag:Begin({ key = key }, row, { icon = icon, text = text })
]]

local GetCursorPosition = GetCursorPosition
local InCombatLockdown = InCombatLockdown
local CreateFrame = CreateFrame
local UIParent = UIParent
local max = math.max
local min = math.min
local Mixin = Mixin

local GHOST_OFFSET = 12 -- Right of the cursor
local LINE_HEIGHT = 2
local SCROLL_EDGE = 24 -- How close to the top or bottom a drag starts scrolling
local SCROLL_SPEED = 300 -- Pixels a second at the very edge
local OPEN_ON_HOVER = 0.6 -- Seconds a drag rests on a closed section to open it

---@class KajiListDragMixin
local ListDragMixin = {}

---The line between row and its neighbor, centered in the gap between them
---@param row Frame
---@param position 'before'|'after'
---@param gap number
---@param left? Region where the line starts, the row by default
function ListDragMixin:ShowLine(row, position, gap, left)
    local accent = self._gui.theme.accent
    local edge = position == 'before' and 'TOP' or 'BOTTOM'
    local y = position == 'before' and (gap + LINE_HEIGHT) / 2 or -(gap + LINE_HEIGHT) / 2
    local line = self._line
    line:SetColorTexture(accent[1], accent[2], accent[3], 1)
    line:ClearAllPoints()
    line:NCSetPoint('LEFT', left or row, edge .. 'LEFT', 0, y)
    line:NCSetPoint('RIGHT', row, edge .. 'RIGHT', 0, y)
    line:Show()
end

---@return table? state the drag that was running
function ListDragMixin:Stop()
    local state = self.state
    self.state = nil
    self:SetScript('OnUpdate', nil)
    self:UnregisterEvent('GLOBAL_MOUSE_UP')
    self._ghost:EnableKeyboard(false)
    self._ghost:Hide()
    self._line:Hide()
    if state then
        self._opts.mark(state, nil)
    end
    self._opts.onChange()
    return state
end

-- Faster the closer the cursor is to the edge
---@param y number the cursor, in screen pixels
---@param elapsed number
function ListDragMixin:EdgeScroll(y, elapsed)
    local opts = self._opts
    local scrollbar = opts.scrollbar
    local top, bottom = opts.scrollFrame:GetTop(), opts.scrollFrame:GetBottom()
    local cy = y / opts.scrollFrame:GetEffectiveScale()
    if not (top and scrollbar:IsShown() and cy <= top and cy >= bottom) then return end

    local step = 0
    if cy > top - SCROLL_EDGE then
        step = -SCROLL_SPEED * elapsed * (1 - (top - cy) / SCROLL_EDGE)
    end
    if cy < bottom + SCROLL_EDGE then
        step = SCROLL_SPEED * elapsed * (1 - (cy - bottom) / SCROLL_EDGE)
    end
    if step ~= 0 then
        local low, high = scrollbar:GetMinMaxValues()
        scrollbar:SetValue(max(low, min(high, scrollbar:GetValue() + step)))
    end
end

---@param elapsed number
function ListDragMixin:Step(elapsed)
    local state, opts = self.state, self._opts
    local x, y = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale()
    self._ghost:ClearAllPoints()
    self._ghost:SetPoint('LEFT', UIParent, 'BOTTOMLEFT', x / scale + GHOST_OFFSET, y / scale)
    self:EdgeScroll(y, elapsed)

    local row, target, position
    if opts.scrollFrame:IsMouseOver() then
        row, target, position = opts.find(state, y / opts.scrollChild:GetEffectiveScale())
    end
    if target ~= state.target then
        state.hoverTime = 0
    end
    state.target, state.position = target, position
    self._line:Hide()
    opts.mark(state, row)

    -- Resting on a closed section opens it, so a row can be dropped between its children
    if position == 'into' and opts.canOpen and opts.canOpen(row) then
        state.hoverTime = state.hoverTime + elapsed
        if state.hoverTime >= OPEN_ON_HOVER then
            state.hoverTime = 0
            opts.open(row)
        end
    end
end

---@param state table the list's own fields, as the key moved
---@param row Frame
---@param ghost KajiListDragGhost
function ListDragMixin:Begin(state, row, ghost)
    local theme = self._gui.theme
    state.hoverTime = 0
    self.state = state

    local frame, icon, label = self._ghost, self._ghostIcon, self._ghostLabel
    Kaji.RefreshBackdrop(frame)
    frame:NCSetSize(row:GetWidth(), row:GetHeight())
    Core:SetIconArt(icon, ghost.icon)
    icon:SetTexCoord(theme.iconCrop, 1 - theme.iconCrop, theme.iconCrop, 1 - theme.iconCrop)
    icon:SetVertexColor(1, 1, 1, 1)
    if ghost.look then
        ghost.look(icon)
    end
    icon:SetShown(ghost.icon ~= nil)
    self._gui:ApplyFont(label, 'normal')
    label:SetText(ghost.text)
    label:SetTextColor(theme.textPrimary[1], theme.textPrimary[2], theme.textPrimary[3], 1)
    label:ClearAllPoints()
    label:NCSetPoint('LEFT', ghost.icon and icon or frame, ghost.icon and 'RIGHT' or 'LEFT', 6, 0)
    label:NCSetPoint('RIGHT', frame, 'RIGHT', -theme.paddingSmall, 0)
    frame:Show()
    -- Keyboard capture is protected in combat, so Escape doesn't cancel there
    if not InCombatLockdown() then
        frame:EnableKeyboard(true)
    end

    self._opts.onChange()
    self:RegisterEvent('GLOBAL_MOUSE_UP')
    self:SetScript('OnUpdate', self.Step)
    self:Step(0)
end

---@param opts KajiListDragOptions
---@return KajiListDrag
function InstanceMixin:CreateListDrag(opts)
    ---@type KajiListDrag
    local drag = Mixin(CreateFrame('Frame', nil, opts.owner), ListDragMixin)
    drag._gui, drag._opts = self, opts

    local ghost = CreateFrame('Frame', nil, UIParent, 'BackdropTemplate')
    ghost:SetFrameStrata('TOOLTIP')
    self:SetBackdrop(ghost, Kaji.DRAG_GHOST)
    ghost:Hide()
    drag._ghost = ghost

    local icon = ghost:CreateTexture(nil, 'ARTWORK')
    icon:NCDisablePixelSnap()
    icon:NCSetSize(opts.iconSize, opts.iconSize)
    icon:NCSetPoint('LEFT', ghost, 'LEFT', opts.iconInset, 0)
    drag._ghostIcon = icon

    local label = ghost:CreateFontString(nil, 'OVERLAY')
    label:SetJustifyH('LEFT')
    label:SetWordWrap(false)
    drag._ghostLabel = label

    -- Above the rows, so the line is never covered by a hovered row's background
    local layer = CreateFrame('Frame', nil, opts.scrollChild)
    layer:SetAllPoints(opts.scrollChild)
    layer:SetFrameLevel(opts.scrollChild:GetFrameLevel() + 20)
    local line = layer:CreateTexture(nil, 'OVERLAY')
    line:NCDisablePixelSnap()
    line:NCSetHeight(LINE_HEIGHT)
    line:Hide()
    drag._line = line

    drag:SetScript('OnEvent', function(self, _, button)
        if button ~= 'LeftButton' then return end
        local state = self:Stop()
        if state and state.target ~= nil then
            Core:SafeCall(opts.onDrop, state)
        end
    end)
    ghost:SetScript('OnKeyDown', function(self, key)
        self:SetPropagateKeyboardInput(key ~= 'ESCAPE')
        if key == 'ESCAPE' then
            drag:Stop()
        end
    end)
    return drag
end

---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local EaseOutCubic = Core.Animations.EaseOutCubic
local Animations = Core.Animations

--[[
# SortableStack

A drag-sortable list of icon rows in groups, joined by one spine through the icons

## Example

row:Widget('SortableStack', nil, {
    id = 'layers', -- Names the list across rebuilds, so rows glide and the moved one flashes
    groups = {
        {
            label = '1',
            items = {
                {
                    key = 'buffs',
                    text = L['Buffs'],
                    description = L['A muted line under the name'],
                    icon = iconPath,
                    iconColor = { 1, 1, 1, 1 },
                    iconCoords = { 0, 0.5, 0, 0.5 }, -- One cell of a sprite sheet
                    iconBare = false, -- No black border
                    locked = false,
                },
            },
        },
    },
    sharedCaption = L['Shared %s'], -- A shared group's caption, given its label
    spine = true,
    highlight = selectedKey, -- Drawn selected
    onMove = function(key, targetKey, position) end, -- 'before', 'after' or 'into'
    onHover = function(key, targetKey, position) end, -- A nil key once the drag ends
    onStep = function(key, dir) end, -- Up and down arrows on every row, 1 is up
    onFocus = function(key) end, -- The row under the cursor outside a drag
    onClick = function(key) end,
    canDrop = function(key, targetKey, position) return true end,
})
]]

local GetCursorPosition = GetCursorPosition
local InCombatLockdown = InCombatLockdown
local SetCursorByMode = SetCursorByMode
local CreateFrame = CreateFrame
local ResetCursor = ResetCursor
local strupper = string.upper
local format = string.format
local SetCursor = SetCursor
local UIParent = UIParent
local GetTime = GetTime
local ipairs = ipairs
local select = select
local abs = math.abs
local min = math.min
local Mixin = Mixin
local pairs = pairs
local PI = math.pi
local type = type

local After = C_Timer.After

local WIDGET_TYPE = 'SortableStack'
local ICON_SIZE = 24
local TEXT_GAP = 8
local SPINE_X = ICON_SIZE / 2 -- Through the middle of the top-level icons
local CHILD_INDENT = 28 -- How far a shared group's rows step in
local STEP_SIZE = 12
local STEP_BUTTON = STEP_SIZE + 8
local STRIPE_ALPHA = 0.05 -- The wash a striped card row uses
local STRIPE_BLEED = 4 -- Past the rows into the card's padding
local DROP_LINE = 2
-- The share of a row, top and bottom, that drops before or after rather than into
local EDGE = 0.25
local INTO_ALPHA = 0.14
local DRAG_ALPHA = 0.25
-- Seconds a stack waits after a row's OnLeave before it lets go of the focus
local BLUR_DELAY = 0.08
local MOVE_TIME = 0.22 -- A row's glide to its new place
-- Hover waits out the glide or names flicker as the page rebuilds
local SETTLE_TIME = MOVE_TIME + 0.08
local FLASH_TIME = 0.8 -- The moved row's accent wash fading out
local FADE_TIME = 0.25 -- Lines and captions fading back in after a move
-- How fast the drop line slides to a new seam, per second as a share of the distance
local LINE_SPEED = 18
local GHOST_ALPHA = 0.95

-- Each named list's last row positions and moved row, kept across pooled rebuilds
local memory = {}

---@param cursor number|string Enum.CursorMode value or built-in cursor name
local function ApplyCursor(cursor)
    if type(cursor) == 'number' then
        SetCursorByMode(cursor)
    else
        SetCursor(cursor)
    end
end

---@class KajiGUISortableStackMixin
local StackMixin = {}

-- Rows --

---@return boolean
function StackMixin:IsSettling()
    return self._settleUntil ~= nil and GetTime() < self._settleUntil
end

---Starts the hold on the hover color for a list that is about to rebuild after a move
function StackMixin:Settle()
    if self._config.id then
        memory[self._config.id].settle = GetTime() + SETTLE_TIME
    end
end

-- Tracked from OnEnter and OnLeave as IsMouseOver is true for both rows on a shared seam
---@param row table
---@return boolean
local function IsRowHovered(row)
    return row.hovered or row.steps[1].hovered or row.steps[2].hovered
end

---@param row table
function StackMixin:PaintRow(row)
    local theme = self.gui.theme
    local item = row.item
    local selected = item.key == self._config.highlight
    local settled = not self.drag and not self:IsSettling()
    local hovered = settled and not item.locked and IsRowHovered(row)

    local name = selected and theme.accent or (item.locked and theme.textMuted or theme.textPrimary)
    row.nameColor(hovered and theme.accent or name)
    row.description:SetTextColor(theme.textMuted[1], theme.textMuted[2], theme.textMuted[3], 1)
    row.stripe:SetColorTexture(1, 1, 1, STRIPE_ALPHA)

    for _, step in ipairs(row.steps) do
        step:SetHovered(settled and step.hovered == true)
    end

    row:SetAlpha(self.drag and self.drag.key == row.key and DRAG_ALPHA or 1)
end

-- A tween for one value, driven by its own frame while it runs
---@param frame Frame
---@param apply fun(value: number)
---@param duration number
---@return fun(to: number, from: number?)
local function Tween(frame, apply, duration)
    local driver = CreateFrame('Frame', nil, frame)
    local from, to, elapsed = 0, 0, 0
    local current = 0
    driver:Hide()
    driver:SetScript('OnUpdate', function(self, dt)
        elapsed = elapsed + dt
        local t = min(elapsed / duration, 1)
        current = from + (to - from) * EaseOutCubic(t)
        apply(current)
        if t >= 1 then
            self:Hide()
        end
    end)
    return function(target, start)
        from, to, elapsed = start or current, target, 0
        if from == to then
            current = to
            apply(to)
            driver:Hide()
            return
        end
        driver:Show()
    end
end

---@return KajiGUISortableStackRow row
function StackMixin:AcquireRow(index)
    if self.rows[index] then
        return self.rows[index]
    end
    local gui = self.gui
    local theme = gui.theme

    ---@type KajiGUISortableStackRow
    local row = CreateFrame('Button', nil, self)
    row:NCSetHeight(theme.iconRowHeight)
    row.stack = self

    local stripe = row:CreateTexture(nil, 'BACKGROUND')
    stripe:NCSetPoint('TOPLEFT', row, 'TOPLEFT', -STRIPE_BLEED, 0)
    stripe:NCSetPoint('BOTTOMRIGHT', row, 'BOTTOMRIGHT', STRIPE_BLEED, 0)
    row.stripe = stripe

    -- Hover leaves the background alone so the zebra never breaks, only a moved row washes
    local flash = row:CreateTexture(nil, 'BACKGROUND', nil, 2)
    flash:SetAllPoints(stripe)
    flash:SetColorTexture(theme.accent[1], theme.accent[2], theme.accent[3], 0)
    row.flash = Tween(row, function(a)
        local ac = gui.theme.accent
        flash:SetColorTexture(ac[1], ac[2], ac[3], a)
    end, FLASH_TIME)

    local iconBorder = row:CreateTexture(nil, 'ARTWORK', nil, 1)
    iconBorder:NCSetSize(ICON_SIZE, ICON_SIZE)
    iconBorder:NCSetPoint('LEFT', row, 'LEFT', 0, 0)
    iconBorder:SetColorTexture(0, 0, 0, 1)
    row.iconBorder = iconBorder

    local icon = row:CreateTexture(nil, 'ARTWORK', nil, 2)
    row.icon = icon

    local label = row:CreateFontString(nil, 'OVERLAY')
    label:SetJustifyH('LEFT')
    label:SetWordWrap(false)
    gui:ApplyFont(label, 'normal')
    row.label = label
    local nameColor = Animations:CreateColorAnimator(row, function(r, g, b, a) label:SetTextColor(r, g, b, a) end, theme.textPrimary, 0.12)
    row.nameColor = function(color) nameColor(color[1], color[2], color[3], color[4] or 1) end

    local description = row:CreateFontString(nil, 'OVERLAY')
    description:SetJustifyH('LEFT')
    description:SetWordWrap(false)
    gui:ApplyFont(description, 'small')
    row.description = description

    -- Up then down at the right edge, the arrow art points down so up turns it over
    row.steps = {}
    for i, dir in ipairs({ 1, -1 }) do
        local step = gui:CreateIconButton(row, theme.stepperTexture, STEP_SIZE)
        step:NCSetSize(STEP_BUTTON, theme.iconRowHeight)
        step:NCSetPoint('RIGHT', row, 'RIGHT', -(2 - i) * STEP_BUTTON, 0)
        step.icon:ClearAllPoints()
        step.icon:NCSetSize(STEP_SIZE, STEP_SIZE)
        step.icon:SetPoint('CENTER')
        step.icon:SetRotation(dir > 0 and PI or 0)
        step:SetScript('OnClick', function()
            local onStep = self._config.onStep
            if not onStep then return end
            if self._config.id then
                memory[self._config.id].moved = row.key
            end
            self:Settle()
            Core:SafeCall(onStep, row.key, dir)
        end)
        -- The row lights with it and nothing hovers while a move settles
        step._onEnter = function()
            step.hovered = true
            self:PaintRow(row)
        end
        step._onLeave = function()
            step.hovered = false
            self:PaintRow(row)
            self:QueueBlur()
        end
        row.steps[i] = step
    end

    row:RegisterForDrag('LeftButton')
    row:SetScript('OnDragStart', function(r) r.stack:BeginDrag(r) end)
    row:SetScript('OnClick', function(r)
        local onClick = r.stack._config.onClick
        if onClick and not r.stack.drag then
            Core:SafeCall(onClick, r.key)
        end
    end)
    row:SetScript('OnEnter', function(r)
        local stack = r.stack
        r.hovered = true
        stack._blurToken = (stack._blurToken or 0) + 1 -- Voids a pending blur from the row just left
        stack:PaintRow(r)
        if not r.item.locked and not stack.drag then
            ApplyCursor(stack.gui.theme.dragCursor)
        end
        if not stack.drag and stack._config.onFocus then
            Core:SafeCall(stack._config.onFocus, r.key)
        end
    end)
    row:SetScript('OnLeave', function(r)
        local stack = r.stack
        r.hovered = false
        if not stack.drag then
            ResetCursor()
        end
        stack:PaintRow(r)
        stack:QueueBlur()
    end)

    ---@type KajiGUISortableStackGlide
    local driver = CreateFrame('Frame', nil, row)
    driver:Hide()
    driver:SetScript('OnUpdate', function(_, dt)
        driver.elapsed = driver.elapsed + dt
        local t = min(driver.elapsed / MOVE_TIME, 1)
        local e = EaseOutCubic(t)
        local x = driver.fromX + (driver.toX - driver.fromX) * e
        local y = driver.fromY + (driver.toY - driver.fromY) * e
        row:ClearAllPoints()
        row:SetPoint('TOPLEFT', self, 'TOPLEFT', x, -y)
        row:SetPoint('TOPRIGHT', self, 'TOPRIGHT', 0, -y)
        if t >= 1 then
            driver:Hide()
            row:ClearAllPoints()
            row:NCSetPoint('TOPLEFT', self, 'TOPLEFT', driver.toX, -driver.toY)
            row:NCSetPoint('TOPRIGHT', self, 'TOPRIGHT', 0, -driver.toY)
        end
    end)
    row.glide = driver

    self.rows[index] = row
    return row
end

---@return table caption
function StackMixin:AcquireCaption(index)
    local caption = self.captions[index]
    if caption then
        return caption
    end

    caption = CreateFrame('Frame', nil, self)
    caption:NCSetHeight(self.gui.theme.captionHeight)
    local text = caption:CreateFontString(nil, 'OVERLAY')
    text:SetJustifyH('LEFT')
    text:NCSetPoint('LEFT', caption, 'LEFT', CHILD_INDENT, 0)
    self.gui:ApplyFont(text, 'small')
    caption.text = text

    local rule = caption:CreateTexture(nil, 'ARTWORK')
    rule:NCSetHeight(1)
    rule:NCSetPoint('LEFT', text, 'RIGHT', TEXT_GAP, 0)
    rule:NCSetPoint('RIGHT', caption, 'RIGHT', 0, 0)
    rule:NCDisablePixelSnap()
    caption.rule = rule

    self.captions[index] = caption
    return caption
end

---One of the pooled line textures, a spine or an elbow
---@param kind string
---@param index number
---@return Texture
function StackMixin:AcquireLine(kind, index)
    local pool = self.lines[kind]
    local tex = pool[index]
    if tex then
        return tex
    end

    tex = self:CreateTexture(nil, 'ARTWORK')
    tex:NCDisablePixelSnap()
    pool[index] = tex
    return tex
end

-- Layout --

---Places one row with its icon, name and description, gliding from where it was last drawn
---@param row table
---@param item table
---@param x number left inset
---@param y number top offset
---@param striped boolean
---@param last table? the list's positions from its previous render
function StackMixin:PlaceRow(row, item, x, y, striped, last)
    row.item, row.key = item, item.key

    local hasIcon = item.icon ~= nil
    local bare = item.iconBare == true
    row.iconBorder:SetShown(hasIcon and not bare)
    row.icon:SetShown(hasIcon)
    if hasIcon then
        local inset = bare and 0 or 1
        row.icon:ClearAllPoints()
        row.icon:NCSetPoint('TOPLEFT', row.iconBorder, 'TOPLEFT', inset, -inset)
        row.icon:NCSetPoint('BOTTOMRIGHT', row.iconBorder, 'BOTTOMRIGHT', -inset, inset)
        row.icon:SetTexture(item.icon)
        local coords, tint = item.iconCoords, item.iconColor
        if coords then
            row.icon:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
        else
            local crop = self.gui.theme.iconCrop
            row.icon:SetTexCoord(crop, 1 - crop, crop, 1 - crop)
        end
        row.icon:SetVertexColor(tint and tint[1] or 1, tint and tint[2] or 1, tint and tint[3] or 1, tint and (tint[4] or 1) or 1)
    end

    local textX = hasIcon and (ICON_SIZE + TEXT_GAP) or 0
    local stepping = self._config.onStep ~= nil and not item.locked
    local textRight = stepping and -(STEP_BUTTON * 2 + 4) or 0
    local hasDescription = item.description ~= nil and item.description ~= ''
    row.label:ClearAllPoints()
    row.description:ClearAllPoints()
    if hasDescription then
        row.label:NCSetPoint('BOTTOMLEFT', row, 'LEFT', textX, 1)
        row.label:NCSetPoint('RIGHT', row, 'RIGHT', textRight, 0)
        row.description:NCSetPoint('TOPLEFT', row, 'LEFT', textX, -1)
        row.description:NCSetPoint('RIGHT', row, 'RIGHT', textRight, 0)
    else
        row.label:NCSetPoint('LEFT', row, 'LEFT', textX, 0)
        row.label:NCSetPoint('RIGHT', row, 'RIGHT', textRight, 0)
    end
    row.label:SetText(item.text or '')
    row.description:SetText(hasDescription and item.description or '')
    row.description:SetShown(hasDescription)
    row.stripe:SetShown(striped)
    for _, step in ipairs(row.steps) do
        step:SetShown(stepping)
    end

    row:Show()
    self:PaintRow(row)

    local was = last and last[item.key]
    if was and (abs(was.x - x) > 0.5 or abs(was.y - y) > 0.5) then
        local glide = row.glide
        glide.fromX, glide.fromY, glide.toX, glide.toY, glide.elapsed = was.x, was.y, x, y, 0
        glide:Show()
        glide:GetScript('OnUpdate')(glide, 0)
    else
        row.glide:Hide()
        row:ClearAllPoints()
        row:NCSetPoint('TOPLEFT', self, 'TOPLEFT', x, -y)
        row:NCSetPoint('TOPRIGHT', self, 'TOPRIGHT', 0, -y)
    end
end

---Lays every group out top to bottom and reports the height up to the row
function StackMixin:Render()
    local theme = self.gui.theme
    local config = self._config
    local used = { spine = 0, elbow = 0 }
    local rowCount, captionCount = 0, 0
    local y = 0
    local lineColor = theme.widgetBorder

    local store = config.id and memory[config.id]
    if config.id and not store then
        store = { positions = {} }
        memory[config.id] = store
    end
    local last = store and store.positions
    local now = {}
    local moved = false

    local function Line(kind)
        used[kind] = used[kind] + 1
        local tex = self:AcquireLine(kind, used[kind])
        tex:ClearAllPoints()
        tex:SetColorTexture(lineColor[1], lineColor[2], lineColor[3], 1)
        tex:Show()
        return tex
    end

    -- Spine stops, top-level icons leave a gap and elbow junctions are points
    local stops = {}
    local function Place(item, x, top)
        rowCount = rowCount + 1
        local row = self:AcquireRow(rowCount)
        self:PlaceRow(row, item, x, top, rowCount % 2 == 0, last)
        now[item.key] = { x = x, y = top }
        if last and last[item.key] and (last[item.key].x ~= x or last[item.key].y ~= top) then
            moved = true
        end
        return row
    end

    for _, group in ipairs(config.groups or {}) do
        local items = group.items
        if #items == 1 then
            local item = items[1]
            Place(item, 0, y)
            stops[#stops + 1] = { y = y + theme.iconRowHeight / 2, half = item.icon and ICON_SIZE / 2 or 0, spine = item.icon ~= nil }
            y = y + theme.iconRowHeight
        else
            captionCount = captionCount + 1
            local caption = self:AcquireCaption(captionCount)
            caption:ClearAllPoints()
            caption:NCSetPoint('TOPLEFT', self, 'TOPLEFT', 0, -y)
            caption:NCSetPoint('TOPRIGHT', self, 'TOPRIGHT', 0, -y)
            local text = config.sharedCaption and format(config.sharedCaption, group.label or '') or (group.label or '')
            caption.text:SetText(strupper(text))
            caption.text:SetTextColor(theme.textMuted[1], theme.textMuted[2], theme.textMuted[3], 1)
            caption.rule:SetColorTexture(theme.widgetBorder[1], theme.widgetBorder[2], theme.widgetBorder[3], 1)
            caption:Show()
            y = y + theme.captionHeight

            for _, item in ipairs(items) do
                Place(item, CHILD_INDENT, y)
                local middle = y + theme.iconRowHeight / 2
                local elbow = Line('elbow')
                elbow:NCSetHeight(1)
                elbow:NCSetPoint('LEFT', self, 'TOPLEFT', SPINE_X, -middle)
                elbow:NCSetPoint('RIGHT', self, 'TOPLEFT', CHILD_INDENT - 3, -middle)
                stops[#stops + 1] = { y = middle, half = 0, spine = true }
                y = y + theme.iconRowHeight
            end
        end
    end

    -- The spine in segments between stops, so it never shows through an icon's transparency
    if config.spine ~= false then
        for i = 2, #stops do
            local a, b = stops[i - 1], stops[i]
            if a.spine and b.spine then
                local top, bottom = a.y + a.half, b.y - b.half
                if bottom > top then
                    local seg = Line('spine')
                    seg:NCSetWidth(1)
                    seg:NCSetPoint('TOP', self, 'TOPLEFT', SPINE_X, -top)
                    seg:NCSetHeight(bottom - top)
                end
            end
        end
    end

    for i = rowCount + 1, #self.rows do
        self.rows[i]:Hide()
    end
    for i = captionCount + 1, #self.captions do
        self.captions[i]:Hide()
    end
    for kind, pool in pairs(self.lines) do
        for i = used[kind] + 1, #pool do
            pool[i]:Hide()
        end
    end

    local fadeTargets = {}
    for _, pool in pairs(self.lines) do
        for _, tex in ipairs(pool) do
            fadeTargets[#fadeTargets + 1] = tex
        end
    end
    for _, caption in ipairs(self.captions) do
        fadeTargets[#fadeTargets + 1] = caption
    end
    if moved then
        self.lineFade(1, 0)
    else
        self.lineFade(1, 1)
    end
    self._fadeTargets = fadeTargets

    if store then
        store.positions = now
        self._settleUntil = store.settle
        local remaining = store.settle and (store.settle - GetTime())
        if remaining and remaining > 0 then
            local config = self._config
            After(remaining, function()
                if self._config ~= config then return end -- Rebuilt or released meanwhile
                for _, row in ipairs(self.rows) do
                    if row:IsShown() then
                        self:PaintRow(row)
                    end
                end
            end)
        end
        local key = store.moved
        store.moved = nil
        if key then
            for _, row in ipairs(self.rows) do
                if row:IsShown() and row.key == key then
                    row.flash(0, 0.35)
                end
            end
        end
    end

    local height = y > 0 and y or theme.iconRowHeight
    self:NCSetHeight(height)
    local owner = self:GetParent()
    if owner and owner.SetWidgetHeight then
        owner:SetWidgetHeight(self, height)
    end
end

---Deferred as the old row's OnLeave fires before the next one's OnEnter
function StackMixin:QueueBlur()
    self._blurToken = (self._blurToken or 0) + 1
    local token = self._blurToken
    After(BLUR_DELAY, function()
        if token ~= self._blurToken or self.drag then return end
        for _, row in ipairs(self.rows) do
            if row:IsShown() then
                self:PaintRow(row)
            end
        end
        if not self._config.onFocus then return end
        for _, row in ipairs(self.rows) do
            if row:IsShown() and IsRowHovered(row) then return end
        end
        Core:SafeCall(self._config.onFocus, nil)
    end)
end

-- Drag --

---The row under the cursor and where on it the drop would go, nil when no spot is allowed
---@return table? row, string? position
function StackMixin:FindDropTarget()
    local drag = self.drag
    local canDrop = self._config.canDrop
    for _, row in ipairs(self.rows) do
        if row:IsShown() and row.key ~= drag.key and row:IsMouseOver() then
            local _, cursorY = GetCursorPosition()
            local share = (row:GetTop() - cursorY / row:GetEffectiveScale()) / row:GetHeight()
            local position = share < EDGE and 'before' or (share > 1 - EDGE and 'after' or 'into')
            if not canDrop or select(2, Core:SafeCall(canDrop, drag.key, row.key, position)) == true then
                return row, position
            end
            return nil
        end
    end
    return nil
end

---@param row? table
function StackMixin:ShowDropMark(row)
    local drag = self.drag
    if not row then
        self.dropLine:Hide()
        self.intoFade(0)
        self._lineY = nil
        return
    end

    if drag.position == 'into' then
        self.dropLine:Hide()
        self._lineY = nil
        self.intoMark:ClearAllPoints()
        self.intoMark:NCSetPoint('TOPLEFT', row, 'TOPLEFT', -STRIPE_BLEED, 0)
        self.intoMark:NCSetPoint('BOTTOMRIGHT', row, 'BOTTOMRIGHT', STRIPE_BLEED, 0)
        self.intoFade(INTO_ALPHA, 0)
        return
    end

    self.intoFade(0)
    local accent = self.gui.theme.accent
    self.dropLine:SetColorTexture(accent[1], accent[2], accent[3], 1)
    local seam = (self:GetTop() - (drag.position == 'before' and row:GetTop() or row:GetBottom()))
    self._lineTargetY = seam
    if not self._lineY then
        self._lineY = seam
    end
    self.dropLine:Show()
end

---@param commit boolean drop on the current spot rather than cancel
function StackMixin:StopDrag(commit)
    local drag = self.drag
    if not drag then return end

    self.drag = nil
    self.dragFrame:SetScript('OnUpdate', nil)
    self.dragFrame:UnregisterEvent('GLOBAL_MOUSE_UP')
    self.ghost:EnableKeyboard(false)
    self.ghost:Hide()
    self.dropLine:Hide()
    self._lineY = nil
    self.intoFade(0)
    ResetCursor()
    for _, r in ipairs(self.rows) do
        if r:IsShown() then
            self:PaintRow(r)
        end
    end

    -- The preview goes back first, so a drop applies on top of the real state
    local config = self._config
    if config.onHover then
        Core:SafeCall(config.onHover, nil)
    end
    if commit and drag.target ~= nil and config.onMove then
        if config.id then
            memory[config.id].moved = drag.key
        end
        self:Settle()
        Core:SafeCall(config.onMove, drag.key, drag.target, drag.position)
    end
end

---@param elapsed number
function StackMixin:StepDrag(elapsed)
    local drag = self.drag
    local x, y = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale()
    self.ghost:ClearAllPoints()
    self.ghost:SetPoint('LEFT', UIParent, 'BOTTOMLEFT', x / scale + 12, y / scale)
    ApplyCursor(self.gui.theme.dragCursorHeld)

    if self._lineY and self._lineTargetY then
        self._lineY = self._lineY + (self._lineTargetY - self._lineY) * min(1, (elapsed or 0) * LINE_SPEED)
        self.dropLine:ClearAllPoints()
        self.dropLine:SetPoint('LEFT', self, 'TOPLEFT', -STRIPE_BLEED, -self._lineY)
        self.dropLine:SetPoint('RIGHT', self, 'TOPRIGHT', STRIPE_BLEED, -self._lineY)
    end

    local row, position = self:FindDropTarget()
    local target = row and row.key
    if drag.started and target == drag.target and position == drag.position then return end

    drag.started = true
    drag.target, drag.position = target, position
    self:ShowDropMark(row)

    -- Fires with the dragged key throughout, the target nil while nothing would take the drop
    local onHover = self._config.onHover
    if onHover then
        Core:SafeCall(onHover, drag.key, target, position)
    end
end

---@param row table
function StackMixin:BeginDrag(row)
    if not self._enabled or row.item.locked or self.drag then return end
    local theme = self.gui.theme

    self.drag = { key = row.key }
    Kaji.RefreshBackdrop(self.ghost)
    self.ghost:NCSetWidth(row:GetWidth())
    self.gui:ApplyFont(self.ghostLabel, 'normal')
    self.ghostLabel:SetText(row.item.text or '')
    self.ghostLabel:SetTextColor(theme.textPrimary[1], theme.textPrimary[2], theme.textPrimary[3], 1)
    self.ghost:Show()
    self.ghostFade(GHOST_ALPHA, 0)
    -- Keyboard capture is protected in combat, so Escape doesn't cancel there
    if not InCombatLockdown() then
        self.ghost:EnableKeyboard(true)
    end

    for _, r in ipairs(self.rows) do
        if r:IsShown() then
            self:PaintRow(r)
        end
    end
    self.dragFrame:RegisterEvent('GLOBAL_MOUSE_UP')
    self.dragFrame:SetScript('OnUpdate', function(_, elapsed) self:StepDrag(elapsed) end)
    self:StepDrag(0)
end

-- Pool --

---@param enabled boolean
function StackMixin:SetEnabled(enabled)
    self._enabled = enabled and true or false
    if not enabled then
        self:StopDrag(false)
    end
    self:SetAlpha(enabled and 1 or self.gui.theme.disabledAlpha)
end

function StackMixin:UpdateColors()
    self:Render()
end

---@param parent Frame
---@param _ any unused, the stack has no title
---@param config table
function StackMixin:OnAcquire(parent, _, config)
    self._config = config
    self._settleUntil = nil
    self._enabled = true
    self:SetParent(parent)
    self:ClearAllPoints()
    -- Keeps the row from stamping its own height back over the measured one
    self.explicitHeight = true
    self:SetAlpha(1)
    self:Show()
    self:Render()
end

function StackMixin:OnRelease()
    self:StopDrag(false)
    self._config = {}
    self.explicitHeight = nil
    for _, row in ipairs(self.rows) do
        row:Hide()
        row.item = nil
        row.key = nil
        row.hovered = nil
        for _, step in ipairs(row.steps) do
            step.hovered = nil
        end
        row.glide:Hide()
    end
    for _, caption in ipairs(self.captions) do
        caption:Hide()
    end
    for _, pool in pairs(self.lines) do
        for _, tex in ipairs(pool) do
            tex:Hide()
        end
    end
end

Kaji:RegisterWidgetType(WIDGET_TYPE, function(gui)
    ---@type KajiGUISortableStack
    local stack = CreateFrame('Frame', nil, gui._poolHost)
    stack.gui = gui
    stack.rows, stack.captions = {}, {}
    stack.lines = { spine = {}, elbow = {} }
    stack._config = {}
    stack._fadeTargets = {}

    stack.lineFade = Tween(stack, function(a)
        for _, region in ipairs(stack._fadeTargets) do
            region:SetAlpha(a)
        end
    end, FADE_TIME)

    -- Above the rows, so the drop marks are never covered by a row
    local overlay = CreateFrame('Frame', nil, stack)
    overlay:SetAllPoints(stack)
    overlay:SetFrameLevel(stack:GetFrameLevel() + 20)
    stack.overlay = overlay

    local dropLine = overlay:CreateTexture(nil, 'OVERLAY')
    dropLine:NCSetHeight(DROP_LINE)
    dropLine:Hide()
    stack.dropLine = dropLine

    local intoMark = overlay:CreateTexture(nil, 'ARTWORK')
    intoMark:SetColorTexture(1, 1, 1, 0)
    stack.intoMark = intoMark
    stack.intoFade = Tween(stack, function(a)
        local ac = gui.theme.accent
        intoMark:SetColorTexture(ac[1], ac[2], ac[3], a)
        dropLine:SetColorTexture(ac[1], ac[2], ac[3], 1)
    end, 0.12)

    local ghost = CreateFrame('Frame', nil, UIParent, 'BackdropTemplate')
    ghost:SetFrameStrata('TOOLTIP')
    gui:SetBackdrop(ghost, Kaji.DRAG_GHOST)
    ghost:NCSetHeight(gui.theme.iconRowHeight)
    ghost:Hide()
    stack.ghost = ghost
    stack.ghostFade = Tween(ghost, function(a) ghost:SetAlpha(a) end, 0.12)

    local ghostLabel = ghost:CreateFontString(nil, 'OVERLAY')
    ghostLabel:SetJustifyH('LEFT')
    ghostLabel:SetWordWrap(false)
    ghostLabel:NCSetPoint('LEFT', ghost, 'LEFT', 10, 0)
    ghostLabel:NCSetPoint('RIGHT', ghost, 'RIGHT', -6, 0)
    stack.ghostLabel = ghostLabel

    local dragFrame = CreateFrame('Frame', nil, stack)
    dragFrame:SetScript('OnEvent', function(_, _, button)
        if button == 'LeftButton' then
            stack:StopDrag(true)
        end
    end)
    stack.dragFrame = dragFrame

    ghost:SetScript('OnKeyDown', function(self, key)
        if key == 'ESCAPE' then
            self:SetPropagateKeyboardInput(false)
            stack:StopDrag(false)
        else
            self:SetPropagateKeyboardInput(true)
        end
    end)

    Mixin(stack, StackMixin)
    return stack
end)

-- Create --

---@param parent Frame
---@param label? string
---@param config KajiGUISortableStackConfig
---@return KajiGUISortableStack
function InstanceMixin:CreateSortableStack(parent, label, config)
    return self:BuildWidget(WIDGET_TYPE, parent, label, config)
end

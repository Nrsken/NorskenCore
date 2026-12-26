---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local pixel = Core.Pixel

--[[
# Card

A bordered card holding a stack of rows, with sections that fold. Pages build them through
page:Card, which tracks, gates and reflows the widgets

## Example

page:Card(L['Appearance'], 'all'):Row(40):Slider(L['Thickness'], { width = 0.5, value = db.Thickness })
]]

local CreateFrame = CreateFrame
local tinsert = table.insert
local floor = math.floor
local wipe = table.wipe
local ipairs = ipairs
local max = math.max
local Mixin = Mixin
local pairs = pairs
local PI = math.pi

local After = C_Timer.After

local CARD_TYPE = 'Card'
local HEADER_HEIGHT = 32
-- A body reaches this far past its rows on three sides, so a widget's glow still fits
-- inside its clip while it animates, the same as glow_small.png's falloff
local BODY_BLEED = 8

---@class KajiGUICardMixin
local CardMixin = {}

-- Section bodies --

---How far open a section is, 0 closed .. 1 open
---@param key any
---@return number
function CardMixin:GetSectionProgress(key)
    local anim = self._anims[key]
    return anim and anim.p or 1
end

---@param key any
---@return table? anim
function CardMixin:GetSectionAnim(key)
    return self._anims[key]
end

-- A body row grows out by the bleed so its rows stay where they'd be
---@param row Frame
---@param host Frame
---@param left number
---@param top number
---@param right number
local function PlaceRow(row, host, left, top, right)
    if row._isBody then
        left, top, right = left - BODY_BLEED, top - BODY_BLEED, right + BODY_BLEED
    end
    row:ClearAllPoints()
    row:NCSetPoint('TOPLEFT', host, 'TOPLEFT', left, -top)
    row:NCSetPoint('TOPRIGHT', host, 'TOPRIGHT', right, -top)
end

-- Sizes a body to the open part of its rows, then reflows the card
---@param body KajiGUIBodyMixin
local function RelayoutBody(body)
    local card = body._owner
    local theme = card.gui.theme
    local pad = theme.paddingSmall
    local y = 0
    for _, row in ipairs(body.rows) do
        local offset = y + (row._layoutOffsetY or 0)
        -- Rows sit in from the header, so its arrow hangs out to the left of them
        PlaceRow(row, body, BODY_BLEED + theme.sectionIndent + (row._layoutIndent or 0), BODY_BLEED + offset, -BODY_BLEED)
        y = y + (row._layoutHeight or 24) + (row._layoutSpacing or pad)
    end

    -- Clips only while it moves, as a settled body would cut off glows past a widget's edge
    -- The bottom is the edge that reveals, so only the other three get the bleed
    local progress = card:GetSectionProgress(body._key)
    local height = floor(y * progress + 0.5)
    body._layoutHeight = height
    body:NCSetHeight(max(height + BODY_BLEED, 1))
    body:SetClipsChildren(progress < 1)
    body:SetShown(height > 0)
    if body._parentBody then
        RelayoutBody(body._parentBody)
    else
        card:Relayout()
    end
end

-- A body stands in for the card to its rows, so they reflow it and it passes that on
---@class KajiGUIBodyMixin
local BodyMixin = {}

function BodyMixin:Relayout()
    RelayoutBody(self)
end

function BodyMixin:_onHeightChanged()
    local card = self._owner
    if card._onHeightChanged then
        card._onHeightChanged(card)
    end
end

---Starts a section body, rows added until EndBody are clipped to how far it's open
---A nested one is a sub-section's, inside the current section until EndNestedBody
---@param key any the section's key, stable across rebuilds
---@param nested? boolean
function CardMixin:BeginBody(key, nested)
    if nested then
        self:EndNestedBody()
    else
        self:EndBody()
    end
    local parent = self._body

    local body
    for _, b in ipairs(self._bodies) do
        if not b._inUse then
            body = b
            break
        end
    end
    if not body then
        body = Mixin(CreateFrame('Frame', nil, self.content), BodyMixin)
        body:SetClipsChildren(true)
        body._owner = self
        body.rows = {}
        self._bodies[#self._bodies + 1] = body
    end

    body._inUse = true
    body._key = key
    body._isBody = true
    body._parentBody = parent
    body:SetParent(parent or self.content)
    body:Show()
    self:AddRow(body, 1, 0)
    self._body = body
    RelayoutBody(body)
end

function CardMixin:EndBody()
    self._body = nil
end

---Ends a sub-section's body, back to the section around it
function CardMixin:EndNestedBody()
    local body = self._body
    if body and body._parentBody then
        self._body = body._parentBody
    end
end

---Eases a section's body open or shut, then calls onDone, reversing from where it is
---@param key any
---@param to 0|1
---@param onDone? fun()
---@return table anim
function CardMixin:AnimateSection(key, to, onDone)
    local running = self._anims[key]
    local header = running and running.header
    local anim = self.gui:StartFold(self._anims, key, to)
    anim.onDone, anim.header = onDone, header

    if not self._driver then
        self._driver = CreateFrame('Frame', nil, self)
    end
    self._driver:SetScript('OnUpdate', function(_, elapsed) self:StepSections(elapsed) end)
    return anim
end

---@param elapsed number
function CardMixin:StepSections(elapsed)
    local finished, running = Kaji.StepFolds(self._anims, elapsed)
    for _, anim in pairs(self._anims) do
        if anim.header then
            anim.header.arrow:SetRotation((1 - anim.p) * PI / 2)
        end
    end

    for _, body in ipairs(self._bodies) do
        if body._inUse and self._anims[body._key] then
            RelayoutBody(body)
        end
    end
    if self._onHeightChanged then
        self._onHeightChanged(self)
    end

    if not running then
        self._driver:SetScript('OnUpdate', nil)
    end
    if not finished then return end
    for _, key in ipairs(finished) do
        local anim = self._anims[key]
        self._anims[key] = nil
        if anim.onDone then
            Core:SafeCall(anim.onDone)
        end
    end
end

-- Layout --

---Re-anchors every entry in the flow from the top, at the height it was added with
---Cheap enough to be the one layout path, as a card holds a handful of rows
function CardMixin:Relayout()
    local pad = self.gui.theme.paddingSmall
    local y = self._leadPad or 0
    local first, last = self.rows[1], self.rows[#self.rows]
    -- A flush row takes over the card's own padding, so it fills the space between two lines
    if first and first._flush then
        y = y - pad
    end

    for _, row in ipairs(self.rows) do
        local offset = y + (row._layoutOffsetY or 0)
        PlaceRow(row, self.content, row._layoutIndent or 0, offset, 0)
        y = y + (row._layoutHeight or 24) + (row._layoutSpacing or pad)
    end

    if last and last._flush then
        y = y - pad
    end

    self.currentY = y
    self.content:NCSetHeight(y > 0 and y or 1)
    self:UpdateHeight()
end

---Adds a row (or any frame) below the previous one
---@param widget Frame
---@param height? number
---@param spacing? number trailing spacing, 0 for the last row
---@return Frame
function CardMixin:AddRow(widget, height, spacing)
    local body = self._body
    local host = body or self
    widget:SetParent(body or self.content)
    widget._card = host
    widget._layoutHeight = height or widget:GetHeight() or 24
    widget._layoutSpacing = spacing or self.gui.theme.paddingSmall

    tinsert(host.rows, widget)
    host:Relayout()

    return widget
end

function CardMixin:UpdateHeight()
    local totalHeight = self.headerHeight + self.currentY + self.gui.theme.paddingSmall * 2
    self:NCSetHeight(totalHeight)
    self.contentHeight = totalHeight
end

---@return number
function CardMixin:GetContentHeight()
    return self.contentHeight
end

---Clears every row so the card can be repopulated (used by fluent card:Rebuild)
---Rows go back to the pool and each takes its own widgets with it
function CardMixin:Reset()
    for _, row in ipairs(self.rows) do
        -- Cut the link back first, so a discarded row can't reflow the card being rebuilt
        row._card = nil
        if not row._isBody then
            self.gui:ReleaseWidget(row)
        end
    end
    wipe(self.rows)
    for _, body in ipairs(self._bodies) do
        for _, row in ipairs(body.rows) do
            row._card = nil
            if not row._isBody then
                self.gui:ReleaseWidget(row)
            end
        end
        wipe(body.rows)
        body._inUse = false
        body:Hide()
    end
    self._body = nil

    self.currentY = 0
    self.contentHeight = 0
    self._leadPad = nil
    self.content:NCSetHeight(1)
    self:NCSetHeight(self.headerHeight + self.gui.theme.paddingMedium * 2)
end

---Dims the card when disabled, then settles controls that gate each other
---Its SetEnabledHandler runs after the manager has set the plain widgets
---@param enabled boolean
function CardMixin:SetEnabled(enabled)
    local alpha = enabled and 1 or self.gui.theme.disabledAlpha
    self:SetAlpha(alpha)
    self.header:SetAlpha(alpha)
    self.titleText:SetAlpha(alpha)

    if self._enabledHandler then
        self._enabledHandler(enabled)
    end
end

-- Header --

---@param title string
function CardMixin:SetTitle(title)
    self.titleText:SetText(title)
    self:LayoutHeaderCut()
end

---A marker after the title for a message about the whole card, nil removes it
---@param notice? KajiGUINotice
function CardMixin:SetNotice(notice)
    self.gui:SetNotice(self, self.titleText, notice)
    self:LayoutHeaderCut()
end

---Places the band's 45° slash just past the title and its notice marker
function CardMixin:LayoutHeaderCut()
    local width = self.titleText:GetStringWidth()
    local tab = pixel.ToPixelGrid(self.gui.theme.paddingMedium * 2 + width + Kaji.NoticeWidth(self))
    local h = pixel.ToPixelGrid(HEADER_HEIGHT)
    -- From the card's top edge down to the band's foot
    self.slope:NCSetDiagonal(self.header, tab, -1, tab + h, -h)

    -- A cold font measures 0 on a fresh login's first pass, so place it again once loaded
    if width == 0 and (self.titleText:GetText() or '') ~= '' then
        After(0, function()
            if self.header:IsShown() then
                self:LayoutHeaderCut()
            end
        end)
    end
end

---Y position the next card in a stack should start at
---@return number
function CardMixin:GetNextOffset()
    return self._yOffset + self:GetContentHeight() + self.gui.theme.paddingSmall
end

---An icon action at the right end of the header, in the accent or config.color, nil removes it
---@param config? KajiGUICardHeaderButtonConfig
function CardMixin:SetHeaderButton(config)
    local button = self.headerButton
    if not config then
        if button then
            button:Hide()
            button._onClick = nil
            Kaji.ClearTooltip(button)
        end
        return
    end
    if not button then
        button = self.gui:CreateIconButton(self.header, nil, 16, true)
        button:SetScript('OnClick', function(b) if b._onClick then Core:SafeCall(b._onClick) end end)
        self.headerButton = button
    end

    local size = config.size or 16
    button:ClearAllPoints()
    button:NCSetSize(size, size)
    button:NCSetPoint('RIGHT', self.header, 'RIGHT', -self.gui.theme.paddingMedium, 0)
    if config.atlas then
        button.icon:SetAtlas(config.atlas, false)
    else
        button.icon:SetTexture(config.texture)
        -- An atlas leaves its texcoords behind
        button.icon:SetTexCoord(0, 1, 0, 1)
    end
    button.icon:SetRotation(config.rotation or 0)
    button.icon:SetDesaturated(true)
    button:SetRestColor(config.color and self.gui.theme[config.color])
    button._onClick = config.onClick
    self.gui:SetTooltip(button, config.tooltip)
    self:UpdateColors()
    button:Show()
end

-- Pool --

---Only the card's own chrome, as rows and widgets get the theme fire directly
function CardMixin:UpdateColors()
    local theme = self.gui.theme
    Kaji.RefreshBackdrop(self)
    local band, edge = theme.bgMedium, theme.border
    self.band:SetColorTexture(band[1], band[2], band[3], band[4])
    self.slope:SetColorTexture(edge[1], edge[2], edge[3], edge[4])
    self.baseline:SetColorTexture(edge[1], edge[2], edge[3], edge[4])
    self.titleText:SetTextColor(theme.accent[1], theme.accent[2], theme.accent[3], 1)
    if self.headerButton then
        self.headerButton:Repaint()
    end
    self.gui:PaintCornerTicks(self.cornerTicks)
end

---@param parent Frame
---@param title? string
---@param config KajiGUICardConfig
function CardMixin:OnAcquire(parent, title, config)
    local theme = self.gui.theme
    local yOffset = config.yOffset or 0
    local hasHeader = title ~= nil and title ~= ''

    self:SetParent(parent)
    self:ClearAllPoints()
    if config.width then
        self:NCSetWidth(config.width)
        self:NCSetPoint('TOPLEFT', parent, 'TOPLEFT', theme.paddingSmall, -yOffset)
    else
        self:NCSetPoint('TOPLEFT', parent, 'TOPLEFT', theme.paddingSmall, -yOffset)
        self:NCSetPoint('RIGHT', parent, 'RIGHT', -theme.paddingSmall, 0)
    end

    self._yOffset = yOffset
    self._enabledHandler = nil
    self._hasInternalWidgetState = nil
    self._refreshPositions = nil
    self.currentY = 0
    self.contentHeight = 0
    self._leadPad = nil

    -- The header always exists and is hidden for an untitled card, so the height it
    -- contributes is the only thing that varies
    self.headerHeight = hasHeader and HEADER_HEIGHT or 0
    self.header:SetShown(hasHeader)
    self.titleText:SetText(title or '')
    self.gui:SetNotice(self, self.titleText, nil)
    self:LayoutHeaderCut()

    self.content:ClearAllPoints()
    self.content:NCSetPoint('TOPLEFT', self, 'TOPLEFT',
        theme.paddingMedium, -self.headerHeight - theme.paddingSmall)
    self.content:NCSetPoint('TOPRIGHT', self, 'TOPRIGHT',
        -theme.paddingMedium, -self.headerHeight - theme.paddingSmall)
    self.content:NCSetHeight(1)

    self:SetAlpha(1)
    self.header:SetAlpha(1)
    self.titleText:SetAlpha(1)
    -- Reparenting resets levels, so the ticks are lifted above the header band on every acquire
    self.corners:SetFrameLevel(self.header:GetFrameLevel() + 1)
    self:UpdateColors()
    self:UpdateHeight()
    self:Show()
end

function CardMixin:OnRelease()
    self:Reset()
    self:SetHeaderButton(nil)
    wipe(self._anims)
    if self._driver then
        self._driver:SetScript('OnUpdate', nil)
    end
    self._onHeightChanged = nil
    self._enabledHandler = nil
    self._hasInternalWidgetState = nil
    self._refreshPositions = nil
    self.titleText:SetText('')
end

Kaji:RegisterWidgetType(CARD_TYPE, function(gui)
    local theme = gui.theme

    local card = CreateFrame('Frame', nil, gui._poolHost, 'BackdropTemplate')
    card:EnableMouse(false)
    gui:SetBackdrop(card, { bg = 'bgLight', border = 'border', edgeSize = 'borderSize' })

    card.gui = gui
    card.contentHeight = 0
    card.rows = {}
    card._bodies = {}
    card._anims = {}
    card.currentY = 0
    card.headerHeight = 0
    card._yOffset = 0

    local header = CreateFrame('Frame', nil, card)
    header:NCSetHeight(HEADER_HEIGHT)
    header:NCSetPoint('TOPLEFT', card, 'TOPLEFT', 0, 0)
    header:NCSetPoint('TOPRIGHT', card, 'TOPRIGHT', 0, 0)
    card.header = header

    -- Inside the card's edge, as the header sits above the card and a full band would cover it
    local band = header:CreateTexture(nil, 'BACKGROUND')
    band:NCSetInside(header, theme.borderSize, theme.borderSize)
    card.band = band

    -- A 45° slash across the band past the title, which LayoutHeaderCut places
    card.slope = header:CreateLine(nil, 'BORDER')

    -- The band's foot, running on past the cut to the card's edge
    local baseline = header:CreateTexture(nil, 'BORDER')
    baseline:NCSetHeight(theme.borderSize)
    baseline:NCSetPoint('BOTTOMLEFT', header, 'BOTTOMLEFT', 0, 0)
    baseline:NCSetPoint('BOTTOMRIGHT', header, 'BOTTOMRIGHT', 0, 0)
    baseline:NCDisablePixelSnap()
    card.baseline = baseline

    local titleText = header:CreateFontString(nil, 'OVERLAY')
    titleText:NCSetPoint('LEFT', header, 'LEFT', theme.paddingMedium, 0)
    gui:ApplyFont(titleText, 'large')
    card.titleText = titleText

    local content = CreateFrame('Frame', nil, card)
    content:NCSetHeight(1)
    content:EnableMouse(false)
    card.content = content

    -- Body only, as a second grain layer on the header band read as noise
    gui:AddSurfaceTexture(card)

    -- Own frame above the header band, which would otherwise cover the top-left ticks
    local corners = CreateFrame('Frame', nil, card)
    corners:NCSetInside(card, 0, 0)
    corners:EnableMouse(false)
    card.corners = corners

    card.cornerTicks = gui:CreateCornerTicks(corners, card)

    -- Highlight on the corners frame so the header band never covers it
    gui:AddTopSheen(header)
    gui:AddTopHighlight(corners, 'ARTWORK')

    return Mixin(card, CardMixin)
end)

-- Create --

---Creates a card. Anchors full-width to the parent unless an explicit width is given
---@param parent Frame
---@param title? string
---@param yOffset? number
---@param width? number
---@return KajiGUICard
function InstanceMixin:CreateCard(parent, title, yOffset, width)
    return self:BuildWidget(CARD_TYPE, parent, title, { yOffset = yOffset, width = width })
end

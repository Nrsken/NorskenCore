---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local MEDIA = Core.Media.GUITextures
local Animations = Core.Animations

--[[
# Window

The settings window, its header with logo and buttons, a footer with socials and a resize handle, a
content host, its saved position and size and stepping aside in combat

## Example

local window = gui:CreateGUIWindow({ name = 'MyAddonGUI', defaultPage = 'general' })
gui:RegisterPage('general', { build = BuildGeneral })
]]

local UISpecialFrames = UISpecialFrames
local CreateFrame = CreateFrame
local GameTooltip = GameTooltip
local tinsert = table.insert
local UIParent = UIParent
local floor = math.floor
local wipe = table.wipe
local ipairs = ipairs
local abs = math.abs
local max = math.max
local rad = math.rad
local Mixin = Mixin
local type = type

local After = C_Timer.After

local UITextureSliceMode = Enum.UITextureSliceMode

local HEADER_ICON_FIT = 38 -- The header height HEADER_ICONS is sized for
local HEADER_SLOT = 24 -- A header button's height and its icon's default size
local HEADER_GAP = 8   -- Between the drawn shapes of neighboring header buttons
local SOCIAL_ICON = 21 -- A footer button's height and its icon's default size
local SOCIAL_LIFT = 2  -- How far a hovered footer icon rises

-- Sized to look alike, solid shapes a little smaller and thin or round ones larger
-- Width is the drawn shape's and xOffset centers the anchor's art
local HEADER_ICONS = {
    close = { icon = 'NorskenCustomCrossv3', size = 22, minSize = 18, width = 16, rotation = 45 },
    home = { icon = 'HomeButtonv2', size = 16 },
    global = { icon = 'cogwheel', size = 19, minSize = 16, width = 18 },
    anchors = { icon = 'anchor', size = 20, width = 18, xOffset = 1 },
    grid = { icon = 'layout-grid', size = 18 },
    theme = { icon = 'fill', size = 17 },
    preview = { icon = 'eye', size = 23, width = 20 },
    help = { icon = 'circle-question-mark', size = 18 },
}
HEADER_ICONS.settings = HEADER_ICONS.global

-- Every addon's windows, so what clears the screen (anchors, the frame chooser) hides all
Kaji.windows = {}

---@class KajiGUIWindowMixin
local WindowMixin = {}

-- Places a logo layer by { point, [layer], relPoint, x, y }
-- A layer index second anchors it to that layer, otherwise to the logo container
local function ParseAnchor(spec, container, layerTex)
    if not spec then
        return 'LEFT', container, 'LEFT', 0, 0
    end
    if type(spec[2]) == 'number' then
        return spec[1], layerTex[spec[2]], spec[3], spec[4], spec[5]
    end
    return spec[1], container, spec[2], spec[3], spec[4]
end

-- A drag or resize leaves the window off the grid, re-anchor it by its top-left
local function SnapEdges(frame)
    local left, top = frame:GetLeft(), frame:GetTop()
    if not left then return end

    frame:NCSetSize(frame:GetSize())
    frame:ClearAllPoints()
    frame:NCSetPoint('TOPLEFT', UIParent, 'BOTTOMLEFT', left, top)
end

-- What it's sliding to while a column opens or closes
---@param window KajiGUIWindowMixin
---@return number
local function GetRestingWidth(window)
    local slide = window._columnSlide
    return slide and slide.restingWidth or window.frame:GetWidth()
end

-- Right of the sidebar, the full width while a page takes the window
---@param window KajiGUIWindowMixin
local function AnchorContent(window)
    local theme, container = window.gui.theme, window.contentContainer
    local left = window.sidebar and not window._taken and theme.sidebarWidth or 0
    container:ClearAllPoints()
    container:NCSetPoint('TOPLEFT', window.frame, 'TOPLEFT', left, -theme.windowHeaderHeight)
    container:NCSetPoint('BOTTOMRIGHT', window.frame, 'BOTTOMRIGHT', 0, theme.footerHeight)
end

-- Header / Footer builders --

---A window's title bar across the top of the parent, repainted with the theme
---@param parent Frame
---@param height number
---@return Frame|BackdropTemplate header
function InstanceMixin:CreateHeaderBar(parent, height)
    local gui = self
    local theme = gui.theme
    local header = CreateFrame('Frame', nil, parent, 'BackdropTemplate')
    header:NCSetHeight(height)
    header:NCSetPoint('TOPLEFT', parent, 'TOPLEFT', 0, 0)
    header:NCSetPoint('TOPRIGHT', parent, 'TOPRIGHT', 0, 0)
    gui:SetBackdrop(header, { bg = 'bgMedium' })
    gui:AddSurfaceTexture(header)

    local bottomBorder = header:CreateTexture(nil, 'BORDER')
    bottomBorder:NCSetHeight(theme.borderSize)
    bottomBorder:NCSetPoint('BOTTOMLEFT', header, 'BOTTOMLEFT', 0, 0)
    bottomBorder:NCSetPoint('BOTTOMRIGHT', header, 'BOTTOMRIGHT', 0, 0)

    gui:AddTopSheen(header)

    local function Restyle()
        local border = theme.border
        Kaji.RefreshBackdrop(header)
        bottomBorder:SetColorTexture(border[1], border[2], border[3], border[4])
    end
    Restyle()
    gui.RegisterCallback(header, 'ThemeChanged', Restyle)

    return header
end

---@param window KajiGUIWindow
---@param logoCfg KajiGUIWindowLogo?
local function BuildHeader(window, logoCfg)
    local gui, theme, parent = window.gui, window.gui.theme, window.frame
    local header = gui:CreateHeaderBar(parent, theme.windowHeaderHeight)

    local layerTex = {}
    local container, title, version
    if logoCfg then
        container = CreateFrame('Frame', nil, header)
        container:NCSetSize(180, 32)
        container:NCSetPoint('LEFT', header, 'LEFT', theme.paddingLarge, -1)

        for i, layer in ipairs(logoCfg.layers or {}) do
            local t = container:CreateTexture(nil, 'ARTWORK')
            t:NCSetSize(layer.size, layer.size)
            t:NCSetPoint(ParseAnchor(layer.anchor, container, layerTex))
            t:SetTexture(layer.texture)
            t:NCDisablePixelSnap()
            layerTex[i] = t
            layer._tex = t
            layer._paintGlow = gui:AddIconGlow(container, t, layer.size, layer.size, layer.glow)
        end

        title = header:CreateFontString(nil, 'OVERLAY')
        title:SetJustifyH('LEFT')
        version = header:CreateFontString(nil, 'OVERLAY')
        version:SetJustifyH('LEFT')
        gui:ApplyFont(version, 'small')
        version:SetText(logoCfg.version or '')
        if logoCfg.oneLine then
            gui:ApplyFont(title, 'medium')
            title:NCSetPoint('LEFT', header, 'LEFT', 32, 0)
            version:NCSetPoint('LEFT', title, 'RIGHT', theme.paddingMedium, 0)
        else
            -- The addon's name over its version, centered on the header
            gui:ApplyFont(title, 'large')
            title:NCSetPoint('BOTTOMLEFT', header, 'LEFT', 50, -3)
            version:NCSetPoint('TOPLEFT', header, 'LEFT', 50, -3)
        end
    end

    local function Restyle()
        if logoCfg then
            local primary, muted = theme.textPrimary, theme.textMuted
            title:SetTextColor(primary[1], primary[2], primary[3], 1)
            title:SetText(logoCfg.title .. gui:AccentText(logoCfg.titleAccent))
            version:SetTextColor(muted[1], muted[2], muted[3], 1)
            for _, layer in ipairs(logoCfg.layers or {}) do
                if layer._tex then
                    local c = theme[layer.color] or theme.textSecondary
                    layer._tex:SetVertexColor(c[1], c[2], c[3], layer.alpha or c[4] or 1)
                    layer._paintGlow(layer.alpha or 1)
                end
            end
        end
    end
    -- The logo and texts, so a header without a logo has nothing to repaint
    if container then
        Restyle()
        gui.RegisterCallback(container, 'ThemeChanged', Restyle)
    end

    header:EnableMouse(true)
    header:RegisterForDrag('LeftButton')
    header:SetScript('OnDragStart', function() parent:StartMoving() end)
    header:SetScript('OnDragStop', function()
        parent:StopMovingOrSizing()
        SnapEdges(parent)
        window:SavePosition()
    end)

    window.header = header
end

local function BuildFooter(window)
    local gui, theme, parent = window.gui, window.gui.theme, window.frame

    local footer = CreateFrame('Frame', nil, parent, 'BackdropTemplate')
    footer:NCSetHeight(theme.footerHeight)
    footer:NCSetPoint('BOTTOMLEFT', parent, 'BOTTOMLEFT', 0, 0)
    footer:NCSetPoint('BOTTOMRIGHT', parent, 'BOTTOMRIGHT', 0, 0)
    gui:SetBackdrop(footer, { bg = 'bgMedium' })
    gui:AddSurfaceTexture(footer)

    local topBorder = footer:CreateTexture(nil, 'BORDER')
    topBorder:NCSetHeight(theme.borderSize)
    topBorder:NCSetPoint('TOPLEFT', footer, 'TOPLEFT', 0, 0)
    topBorder:NCSetPoint('TOPRIGHT', footer, 'TOPRIGHT', 0, 0)

    local handle = CreateFrame('Button', nil, footer)
    handle:NCSetSize(23, 23)
    handle:NCSetPoint('BOTTOMRIGHT', footer, 'BOTTOMRIGHT', -2, 2)
    handle:EnableMouse(true)
    handle:SetShown(window._resizable)

    local htex = handle:CreateTexture(nil, 'OVERLAY')
    htex:SetAllPoints()
    htex:SetTexture(theme.resizeHandleTexture)
    htex:NCDisablePixelSnap()

    local function HandleColor(hover)
        local c = hover and theme.accent or theme.textSecondary
        htex:SetVertexColor(c[1], c[2], c[3], hover and 1 or 0.6)
    end
    HandleColor(false)

    handle:SetScript('OnMouseDown', function(_, button)
        if button == 'LeftButton' then
            htex:SetVertexColor(theme.accent[1], theme.accent[2], theme.accent[3], 1)
            window:SettleColumn()
            parent:StartSizing('BOTTOMRIGHT')
        end
    end)
    handle:SetScript('OnMouseUp', function(_, button)
        if button == 'LeftButton' then
            HandleColor(false)
            parent:StopMovingOrSizing()
            SnapEdges(parent)
            if window.content then
                After(0.05, window.content.UpdateScrollbar)
            end
            window:SavePosition()
        end
    end)
    handle:SetScript('OnEnter', function() HandleColor(true) end)
    handle:SetScript('OnLeave', function() HandleColor(false) end)

    footer:EnableMouse(true)
    footer:RegisterForDrag('LeftButton')
    footer:SetScript('OnDragStart', function() parent:StartMoving() end)
    footer:SetScript('OnDragStop', function()
        parent:StopMovingOrSizing()
        SnapEdges(parent)
        window:SavePosition()
    end)

    local function Restyle()
        Kaji.RefreshBackdrop(footer)
        topBorder:SetColorTexture(theme.border[1], theme.border[2], theme.border[3], theme.border[4])
        HandleColor(false)
    end
    Restyle()
    gui.RegisterCallback(footer, 'ThemeChanged', Restyle)

    window.footer = footer
end

-- Public window methods --

---The look of a header button windows and dialogs share, for CreateHeaderButton
---@param name 'close'|'home'|'global'|'anchors'|'grid'|'theme'|'preview'|'help'|'settings'
---@return KajiHeaderButtonConfig config a new table, the caller adds onClick and tooltip
function Kaji.HeaderIcon(name)
    local def = HEADER_ICONS[name]
    return {
        icon = MEDIA .. def.icon .. '.png',
        glow = MEDIA .. def.icon .. '_glow.png',
        size = def.size,
        minSize = def.minSize,
        width = def.width,
        xOffset = def.xOffset,
        rotation = def.rotation,
    }
end

---@param header Frame
---@param config KajiHeaderButtonConfig
---@param x number? offset from the right edge, negative moves it inward
---@return KajiHeaderButton
function InstanceMixin:CreateHeaderButton(header, config, x)
    local gui = self
    local theme = gui.theme
    local size = config.size or HEADER_SLOT
    local width = config.width or size

    ---@type KajiHeaderButton
    local btn = gui:CreateIconButton(header, config.icon, size, true)
    btn:NCSetSize(width, HEADER_SLOT)
    btn:NCSetPoint('RIGHT', header, 'RIGHT', (x or 0) - theme.paddingMedium - 2, config.yOffset or 0)
    if config.strata then
        btn:SetFrameStrata(config.strata)
    end

    local tex = btn.icon
    tex:ClearAllPoints()
    tex:NCSetSize(size, size)
    tex:NCSetPoint('CENTER', btn, 'CENTER', config.xOffset or 0, 0)
    if config.rotation then
        tex:SetRotation(rad(config.rotation))
    end
    btn:SetNormalTexture(tex)
    local paintGlow = gui:AddIconGlow(btn, tex, size, size, config.glow, config.rotation and rad(config.rotation))

    -- The glow reads the accent live, the button owns the icon's own theme callback
    paintGlow(1)
    gui.RegisterCallback(tex, 'ThemeChanged', function() paintGlow(1) end)
    gui:SetTooltip(btn, config.tooltip)
    if config.onClick then
        btn:SetScript('OnClick', function() Core:SafeCall(config.onClick, btn) end)
    end

    return btn
end

---Packed from the right in add order, a fixed gap between the drawn shapes
---@param config table as gui:CreateHeaderButton takes it
---@return KajiHeaderButton
function WindowMixin:AddHeaderButton(config)
    -- The button opening a page that takes the window leads back out of it, lit meanwhile
    local open = config.onClick
    if config.windowPage then
        config.onClick = function(btn)
            if self._taken then
                self:Back()
            else
                open(btn)
            end
        end
    end
    -- A slimmer header takes smaller icons
    local size = config.size or HEADER_SLOT
    local scale = self.gui.theme.windowHeaderHeight / HEADER_ICON_FIT
    if config.minSize then
        scale = max(scale, config.minSize / size)
    end
    config.size = floor(size * scale + 0.5)
    config.width = config.width and floor(config.width * scale + 0.5)
    config.xOffset = config.xOffset and config.xOffset * scale
    local btn = self.gui:CreateHeaderButton(self.header, config, self._headerCursor)
    self._headerCursor = self._headerCursor - btn:GetWidth() - HEADER_GAP
    if config.windowPage then
        self._windowPageButton = btn
    end
    return btn
end

---A footer social icon, packed from the left in add order, muted until hovered
---On hover its own color, glow and a small lift. Slots are as wide as the drawn shape
---@param config KajiFooterSocialConfig
---@return Button
function WindowMixin:AddFooterSocial(config)
    local gui, theme, footer = self.gui, self.gui.theme, self.footer
    local size = config.size or SOCIAL_ICON
    local width = config.width or size

    local btn = CreateFrame('Button', nil, footer)
    btn:NCSetSize(width, SOCIAL_ICON)
    btn:NCSetPoint('LEFT', footer, 'LEFT', self._footerCursor, 0)
    self._footerCursor = self._footerCursor + width + theme.paddingMedium

    local tex = btn:CreateTexture(nil, 'ARTWORK')
    tex:NCSetSize(size, size)
    tex:SetTexture(config.icon)
    tex:NCDisablePixelSnap()
    local paintGlow = gui:AddIconGlow(btn, tex, size, size, config.glow)

    local function Paint(hover)
        local rest, color = theme.textSecondary, config.color or theme.accent
        tex:SetVertexColor(rest[1] + (color[1] - rest[1]) * hover, rest[2] + (color[2] - rest[2]) * hover, rest[3] + (color[3] - rest[3]) * hover)
        paintGlow(hover, color)
        tex:NCSetPoint('CENTER', btn, 'CENTER', 0, hover * SOCIAL_LIFT)
    end
    Paint(0)
    local animateHover = Animations:CreateColorAnimator(btn, function(hover) Paint(hover) end, { 0, 0, 0, 0 }, theme.animDuration)
    gui.RegisterCallback(btn, 'ThemeChanged', function() Paint(0) end)

    btn:RegisterForClicks('LeftButtonUp')
    btn:SetScript('OnClick', function() Core:SafeCall(config.onClick) end)
    btn:SetScript('OnEnter', function()
        animateHover(1, 0, 0, 0)
        if config.tooltip then
            local color, secondary = config.color or theme.accent, theme.textSecondary
            Kaji.AnchorTooltip(btn, 'above')
            GameTooltip:SetText(config.tooltip, color[1], color[2], color[3], 1, false)
            if config.tooltipText then
                GameTooltip:AddLine(config.tooltipText, secondary[1], secondary[2], secondary[3])
            end
            GameTooltip:Show()
        end
    end)
    btn:SetScript('OnLeave', function()
        animateHover(0, 0, 0, 0)
        GameTooltip:Hide()
    end)

    return btn
end

---A line of muted text in the footer after the socials, so add them first
---The right end is the resize handle's
---@param text string
function WindowMixin:SetFooterText(text)
    local label = self._footerText
    if not label then
        local gui, theme = self.gui, self.gui.theme
        label = self.footer:CreateFontString(nil, 'OVERLAY')
        label:NCSetPoint('LEFT', self.footer, 'LEFT', self._footerCursor + theme.paddingSmall, 0)
        gui:ApplyFont(label, 'small')
        label:SetShadowColor(0, 0, 0, 0)
        local function Restyle()
            label:SetTextColor(theme.textMuted[1], theme.textMuted[2], theme.textMuted[3], 1)
        end
        Restyle()
        gui.RegisterCallback(label, 'ThemeChanged', Restyle)
        self._footerText = label
    end
    label:SetText(text)
end

---Builds and shows the page registered under id, remembering it as the current page
---Mirrors what selecting the entry in the sidebar does, so external navigation also
---expands the owning header rather than selecting an entry that stays hidden
---@param id string
---@param target? KajiGUIPageTarget
function WindowMixin:ShowPage(id, target)
    self._currentId = id
    if self.content then
        self.content:ShowPage(id, target)
    end
    if self.sidebar then
        if self.sidebar:EnsureExpandedFor(id) then
            self.sidebar:Refresh()
        end
        self.sidebar:SetSelected(id)
    end
end

---Builds the sidebar and search from a config list, selection opens its page
---@param config table[] sidebar entry list (headers / items)
---@param opts? KajiGUIWindowSidebarOptions
---@return table sidebar
function WindowMixin:SetSidebar(config, opts)
    opts = opts or {}
    local gui, theme, frame = self.gui, self.gui.theme, self.frame
    self._sidebarConfig = config
    -- The config's entries then opts.search's, as the config gains entries after this runs
    local searchConfig = {}
    local searchBoxHeight = gui:SearchBoxHeight()

    -- The search tops the sidebar's panel with the list under it
    -- The scrollbar track runs past it, so it steps aside
    local sidebar, search
    local scrollbarShown = false
    local function AnchorSearch(shown)
        scrollbarShown = shown
        if not search then return end

        search:ClearAllPoints()
        search:NCSetPoint('TOPLEFT', sidebar.panel, 'TOPLEFT', theme.borderSize, -theme.borderSize)
        search:NCSetPoint('TOPRIGHT', sidebar.panel, 'TOPRIGHT', -(shown and theme.scrollbarWidth or theme.borderSize), -theme.borderSize)
    end

    sidebar = gui:CreateSidebar(frame, {
        config = config,
        top = searchBoxHeight,
        onScrollbar = AnchorSearch,
        isDisabled = opts.isDisabled,
        onSelect = function(id, searchResult)
            -- An entry can open something else rather than one of this window's pages
            if opts.redirect and opts.redirect(id) then return end

            self._currentId = id
            if searchResult and searchResult.isWidget then
                -- Open on the tab / sidebar item that owns the matched widget, then scroll to it
                self.content:ShowPage(id, { tabId = searchResult.tabId, itemKey = searchResult.itemKey })
                self.content:ScrollToLabel(searchResult.text)
            else
                self.content:ShowPage(id)
            end
            sidebar:EnsureExpandedFor(id)
            self:SavePosition()
        end,
    })
    sidebar.frame:NCSetPoint('TOPLEFT', frame, 'TOPLEFT', 0, -theme.windowHeaderHeight)
    sidebar.frame:NCSetPoint('BOTTOMLEFT', frame, 'BOTTOMLEFT', 0, theme.footerHeight)
    sidebar.frame:NCSetWidth(theme.sidebarWidth)
    self.sidebar = sidebar
    AnchorContent(self)

    search = gui:CreateSearchBox(sidebar.panel, {
        height = searchBoxHeight,
        onChanged = function(text)
            if text == '' then
                sidebar:ClearResults()
            else
                wipe(searchConfig)
                for _, entry in ipairs(config) do
                    searchConfig[#searchConfig + 1] = entry
                end
                for _, entry in ipairs(opts.search or {}) do
                    searchConfig[#searchConfig + 1] = entry
                end
                sidebar:ShowResults(gui:Search(text, searchConfig))
            end
        end,
    })
    AnchorSearch(scrollbarShown)
    self.searchBox = search

    -- Initial render with config defaults. Session (expansion/selection) restores on first Show
    -- via RestorePosition, once the saved DB is available (it isn't at file-load time)
    if self._currentId then
        sidebar:EnsureExpandedFor(self._currentId)
    end
    sidebar:Refresh()
    if self._currentId then
        sidebar:SetSelected(self._currentId)
    end

    return sidebar
end

function WindowMixin:Show()
    if self._showing then return end
    self._showing = true

    if Core:InCombat() and not self._staysInCombat then
        if self._onCombatDefer then
            Core:SafeCall(self._onCombatDefer)
        end
        self.reopenAfterCombat = true
        self._showing = false
        return
    end

    if not self._restored then
        self:RestorePosition()
        self._restored = true
    end

    -- What put windows away (a positioning mode) ends first, which can bring this one back
    Core.Anchors:BeforeWindowShow()

    -- Asked for while something else holds it away, so it comes back for good
    -- No onShow, as it never closed
    if self._suspended then
        self._suspended = nil
        self.frame:Show()
        if self._currentId then
            self:ShowPage(self._currentId)
        end
    end
    if self:IsShown() then
        self.frame:Raise()
        self._showing = false
        return
    end

    self.gui:ResetNoticePulses()

    self.frame:Show()
    self.frame:Raise()
    if self._currentId then
        self:ShowPage(self._currentId)
    end
    if self._onShow then
        Core:SafeCall(self._onShow)
    end

    self._showing = false
end

function WindowMixin:Hide()
    self.reopenAfterCombat = nil -- Closed on purpose, the end of combat doesn't bring it back

    -- A suspended window is already off screen, so closing it is only the close itself
    if self._suspended then
        self._suspended = nil
        if self._onClose then
            Core:SafeCall(self._onClose)
        end
        return
    end

    self.frame:Hide() -- OnHide handles persistence + onClose
end

---Steps aside without closing, no onClose so previews and prompts stay as they are
---Counted, so a window two things put away comes back when the last of them resumes it
---@return boolean suspended false when it wasn't open, so the caller has nothing to resume
function WindowMixin:Suspend()
    if not (self:IsShown() or self._suspended) then return false end

    self._suspended = (self._suspended or 0) + 1
    self.frame:Hide()
    return true
end

---Brings a suspended window back on its page, rebuilt so it shows whatever changed meanwhile
function WindowMixin:Resume()
    if not self._suspended then return end

    self._suspended = self._suspended > 1 and self._suspended - 1 or nil
    if self._suspended then return end

    self.frame:Show()
    self.frame:Raise()
    if self._currentId then
        self:ShowPage(self._currentId)
    end
end

function WindowMixin:Toggle()
    if self:IsShown() then
        self:Hide()
    else
        self:Show()
    end
end

---@return boolean
function WindowMixin:IsShown()
    return self.frame:IsShown() and true or false
end

function WindowMixin:SavePosition()
    local state = self._state
    if not state or not state.save then return end
    local frame = self.frame
    local point, _, relPoint, x, y = frame:GetPoint()
    state.save({
        frame = {
            point = point,
            relativePoint = relPoint,
            xOffset = x,
            yOffset = y,
            width = GetRestingWidth(self),
            height = frame:GetHeight(),
        },
        currentPage = self._currentId,
        sidebarExpanded = self.sidebar and self.sidebar:GetExpanded() or nil,
    })
end

function WindowMixin:RestorePosition()
    local state = self._state
    local data = state and state.load and state.load()
    if not data then return end
    if data.frame then
        local f = data.frame
        self.frame:ClearAllPoints()
        self.frame:NCSetPoint(f.point or 'CENTER', UIParent, f.relativePoint or 'CENTER', f.xOffset or 0, f.yOffset or 50)
        -- Clamped so a size saved under an older layout never restores below today's minimum
        if self._resizable and f.width and f.height then
            self.frame:NCSetSize(max(f.width, self._minW or 0), max(f.height, self._minH or 0))
        end
    end
    if data.currentPage then
        self._currentId = data.currentPage
    end
    if self.sidebar then
        if data.sidebarExpanded then
            self.sidebar:SetExpanded(data.sidebarExpanded)
        end
        if self._currentId then
            self.sidebar:EnsureExpandedFor(self._currentId)
        end
        self.sidebar:Refresh()
        self.sidebar:SetSelected(self._currentId)
    end
end

---Snaps the window back to its first anchor and size and saves that
---The frame isn't clamped to the screen, so this is the way back for one dragged off it
function WindowMixin:ResetPosition()
    self:SettleColumn()
    self.frame:ClearAllPoints()
    self.frame:NCSetPoint('CENTER', UIParent, 'CENTER', 0, 50)
    self.frame:NCSetSize(self._defW, self._defH)
    -- The saved position is now the default one, so a later Show has nothing left to restore
    self._restored = true
    self:SavePosition()
end

-- Column --

---The window's width without its column, the same all through a slide
---@return number
function WindowMixin:GetMainWidth()
    return GetRestingWidth(self) - self._columnWidth
end

---Ends a slide right away, for whatever sizes or hides the window meanwhile
function WindowMixin:SettleColumn()
    local slide = self._columnSlide
    if not slide then return end

    self._columnSlide = nil
    self.frame:SetScript('OnUpdate', nil)
    self.frame:NCSetWidth(slide.restingWidth)
    slide.onStep(self._columnWidth, true)
end

---@param elapsed number
function WindowMixin:StepColumn(elapsed)
    local slide = self._columnSlide
    if Kaji.StepFolds(slide.folds, elapsed) then
        self:SettleColumn()
        return
    end
    local shown = slide.openWidth * slide.folds.column.p
    self.frame:NCSetWidth(self:GetMainWidth() + shown)
    slide.onStep(shown, false)
end

---Makes room at the right for a column inside the window or takes it back, a negative width
---@param width number
---@param onStep? fun(shown: number, done: boolean) slides there, without it the saved size has it
function WindowMixin:AddColumnWidth(width, onStep)
    local frame = self.frame
    local resting = GetRestingWidth(self) + (onStep and width or 0)
    self._minW, self._defW = self._minW + width, self._defW + width
    self._columnWidth = self._columnWidth + width
    frame:SetResizeBounds(self._minW, self._minH)
    resting = max(resting, self._minW)

    -- Held by its top left, so only the right edge moves
    SnapEdges(frame)
    if onStep then
        -- One turned round goes on from where it is
        local folds = self._columnSlide and self._columnSlide.folds or {}
        self.gui:StartFold(folds, 'column', width > 0 and 1 or 0)
        self._columnSlide = { folds = folds, openWidth = abs(width), restingWidth = resting, onStep = onStep }
        self:StepColumn(0)
        frame:SetScript('OnUpdate', function(_, elapsed) self:StepColumn(elapsed) end)
    else
        frame:NCSetWidth(resting)
    end
    self:SavePosition()
end

-- Pages that take the window --

-- Hides the sidebar while one shows and keeps the view it was opened from
---@param window KajiGUIWindowMixin
---@param takes boolean
---@param left? KajiGUIPageView
local function TakeWindow(window, takes, left)
    if takes and not window._taken then
        window._returnView = left
    end
    window._taken = takes
    if window.sidebar then
        window.sidebar.frame:SetShown(not takes)
    end
    if window._windowPageButton then
        window._windowPageButton:SetActive(takes)
    end
    AnchorContent(window)
end

---Leaves a page that takes the window for the view it was opened from, else the first page
function WindowMixin:Back()
    local view = self._returnView
    self._returnView = nil
    if view then
        self:ShowPage(view.id, { itemKey = view.itemKey, tabId = view.tabId })
    else
        self:ShowPage(self._defaultPage)
    end
end

-- Combat --

local events = Core:EmbedEvents({})

-- Every window but one that stays hides for the fight and the open ones come back after
---@param inCombat boolean
local function OnCombatChanged(_, inCombat)
    for _, window in ipairs(Kaji.windows) do
        if inCombat and not window._staysInCombat then
            -- One put away counts as open, else it would come back mid fight without ever having closed
            if window:IsShown() or window._suspended then
                window:Hide()
                window.reopenAfterCombat = true
            end
        elseif window.reopenAfterCombat then
            window.reopenAfterCombat = nil
            window:Show()
        end
    end
end

-- Constructor --

---Creates a settings window
---@param opts? KajiGUIWindowOptions
---@return KajiGUIWindow
function InstanceMixin:CreateGUIWindow(opts)
    opts = opts or {}
    local gui = self
    local theme = self.theme

    local w = (opts.size and opts.size[1]) or 950
    local h = (opts.size and opts.size[2]) or 700
    local minW = (opts.minSize and opts.minSize[1]) or w
    local minH = (opts.minSize and opts.minSize[2]) or h

    local frame = CreateFrame('Frame', opts.name, UIParent, 'BackdropTemplate')
    frame:NCSetSize(w, h)
    frame:NCSetPoint('CENTER', UIParent, 'CENTER', 0, 50)
    frame:SetFrameStrata('DIALOG')
    frame:SetToplevel(true)
    frame:SetClampedToScreen(false)
    frame:SetMovable(true)
    frame:SetResizable(opts.resizable ~= false)
    frame:SetResizeBounds(minW, minH)
    frame:EnableMouse(true)
    -- Border only, as the header, sidebar, footer and content each paint their own fill
    -- A base fill under them all would compound the translucent theme colors
    gui:SetBackdrop(frame, { border = 'accent', borderAlpha = theme.windowEdgeAlpha, edgeSize = 'borderSize' })
    frame:NCDisablePixelSnap()

    -- Frames don't clip their regions, so the glow's clear center leaves the window as is
    local shadow = frame:CreateTexture(nil, 'BACKGROUND', nil, -8)
    shadow:SetTexture(theme.glowTexture)
    shadow:SetTextureSliceMargins(16, 16, 16, 16)
    shadow:SetTextureSliceMode(UITextureSliceMode.Stretched)
    shadow:SetPoint('TOPLEFT', frame, 'TOPLEFT', -theme.shadowSize, theme.shadowSize)
    shadow:SetPoint('BOTTOMRIGHT', frame, 'BOTTOMRIGHT', theme.shadowSize, -theme.shadowSize)
    shadow:SetVertexColor(0, 0, 0, theme.shadowAlpha)
    frame:Hide()

    ---@class KajiGUIWindow
    local window = Mixin({ gui = gui, frame = frame }, WindowMixin)
    window._state = opts.state
    window._onShow = opts.onShow
    window._onClose = opts.onClose
    window._onCombatDefer = opts.onCombatDefer
    window._staysInCombat = opts.staysInCombat
    window._currentId = opts.defaultPage
    window._defaultPage = opts.defaultPage
    window._resizable = opts.resizable ~= false
    window._minW, window._minH = minW, minH
    window._defW, window._defH = w, h
    window._columnWidth = 0
    window._headerCursor = -(opts.headerInset or 0) -- Running right edge for header buttons
    window._footerCursor = theme.paddingMedium      -- Running left edge for footer socials

    gui.RegisterCallback(frame, 'ThemeChanged', function() Kaji.RefreshBackdrop(frame) end)

    BuildHeader(window, opts.logo)

    -- Content fills the area between header and footer. SetSidebar insets the left edge later
    local container = CreateFrame('Frame', nil, frame)
    window.contentContainer = container
    AnchorContent(window)
    window.content = gui:CreateContentHost(container, {
        onTakeWindow = function(takes, left) TakeWindow(window, takes, left) end,
        onBack = function() window:Back() end,
    })

    BuildFooter(window)

    if opts.staysInCombat then
        -- Reading keys is protected in combat, so the game's own Escape closes it
        tinsert(UISpecialFrames, opts.name)
    else
        -- Escape closes, every other key goes through
        frame:EnableKeyboard(true)
        frame:SetScript('OnKeyDown', function(f, key)
            if key == 'ESCAPE' then
                f:SetPropagateKeyboardInput(false)
                window:Hide()
            else
                f:SetPropagateKeyboardInput(true)
            end
        end)
    end

    frame:SetScript('OnHide', function()
        window:SettleColumn()
        window:SavePosition()
        if window._suspended then return end

        if window._onClose then
            Core:SafeCall(window._onClose)
        end
    end)

    if not Kaji.windows[1] then
        events:RegisterMessage('NRSKNUI_COMBAT_CHANGED', OnCombatChanged)
    end
    Kaji.windows[#Kaji.windows + 1] = window
    return window
end

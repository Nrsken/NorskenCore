---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local L = Core.L

--[[
# Sidebar

The window's navigation panel, a scrolling list of folding sections and leaf rows built from a
config list. Search results take the tree's place until ClearResults

## Example

local sidebar = gui:CreateSidebar(parent, { config = entries, onSelect = OpenPage })

-- A page's list as one, made by a page that takes the window
local column = gui:CreateSidebarColumn(parent, { onSelect = ShowItem, onBack = Back })
]]

local CreateFrame = CreateFrame
local format = string.format
local floor = math.floor
local wipe = table.wipe
local ipairs = ipairs
local max = math.max
local pairs = pairs
local type = type
local PI = math.pi

-- Shared with MiniSidebar, so a page list reads as a small copy of this one
local CHEVRON_SIZE = 10
-- Headers' text and chevron from the panel's border, the rows run flush to it
local TEXT_INSET = 8
local ROW_STEP = 8 -- A section's rows step in so their bar sits under its text
local ROW_TEXT = 12 -- A row's text from its bar
local HEADER_GAP = 2 -- Between stacked headers
local ROWS_GAP = 8 -- Under a section's open rows, folding with them
local ITEM_SPACING = 1

---Creates the sidebar panel
---@param parent Frame
---@param opts KajiGUISidebarConfig
---@return table sidebar
function InstanceMixin:CreateSidebar(parent, opts)
    opts = opts or {}
    local gui = self
    local theme = self.theme
    local onSelect = opts.onSelect
    local isDisabled = opts.isDisabled or function(e) return e.disabled end
    local pad = theme.paddingSmall

    -- Page ground as the content area's, the list a panel on it as a page's list is
    local frame = CreateFrame('Frame', nil, parent, 'BackdropTemplate')
    if not opts.onPage then
        gui:AddPageGround(frame)
    end

    -- Inset as a page's list is, flush right where the next column's inset is the gap
    local panel = CreateFrame('Frame', nil, frame, 'BackdropTemplate')
    panel:NCSetPoint('TOPLEFT', frame, 'TOPLEFT', pad, -pad)
    panel:NCSetPoint('BOTTOMRIGHT', frame, 'BOTTOMRIGHT', 0, pad)
    local RestylePanel = gui:CreatePanelChrome(panel)

    local scrollFrame = CreateFrame('ScrollFrame', nil, panel)
    scrollFrame:SetFrameLevel(panel:GetFrameLevel() + 5)
    -- Inside the panel's border, which the list would scroll over, under the window's top
    scrollFrame:NCSetPoint('TOPLEFT', panel, 'TOPLEFT', theme.borderSize, -(theme.borderSize + (opts.top or 0)))
    scrollFrame:NCSetPoint('BOTTOMRIGHT', panel, 'BOTTOMRIGHT', -theme.borderSize, theme.borderSize)
    scrollFrame:SetClipsChildren(true)

    local scrollChild = CreateFrame('Frame', nil, scrollFrame)
    scrollChild:NCSetHeight(1)
    scrollChild:SetFrameLevel(scrollFrame:GetFrameLevel() + 1)
    scrollFrame:SetScrollChild(scrollChild)

    local scrollbar = gui:CreateScrollbar(scrollFrame, {
        width = theme.scrollbarWidth,
        thumbHeight = 40,
        padding = { top = -1, bottom = -1, right = 0 },
        scrollStep = 40,
    })

    local scrollbarVisible = false
    local function UpdateScrollChildWidth()
        local w = scrollFrame:GetWidth()
        if not w or w <= 0 then return end
        scrollChild:NCSetWidth(scrollbarVisible and (w - (theme.scrollbarWidth or 16)) or w)
    end
    local function UpdateScrollbar()
        local visible = scrollbar:UpdateVisibility(scrollChild:GetHeight(), scrollFrame:GetHeight())
        -- The track runs the panel's full height, so the window's top steps aside with the rows
        if visible ~= scrollbarVisible and opts.onScrollbar then
            Core:SafeCall(opts.onScrollbar, visible)
        end
        scrollbarVisible = visible
        UpdateScrollChildWidth()
    end
    scrollChild:HookScript('OnSizeChanged', UpdateScrollbar)
    scrollFrame:HookScript('OnSizeChanged', UpdateScrollbar)
    scrollFrame:HookScript('OnShow', function() UpdateScrollbar() end)
    frame:HookScript('OnSizeChanged', UpdateScrollChildWidth)

    local sidebar = {
        frame = frame,
        panel = panel,
        scrollFrame = scrollFrame,
        scrollChild = scrollChild,
        scrollbar = scrollbar,
        config = opts.config,
        expanded = {},
        anims = {}, -- [sectionId] = { p, from, to, t, duration }
        selected = nil,
        results = nil,
    }

    local headerPool, itemPool = {}, {}
    local activeHeaders, activeItems = {}, {}
    local ApplyItemState, ApplyHeaderSelection -- Defined under Visual state, the row scripts call them

    -- A selectable row's label, its rest color lighter on hover and the accent when selected
    local function PaintLabel(row, rest)
        local l, h = Kaji.RowSelectionProgress(row)
        local ac = theme.accent
        local r, g, b = gui:HoverColor(rest, h)
        row.label:SetTextColor(r + (ac[1] - r) * l, g + (ac[2] - g) * l, b + (ac[3] - b) * l, 1)
    end

    -- Header --

    local function CreateHeader()
        local header = CreateFrame('Button', nil, scrollChild)
        header:NCSetHeight(theme.navHeaderHeight)
        header:EnableMouse(true)
        header:RegisterForClicks('LeftButtonUp')

        -- Hover previews the selection dimmed, as on the rows, for a section header too
        gui:CreateRowSelection(header)

        local label = header:CreateFontString(nil, 'OVERLAY')
        label:NCSetPoint('LEFT', header, 'LEFT', TEXT_INSET, 0)
        label:SetJustifyH('LEFT')
        label:SetWordWrap(false)
        header.label = label

        local arrow = header:CreateTexture(nil, 'OVERLAY')
        arrow:NCSetSize(CHEVRON_SIZE, CHEVRON_SIZE)
        arrow:NCSetPoint('RIGHT', header, 'RIGHT', -TEXT_INSET, 0)
        arrow:SetTexture(theme.stepperTexture)
        arrow:NCDisablePixelSnap()
        header.arrow = arrow

        -- Collapsed points right, expanded points down
        local animGroup = arrow:CreateAnimationGroup()
        local rotation = animGroup:CreateAnimation('Rotation')
        rotation:SetOrigin('CENTER', 0, 0)
        animGroup:SetScript('OnFinished', function()
            arrow:SetRotation(header.isExpanded and 0 or PI / 2)
        end)
        header.SetArrowState = function(self, expanded)
            if self.isExpanded == expanded and animGroup:IsPlaying() then return end
            animGroup:Stop()
            self.isExpanded = expanded
            arrow:SetRotation(expanded and 0 or PI / 2)
        end
        header.AnimateArrow = function(self, expanded)
            if self.isExpanded == expanded then return end
            animGroup:Stop()
            rotation:SetDuration(expanded and theme.expandDuration or theme.collapseDuration)
            rotation:SetSmoothing(expanded and 'OUT' or 'IN')
            rotation:SetRadians(expanded and -PI / 2 or PI / 2)
            self.isExpanded = expanded
            animGroup:Play()
        end

        header:SetScript('OnUpdate', function(_, elapsed)
            if gui:StepRowSelection(header, elapsed) and not header.disabled then
                PaintLabel(header, theme.accent)
            end
        end)
        header:SetScript('OnEnter', function()
            if header.disabled then return end
            header.hovered = true
            ApplyHeaderSelection(header)
            if not header.leafId then
                header.arrow:SetVertexColor(theme.textSecondary[1], theme.textSecondary[2], theme.textSecondary[3], 1)
            end
        end)
        header:SetScript('OnLeave', function()
            header.hovered = nil
            if header.disabled then return end
            ApplyHeaderSelection(header)
            if not header.leafId then
                header.arrow:SetVertexColor(theme.textSecondary[1], theme.textSecondary[2], theme.textSecondary[3], 0.7)
            end
        end)
        header:SetScript('OnClick', function()
            if header.disabled then return end
            if header.leafId then
                sidebar:Select(header.leafId)
            else
                sidebar:ToggleSection(header.sectionId)
            end
        end)

        return header
    end

    local function AcquireHeader()
        for _, h in ipairs(headerPool) do
            if not h.inUse then
                h.inUse = true
                h:Show()
                return h
            end
        end
        local h = CreateHeader()
        h.inUse = true
        headerPool[#headerPool + 1] = h
        return h
    end

    -- Item --

    local function CreateItem()
        ---@type KajiGUISidebarItem
        local item = CreateFrame('Button', nil, scrollChild)
        item:NCSetHeight(theme.navRowHeight)
        item:EnableMouse(true)
        item:RegisterForClicks('LeftButtonUp')

        -- Hover previews the selection dimmed, so there's no separate hover wash
        gui:CreateRowSelection(item)

        local label = item:CreateFontString(nil, 'OVERLAY')
        label:NCSetPoint('LEFT', item, 'LEFT', ROW_TEXT, 0)
        label:NCSetPoint('RIGHT', item, 'RIGHT', -pad, 0)
        label:SetJustifyH('LEFT')
        label:SetWordWrap(false)
        item.label = label

        item:SetScript('OnUpdate', function(self, elapsed)
            if gui:StepRowSelection(self, elapsed) and not self.disabled then
                PaintLabel(self, theme.textSecondary)
            end
        end)
        item:SetScript('OnEnter', function(self)
            if self.disabled then return end
            self.hovered = true
            ApplyItemState(self)
        end)
        item:SetScript('OnLeave', function(self)
            self.hovered = nil
            if not self.disabled then
                ApplyItemState(self)
            end
        end)
        item:SetScript('OnClick', function(self)
            if not self.disabled then
                sidebar:Select(self.id, self.searchResult)
            end
        end)

        return item
    end

    local function AcquireItem()
        for _, it in ipairs(itemPool) do
            if not it.inUse then
                it.inUse = true
                it:Show()
                return it
            end
        end
        local it = CreateItem()
        it.inUse = true
        itemPool[#itemPool + 1] = it
        return it
    end

    local containerPool = {}
    -- Blocks in order, { frame, height }, { frame, section, full } or { gap }
    local layout = {}

    local function AcquireContainer()
        for _, c in ipairs(containerPool) do
            if not c.inUse then
                c.inUse = true
                c:Show()
                return c
            end
        end
        local c = CreateFrame('Frame', nil, scrollChild)
        c:SetClipsChildren(true)
        c:SetFrameLevel(scrollChild:GetFrameLevel() + 1)

        c.inUse = true
        containerPool[#containerPool + 1] = c
        return c
    end

    -- Rows are only marked free here, SweepUnused hides the unclaimed after the render
    -- A row that stays is never hidden and shown again, which would reset its hover and blink
    local function ReleaseAll()
        for _, c in ipairs(containerPool) do
            c.inUse = false
        end
        wipe(layout)
        for _, h in ipairs(headerPool) do
            h.inUse = false
            h.disabled = nil
            h.leafId = nil
            h.sectionId = nil
        end
        for _, it in ipairs(itemPool) do
            it.inUse = false
            it.disabled = nil
            it.id = nil
            it.searchResult = nil
        end
        wipe(activeHeaders)
        wipe(activeItems)
    end

    local function SweepUnused()
        for _, c in ipairs(containerPool) do
            if not c.inUse and c:IsShown() then
                c:Hide()
                c:ClearAllPoints()
            end
        end
        for _, h in ipairs(headerPool) do
            if not h.inUse and h:IsShown() then
                gui:SetRowSelection(h, 0, 0, true)
                h:Hide()
                h:ClearAllPoints()
            end
        end
        for _, it in ipairs(itemPool) do
            if not it.inUse and it:IsShown() then
                gui:SetRowSelection(it, 0, 0, true)
                it:Hide()
                it:ClearAllPoints()
            end
        end
    end

    -- Visual state --

    ---@param instant? boolean snap, for a row just configured; selection and hover changes crossfade
    function ApplyItemState(item, instant)
        if item.disabled then
            gui:SetRowSelection(item, 0, 0, true)
            item.label:SetTextColor(theme.textSecondary[1], theme.textSecondary[2], theme.textSecondary[3], 0.35)
            return
        end
        local selected = item.id == sidebar.selected
        gui:SetRowSelection(item, selected and 1 or 0, item.hovered and not selected and 1 or 0, instant)
        if instant then
            PaintLabel(item, theme.textSecondary)
        end
    end

    ---A leaf header selects like a row but a section header only shows the hover preview
    ---@param instant? boolean
    function ApplyHeaderSelection(header, instant)
        if header.disabled then
            gui:SetRowSelection(header, 0, 0, true)
            return
        end
        local selected = header.leafId ~= nil and header.leafId == sidebar.selected
        gui:SetRowSelection(header, selected and 1 or 0, header.hovered and not selected and 1 or 0, instant)
        if instant then
            PaintLabel(header, theme.accent)
        end
    end

    ---@param parent? Frame a section container; the scroll child otherwise
    local function ConfigureItem(item, id, text, yOffset, searchResult, parent)
        local host = parent or scrollChild
        item:SetParent(host)
        item:SetFrameLevel(host:GetFrameLevel() + 2)
        item:NCSetHeight(theme.navRowHeight)
        item:ClearAllPoints()
        -- Search results step in too, so every row's text shares one edge
        item:NCSetPoint('TOPLEFT', host, 'TOPLEFT', ROW_STEP, -yOffset)
        item:NCSetPoint('TOPRIGHT', host, 'TOPRIGHT', 0, -yOffset)
        item.id = id
        item.searchResult = searchResult
        item.label:Show()
        gui:ApplyFont(item.label, 'normal')
        item.label:SetText(text or '')
        activeItems[#activeItems + 1] = item
    end

    local function ConfigureHeader(header, entry, isLeaf)
        header:SetParent(scrollChild)
        header:SetFrameLevel(scrollChild:GetFrameLevel() + 2)
        header:NCSetHeight(theme.navHeaderHeight)
        header.label:Show()
        gui:ApplyFont(header.label, 'medium')
        header.label:SetText(entry.text or '')

        local disabled = isDisabled(entry) or false
        header.disabled = disabled

        if disabled then
            header.label:SetTextColor(theme.textSecondary[1], theme.textSecondary[2], theme.textSecondary[3], 0.35)
            header.arrow:SetVertexColor(theme.textSecondary[1], theme.textSecondary[2], theme.textSecondary[3], 0.35)
        else
            header.label:SetTextColor(theme.accent[1], theme.accent[2], theme.accent[3], 1)
            header.arrow:SetVertexColor(theme.textSecondary[1], theme.textSecondary[2], theme.textSecondary[3], 0.7)
        end

        if isLeaf then
            header.leafId = entry.id
            header.sectionId = nil
            header.arrow:Hide()
        else
            header.leafId = nil
            header.sectionId = entry.id
            header.arrow:Show()
            header:SetArrowState(sidebar.expanded[entry.id] == true)
        end
        ApplyHeaderSelection(header, true)
        activeHeaders[#activeHeaders + 1] = header
    end

    -- Rendering --

    ---@param sectionId string
    ---@return number progress 0 collapsed .. 1 expanded
    local function SectionProgress(sectionId)
        local anim = sidebar.anims[sectionId]
        if anim then
            return anim.p
        end
        return sidebar.expanded[sectionId] and 1 or 0
    end

    ---@param block Frame
    ---@param y number
    local function Place(block, y)
        block:ClearAllPoints()
        block:NCSetPoint('TOPLEFT', scrollChild, 'TOPLEFT', 0, -y)
        block:NCSetPoint('TOPRIGHT', scrollChild, 'TOPRIGHT', 0, -y)
    end

    -- Places the rendered blocks top to bottom, cheap enough for every frame of an animation
    local function Relayout()
        local y = pad
        for _, block in ipairs(layout) do
            if block.gap then
                y = y + block.gap
            elseif block.section then
                local height = floor(block.full * SectionProgress(block.section) + 0.5)
                Place(block.frame, y)
                block.frame:NCSetHeight(max(height, 1))
                block.frame:SetShown(height > 0)
                y = y + height
            else
                Place(block.frame, y)
                y = y + block.height
            end
        end
        scrollChild:NCSetHeight(y + pad)

        -- A shorter list must not leave the view scrolled past its new end, which hides the top rows
        scrollFrame:UpdateScrollChildRect()
        local maxScroll = max(0, scrollChild:GetHeight() - scrollFrame:GetHeight())
        if scrollFrame:GetVerticalScroll() > maxScroll then
            scrollbar:SetValue(maxScroll)
            scrollFrame:SetVerticalScroll(maxScroll)
        end
    end

    local function RenderTree()
        if not sidebar.config then
            scrollChild:NCSetHeight(1)
            return
        end
        for _, entry in ipairs(sidebar.config) do
            local header = AcquireHeader()
            local isLeaf = entry.type == 'item'
            ConfigureHeader(header, entry, isLeaf)
            layout[#layout + 1] = { frame = header, height = theme.navHeaderHeight }

            -- A collapsing section keeps its children until the animation has closed over them
            if not isLeaf and entry.items and (sidebar.expanded[entry.id] or sidebar.anims[entry.id]) then
                local container = AcquireContainer()
                local sectionDisabled = isDisabled(entry)
                local y = 0
                for _, child in ipairs(entry.items) do
                    local item = AcquireItem()
                    ConfigureItem(item, child.id, child.text, y, nil, container)
                    item.disabled = sectionDisabled or isDisabled(child) or false
                    item:EnableMouse(not item.disabled)
                    ApplyItemState(item, true)
                    y = y + theme.navRowHeight + ITEM_SPACING
                end
                layout[#layout + 1] = { frame = container, section = entry.id, full = y - ITEM_SPACING + ROWS_GAP }
            end
            layout[#layout + 1] = { gap = HEADER_GAP }
        end
        Relayout()
    end

    -- Expanding eases out and collapsing eases in, a finished section renders again once
    local driver = CreateFrame('Frame', nil, frame)
    local function StepAnimations(_, elapsed)
        if sidebar.results then
            wipe(sidebar.anims)
        end

        local finished, running = Kaji.StepFolds(sidebar.anims, elapsed)
        if finished then
            for _, id in ipairs(finished) do
                sidebar.anims[id] = nil
            end
        end

        if not running then
            driver:SetScript('OnUpdate', nil)
        end
        if sidebar.results then return end
        if finished then
            sidebar:Refresh()
        else
            Relayout()
        end
    end

    local function RenderResults(results)
        local y = pad
        if #results == 0 then
            if not sidebar.emptyText then
                sidebar.emptyText = scrollChild:CreateFontString(nil, 'OVERLAY')
                gui:ApplyFont(sidebar.emptyText, 'normal')
            end
            sidebar.emptyText:SetTextColor(theme.textSecondary[1], theme.textSecondary[2], theme.textSecondary[3], 0.6)
            sidebar.emptyText:SetText(L['No results found'])
            sidebar.emptyText:ClearAllPoints()
            sidebar.emptyText:NCSetPoint('TOP', scrollChild, 'TOP', 0, -y - 10)
            sidebar.emptyText:Show()
            scrollChild:NCSetHeight(y + 40)
            return
        end
        if sidebar.emptyText then
            sidebar.emptyText:Hide()
        end

        for _, result in ipairs(results) do
            local item = AcquireItem()
            ConfigureItem(item, result.id, nil, y, result)
            local text
            if result.isWidget then
                text = ' |cFFAAAAAA» |r ' .. result.text
            else
                local hex = format('%02X%02X%02X', theme.accent[1] * 255, theme.accent[2] * 255, theme.accent[3] * 255)
                text = '|cFF' .. hex .. result.text .. '|r |cFF888888(' .. (result.sectionText or '') .. ')|r'
            end
            item.label:SetText(text)
            item.disabled = false
            item:EnableMouse(true)
            ApplyItemState(item, true)
            y = y + theme.navRowHeight + ITEM_SPACING
        end
        scrollChild:NCSetHeight(y + pad)
    end

    function sidebar:Refresh()
        ReleaseAll()
        if self.results then
            RenderResults(self.results)
        else
            if self.emptyText then
                self.emptyText:Hide()
            end
            RenderTree()
        end
        SweepUnused()
    end

    function sidebar:ToggleSection(sectionId)
        local expanding = not self.expanded[sectionId]
        self.expanded[sectionId] = expanding or nil

        local header = self:GetHeader(sectionId)
        if header then
            header:AnimateArrow(expanding)
        end

        gui:StartFold(self.anims, sectionId, expanding and 1 or 0)
        self:Refresh()
        driver:SetScript('OnUpdate', StepAnimations)
    end

    function sidebar:GetHeader(sectionId)
        for _, h in ipairs(activeHeaders) do
            if h.inUse and h.sectionId == sectionId then
                return h
            end
        end
    end

    ---Selects an entry in place without a rebuild and fires onSelect
    ---@param id string
    ---@param searchResult? table
    function sidebar:Select(id, searchResult)
        self:SetSelected(id, true)
        if onSelect then
            Core:SafeCall(onSelect, id, searchResult)
        end
    end

    ---Marks an entry selected visually without firing onSelect (restore / external navigation)
    ---@param animate? boolean crossfade, for a click; restores and navigation from elsewhere snap
    function sidebar:SetSelected(id, animate)
        -- A click's onSelect navigates back here, so marking it again would cut its fade short
        if id == self.selected and not animate then return end
        self.selected = id
        for _, it in ipairs(activeItems) do
            ApplyItemState(it, not animate)
        end
        for _, h in ipairs(activeHeaders) do
            if h.leafId then
                ApplyHeaderSelection(h, not animate)
            end
        end
    end

    ---Expands the header owning itemId
    ---@return boolean changed true when a collapsed header was opened, so callers can skip a Refresh
    function sidebar:EnsureExpandedFor(itemId)
        if not self.config then return false end
        for _, entry in ipairs(self.config) do
            if entry.type ~= 'item' and entry.items then
                for _, child in ipairs(entry.items) do
                    if child.id == itemId then
                        local changed = not self.expanded[entry.id]
                        self.expanded[entry.id] = true
                        return changed
                    end
                end
            end
        end
        return false
    end

    function sidebar:ShowResults(results)
        self.results = results
        self:Refresh()
    end

    function sidebar:ClearResults()
        self.results = nil
        self:Refresh()
    end

    function sidebar:GetExpanded() return self.expanded end

    function sidebar:SetExpanded(tbl)
        wipe(self.expanded)
        if tbl then
            for k, v in pairs(tbl) do
                self.expanded[k] = v
            end
        end
    end

    function sidebar:SetConfig(config)
        self.config = config
        wipe(self.expanded)
        if config then
            for _, entry in ipairs(config) do
                if entry.type ~= 'item' and entry.defaultExpanded then
                    self.expanded[entry.id] = true
                end
            end
        end
    end

    RestylePanel()
    gui.RegisterCallback(sidebar, 'ThemeChanged', function()
        RestylePanel()
        sidebar:Refresh()
    end)

    if opts.config then
        sidebar:SetConfig(opts.config)
    end
    return sidebar
end

-- Column --

---A page's list drawn as this sidebar under a Back row, for a page that takes the window
---@param parent Frame
---@param opts KajiGUIColumnOptions
---@return table column
function InstanceMixin:CreateSidebarColumn(parent, opts)
    local gui, theme = self, self.theme
    local rowHeight = gui:SearchBoxHeight()
    -- The page's own items by key, handed back on select
    local items = {}

    -- Where the window's sidebar has its search, stepping aside for the scrollbar the same way
    local sidebar, back
    local function AnchorBack(scrollbarShown)
        if not back then return end

        back:ClearAllPoints()
        back:NCSetPoint('TOPLEFT', sidebar.panel, 'TOPLEFT', theme.borderSize, -theme.borderSize)
        back:NCSetPoint('TOPRIGHT', sidebar.panel, 'TOPRIGHT', -(scrollbarShown and theme.scrollbarWidth or theme.borderSize), -theme.borderSize)
    end

    sidebar = gui:CreateSidebar(parent, {
        top = rowHeight,
        onPage = true,
        onScrollbar = AnchorBack,
        onSelect = function(key)
            opts.onSelect(key, items[key])
        end,
    })
    back = gui:CreateButton(sidebar.panel, L['Back'], {
        height = rowHeight,
        image = theme.backTexture,
        imageColor = theme.accent,
        bgColor = theme.bgDark,
        callback = opts.onBack,
    })
    AnchorBack(false)

    local column = { frame = sidebar.frame }

    -- A label starts a section, the items after it are its rows
    ---@param sd KajiGUIPageSidebar
    ---@return table[] items
    function column:SetConfig(sd)
        wipe(items)
        local list = sd.items
        if type(list) == 'function' then
            list = list()
        end
        local config, section = {}, nil
        for _, item in ipairs(list) do
            if item.type == 'label' then
                section = { type = 'header', id = item.key, text = item.text, items = {}, defaultExpanded = true }
                config[#config + 1] = section
            else
                items[item.key] = item
                local entry = { type = 'item', id = item.key, text = item.text, disabled = item.disabled }
                if section then
                    section.items[#section.items + 1] = entry
                else
                    config[#config + 1] = entry
                end
            end
        end
        sidebar.frame:NCSetWidth(sd.width)
        sidebar:SetConfig(config)
        sidebar:Refresh()
        return list
    end

    ---@param key any
    function column:SetSelected(key)
        if sidebar:EnsureExpandedFor(key) then
            sidebar:Refresh()
        end
        sidebar:SetSelected(key)
    end

    return column
end

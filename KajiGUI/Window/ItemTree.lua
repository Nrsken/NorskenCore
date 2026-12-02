---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local MEDIA = Core.Media.GUITextures
local L = Core.L

local IsControlKeyDown = IsControlKeyDown
local IsShiftKeyDown = IsShiftKeyDown
local CreateFrame = CreateFrame
local GameTooltip = GameTooltip
local strlower = string.lower
local format = string.format
local tremove = table.remove
local strfind = string.find
local strtrim = string.trim
local floor = math.floor
local wipe = table.wipe
local ipairs = ipairs
local select = select
local max = math.max
local min = math.min
local pairs = pairs
local PI = math.pi
local next = next

local After = C_Timer.After

local WIDTH = 260
local ROW_GAP = 2
local CHILD_INDENT = 9
-- Even, so the ungroup arrow centers on the 32px row without a half pixel
local ARROW_SIZE = 10
local SMALL_BUTTON = 14
local ACTION_ICON = 14
local DRAG_SOURCE_ALPHA = 0.35
local ACCENT_BAR_WIDTH = 2

-- The collapse texture points down at rotation 0
local ARROW_UP, ARROW_LEFT = PI, -PI / 2

local STATE_COLORS = { loaded = 'success', standby = 'warning', unloaded = 'textMuted', disabled = 'textMuted' }
-- Locale keys, as this file loads before a language is chosen
local STATE_TEXT = {
    loaded = { 'Loaded', 'This display is currently loaded' },
    standby = { 'Standby', 'This display is on standby, it will be loaded when needed.' },
    unloaded = { 'Not Loaded', 'This display is not currently loaded' },
    disabled = { 'Disabled', 'This display is turned off.' },
}

-- Kaji's tooltip look, an accent title and a secondary body
---@param theme KajiTheme
---@param owner Frame
---@param title string
---@param text string?
local function ShowTooltip(theme, owner, title, text)
    local accent, secondary = theme.accent, theme.textSecondary
    Kaji.AnchorTooltip(owner)
    GameTooltip:SetText(title, accent[1], accent[2], accent[3], 1, false)
    if text then
        GameTooltip:AddLine(text, secondary[1], secondary[2], secondary[3], true)
    end
    GameTooltip:Show()
end

local function HideTooltip()
    GameTooltip:Hide()
end

--[[
# ItemTree

The collection list, a page's own things (CDM displays, BigWigs timers) as icon rows in banded
sections, its rows typed by KajiGUIItemTreeRowData. A ContentArea column picked with
sidebar.create, where navigation pages use MiniSidebar

## Example

sidebar = { create = gui.CreateItemTree, items = function() return { sections = sections } end }
]]

---@param parent Frame
---@param opts { onSelect: fun(key: string?, item: table?) }
---@return table tree
function InstanceMixin:CreateItemTree(parent, opts)
    local gui = self
    local theme = gui.theme
    -- A pixel clear of the row's top and bottom, where the selection draws its lines
    local iconSize = theme.iconRowHeight - 2
    local pad = theme.paddingSmall
    local onSelect = opts.onSelect

    local frame = CreateFrame('Frame', nil, parent)
    frame:NCSetWidth(WIDTH)

    -- Inset as the page list's panel, flush right where the page's card inset is the gap
    local panel = CreateFrame('Frame', nil, frame, 'BackdropTemplate')
    panel:NCSetPoint('TOPLEFT', frame, 'TOPLEFT', pad, -pad)
    panel:NCSetPoint('BOTTOMRIGHT', frame, 'BOTTOMRIGHT', 0, pad)
    local RestylePanel = gui:CreatePanelChrome(panel)

    local tree = {
        frame = frame,
        selected = nil,
        -- Every selected row, ctrl and shift click add to it
        picked = {},
        -- Every display row, collapsed ones included
        rowKeys = {},
        -- Drawn row keys top to bottom, for shift click ranges
        order = {},
        leaves = {},
        search = '',
        -- A group or section opening or closing, { p, from, to, t, duration } by key
        anims = {},
    }

    -- Search --

    local searchBox = gui:CreateSearchBox(panel, {
        onChanged = function(text)
            tree.search = strlower(strtrim(text))
            tree:Render(true)
        end,
    })

    -- Actions --

    -- Icon buttons right of the search field
    -- Each def's is made once and kept, as the pages sharing this column bring their own
    local fieldHeight = gui:SearchBoxHeight() - theme.barInset * 2
    -- Buttons by def, then the current page's in order
    local buttons, shownButtons = {}, {}

    -- As wide as the section bands, stepping aside for the full height scrollbar track
    -- The search's own inset reaches past the band edges
    ---@param scrollbarShown boolean
    local function AnchorTop(scrollbarShown)
        local right = -(theme.borderSize + (scrollbarShown and theme.scrollbarWidth or 0))
        local step = fieldHeight + pad
        for i, button in ipairs(shownButtons) do
            button:ClearAllPoints()
            button:NCSetPoint('TOPRIGHT', panel, 'TOPRIGHT', right - (#shownButtons - i) * step, -theme.borderSize - theme.barInset)
        end
        searchBox:ClearAllPoints()
        searchBox:NCSetPoint('TOPLEFT', panel, 'TOPLEFT', theme.borderSize - theme.barInset, -theme.borderSize)
        searchBox:NCSetPoint('TOPRIGHT', panel, 'TOPRIGHT', right + theme.barInset - #shownButtons * step, -theme.borderSize)
    end
    AnchorTop(false)

    -- List --

    -- Inside the panel's border, which the list would scroll over otherwise
    -- These sections start flush under the search, so the sidebar's gap is made here
    local scrollFrame = CreateFrame('ScrollFrame', nil, panel)
    scrollFrame:SetClipsChildren(true)
    scrollFrame:NCSetPoint('TOPLEFT', searchBox, 'BOTTOMLEFT', theme.barInset, -pad)
    scrollFrame:NCSetPoint('BOTTOMRIGHT', panel, 'BOTTOMRIGHT', -theme.borderSize, theme.borderSize)

    local scrollChild = CreateFrame('Frame', nil, scrollFrame)
    scrollChild:NCSetHeight(1)
    scrollFrame:SetScrollChild(scrollChild)

    local scrollbar = gui:CreateScrollbar(scrollFrame, {
        width = theme.scrollbarWidth,
        thumbHeight = 40,
        padding = { top = 0, bottom = 0, right = 0 },
        scrollStep = 40,
    })

    local scrollbarVisible = false
    local function UpdateScrollbar()
        local visible = scrollbar:UpdateVisibility(scrollChild:GetHeight(), scrollFrame:GetHeight())
        if visible ~= scrollbarVisible then
            scrollbarVisible = visible
            AnchorTop(visible)
        end
        local w = scrollFrame:GetWidth()
        if w and w > 0 then
            scrollChild:NCSetWidth(w - (scrollbarVisible and theme.scrollbarWidth or 0))
        end
        scrollFrame:UpdateScrollChildRect()
    end
    scrollFrame:HookScript('OnSizeChanged', UpdateScrollbar)
    frame:HookScript('OnSizeChanged', UpdateScrollbar)

    local rowPool, activeRows = {}, {}
    local sectionPool, activeSections = {}, {}
    local BeginDrag, renameBox, dragger

    -- Rows --

    ---@param row KajiGUITreeRow
    ---@param instant? boolean Snap, for a row just configured
    local function ApplyRowState(row, instant)
        local data = row.data
        local alpha = data.enabled and 1 or theme.disabledAlpha
        local selected = data.key == tree.selected or tree.picked[data.key]
        local hovered = not selected and row.hovered
        gui:SetRowSelection(row, selected and 1 or 0, hovered and 1 or 0, instant)
        local c = selected and theme.accent or hovered and theme.textPrimary or theme.textSecondary
        row.title:SetTextColor(c[1], c[2], c[3], alpha)
        local dragged = dragger.state and dragger.state.moving[data.key]
        row:SetAlpha(dragged and DRAG_SOURCE_ALPHA or tree.locked and theme.disabledAlpha or 1)
    end

    ---@return KajiGUITreeRow
    local function CreateRow()
        -- Its fields go on below
        ---@type KajiGUITreeRow
        local row = CreateFrame('Button', nil, scrollChild)
        row:NCSetHeight(theme.iconRowHeight)
        row:RegisterForClicks('LeftButtonUp', 'RightButtonUp')
        row:RegisterForDrag('LeftButton')

        row.bg = row:CreateTexture(nil, 'BACKGROUND')
        row.bg:SetColorTexture(1, 1, 1, 0.03)

        -- The sidebars' selection, its bar moved onto the indented background in ConfigureRow
        gui:CreateRowSelection(row)
        row:SetScript('OnUpdate', function(self, elapsed)
            gui:StepRowSelection(self, elapsed)
        end)

        row.dropFill = row:CreateTexture(nil, 'BACKGROUND', nil, 3)
        row.dropFill:Hide()

        -- Reorder column for icons inside a group, up, out of the group and down
        row.up = gui:CreateIconButton(row, theme.stepperTexture, ARROW_SIZE)
        row.up.icon:SetRotation(ARROW_UP)
        gui:SetTooltip(row.up, L['Move Up'], L["Move this display up in its group's order"])
        row.up:SetScript('OnClick', function() tree.sd.onMoveInGroup(row.data.key, -1) end)

        row.ungroup = gui:CreateIconButton(row, theme.stepperTexture, ARROW_SIZE)
        row.ungroup.icon:SetRotation(ARROW_LEFT)
        gui:SetTooltip(row.ungroup, L['Ungroup'], L['Remove this display from its group'])
        row.ungroup:SetScript('OnClick', function() tree.sd.onUngroup(row.data.key) end)

        row.down = gui:CreateIconButton(row, theme.stepperTexture, ARROW_SIZE)
        gui:SetTooltip(row.down, L['Move Down'], L["Move this display down in its group's order"])
        row.down:SetScript('OnClick', function() tree.sd.onMoveInGroup(row.data.key, 1) end)

        row.iconBorder = row:CreateTexture(nil, 'ARTWORK', nil, -1)
        row.iconBorder:NCDisablePixelSnap()
        row.iconBorder:NCSetSize(iconSize, iconSize)
        row.iconBorder:SetColorTexture(0, 0, 0, 1)

        row.icon = row:CreateTexture(nil, 'ARTWORK')
        row.icon:NCDisablePixelSnap()
        row.icon:NCSetSize(iconSize - 2, iconSize - 2)
        row.icon:NCSetPoint('CENTER', row.iconBorder, 'CENTER', 0, 0)
        row.icon:SetTexCoord(theme.iconCrop, 1 - theme.iconCrop, theme.iconCrop, 1 - theme.iconCrop)

        -- A display's picture in the WA style, drawn over the icon square
        row.canvas = CreateFrame('Frame', nil, row)
        row.canvas:NCSetSize(iconSize - 2, iconSize - 2)
        row.canvas:NCSetPoint('CENTER', row.iconBorder, 'CENTER', 0, 0)

        row.title = row:CreateFontString(nil, 'OVERLAY')
        row.title:SetJustifyH('LEFT')
        row.title:SetWordWrap(false)

        row.expand = gui:CreateIconButton(row, MEDIA .. 'plus-sign.png', SMALL_BUTTON - 2)
        row.expand:SetScript('OnClick', function()
            local data = row.data
            tree:ToggleExpanded(data.key, not data.expanded)
        end)

        row.badge = gui:CreateIconButton(row, MEDIA .. 'plus-sign.png', SMALL_BUTTON - 2)

        row.state = gui:CreateIconButton(row, MEDIA .. 'power.png', SMALL_BUTTON - 2)

        row.eye = gui:CreateIconButton(row, MEDIA .. 'eye.png', SMALL_BUTTON + 2)
        gui:SetTooltip(row.eye, L['View'], L['Toggle the visibility of this display'])
        row.eye:SetScript('OnClick', function() tree.sd.onTogglePreview(row.data.key) end)

        row:SetScript('OnEnter', function(self)
            self.hovered = true
            ApplyRowState(self)
            if self.data.tooltip then
                Kaji.AnchorTooltip(self)
                self.data.tooltip(GameTooltip)
                GameTooltip:Show()
            end
        end)
        row:SetScript('OnLeave', function(self)
            self.hovered = nil
            ApplyRowState(self)
            HideTooltip()
        end)
        row:SetScript('OnClick', function(self, button)
            local key = self.data.key
            if button == 'RightButton' then
                if tree.locked then return end
                local picked = tree:GetPicked()
                if tree.picked[key] and #picked > 1 and tree.sd.onMultiContextMenu then
                    tree.sd.onMultiContextMenu(picked)
                elseif tree.sd.onContextMenu then
                    tree.sd.onContextMenu(key, self.data)
                end
                return
            end
            -- Shift and ctrl multi select, from a display already selected
            local anchor = tree.rowKeys[tree.selected] and tree.selected
            if anchor and IsShiftKeyDown() then
                tree:PickRange(anchor, key)
                return
            elseif anchor and IsControlKeyDown() then
                tree:TogglePick(key)
                return
            end
            -- Clicking the selected row again clears it, back to the general page or none
            tree:Select(key ~= tree.selected and key or tree.generalKey)
        end)
        row:SetScript('OnDragStart', function(self)
            if self.data.draggable and tree.sd.onMove and not tree.locked then
                BeginDrag(self)
            end
        end)

        return row
    end

    local function HideRegions(...)
        for i = 1, select('#', ...) do
            (select(i, ...)):Hide()
        end
    end

    ---@param row KajiGUITreeRow
    ---@param data table
    local function ConfigureRow(row, data)
        row.data = data

        local child = data.depth > 0
        local left = child and data.depth * CHILD_INDENT or 1

        row.bg:ClearAllPoints()
        row.bg:NCSetPoint('TOPLEFT', row, 'TOPLEFT', left, 0)
        row.bg:NCSetPoint('BOTTOMRIGHT', row, 'BOTTOMRIGHT', 0, 0)
        local bar = row.selection.bar
        bar:ClearAllPoints()
        bar:NCSetPoint('TOPLEFT', row.bg, 'TOPLEFT', 0, 0)
        bar:NCSetPoint('BOTTOMLEFT', row.bg, 'BOTTOMLEFT', 0, 0)

        local muted = theme.textMuted
        local reorder = child and not data.fixed
        for _, arrow in ipairs({ row.up, row.ungroup, row.down }) do
            -- Only a page whose rows can leave their group gets the middle arrow
            arrow:SetShown(reorder and (arrow ~= row.ungroup or tree.sd.onUngroup ~= nil))
            arrow:SetRestColor()
        end
        row.iconBorder:ClearAllPoints()
        if reorder then
            row.up:ClearAllPoints()
            row.ungroup:ClearAllPoints()
            row.down:ClearAllPoints()
            row.up:NCSetPoint('TOPLEFT', row.bg, 'TOPLEFT', 0, 0)
            row.ungroup:NCSetPoint('LEFT', row.bg, 'LEFT', 0, 0)
            row.down:NCSetPoint('BOTTOMLEFT', row.bg, 'BOTTOMLEFT', 0, 0)
            -- A locked tree dims the whole row, so its buttons only stop taking the mouse
            row.up:SetEnabled(data.canMoveUp == true)
            row.down:SetEnabled(data.canMoveDown == true)
            row.up:EnableMouse(not tree.locked)
            row.down:EnableMouse(not tree.locked)
            row.ungroup:EnableMouse(not tree.locked)
            row.iconBorder:NCSetPoint('LEFT', row.bg, 'LEFT', ARROW_SIZE + 2, 0)
        else
            -- A pixel past the selection bar, so the bar and the icon read as one edge
            row.iconBorder:NCSetPoint('LEFT', row.bg, 'LEFT', ACCENT_BAR_WIDTH + 1, 0)
        end

        row.icon:SetTexture(data.icon or Core.QuestionMarkTexture)
        row.icon:SetDesaturated(not data.enabled)
        row.icon:SetAlpha(data.enabled and 1 or theme.disabledAlpha)
        -- Every page shares these pooled rows, so another page's canvas drawing goes first
        HideRegions(row.canvas:GetRegions())
        local drawn = data.draw ~= nil and data.draw(row.canvas, iconSize - 2) == true
        row.canvas:SetShown(drawn)
        row.canvas:SetAlpha(data.enabled and 1 or theme.disabledAlpha)
        row.icon:SetShown(not drawn)

        -- The title sits over the state line or alone in the middle when the row has none
        local stateLine = data.isGroup or data.badge ~= nil or data.loadState ~= nil
        gui:ApplyFont(row.title, 'normal')
        row.title:SetText(data.text or '')
        row.title:ClearAllPoints()
        if stateLine then
            row.title:NCSetPoint('TOPLEFT', row.iconBorder, 'TOPRIGHT', 6, -2)
        else
            row.title:NCSetPoint('LEFT', row.iconBorder, 'RIGHT', 6, 0)
        end

        row.expand:ClearAllPoints()
        row.badge:ClearAllPoints()
        row.state:ClearAllPoints()
        row.badge:Hide()
        if data.isGroup then
            row.expand:Show()
            local hasChildren = (data.childCount or 0) > 0
            row.expand:SetEnabled(hasChildren)
            row.expand.icon:SetTexture(MEDIA .. (data.expanded and 'minus-sign.png' or 'plus-sign.png'))
            gui:SetTooltip(row.expand, data.expanded and L['Collapse'] or L['Expand'],
                hasChildren and (data.expanded and L["Hide this group's children"] or L["Show this group's children"])
                or L['Expansion is disabled because this group has no children'])
            row.expand:NCSetPoint('BOTTOMLEFT', row.iconBorder, 'BOTTOMRIGHT', 6, 3)
            row.state:NCSetPoint('LEFT', row.expand, 'RIGHT', 6, 0)
        elseif data.badge then
            row.expand:Hide()
            local badge = row.badge
            badge:Show()
            badge.icon:SetTexture(data.badge.texture)
            gui:SetTooltip(badge, data.badge.tipTitle, data.badge.tipText)
            badge:NCSetPoint('BOTTOMLEFT', row.iconBorder, 'BOTTOMRIGHT', 6, 3)
            row.state:NCSetPoint('LEFT', badge, 'RIGHT', 6, 0)
        else
            row.expand:Hide()
            -- Where a group's fold button sits
            row.state:NCSetPoint('BOTTOMLEFT', row.iconBorder, 'BOTTOMRIGHT', 6, 3)
        end

        row.state:SetShown(data.loadState ~= nil)
        if data.loadState then
            -- A display turned off says so, whatever its load conditions would give
            local state = data.enabled == false and 'disabled' or data.loadState
            row.state.icon:SetTexture(MEDIA .. (state == 'disabled' and 'power-off.png' or 'power.png'))
            row.state:SetRestColor(theme[STATE_COLORS[state]])
            gui:SetTooltip(row.state, data.stateTitle or L[STATE_TEXT[state][1]],
                data.stateText or (not data.stateTitle and L[STATE_TEXT[state][2]]) or nil)
        end

        row.eye:ClearAllPoints()
        row.eye:SetShown(data.preview ~= nil)
        row.eye:EnableMouse(not tree.locked)
        row.eye:NCSetPoint('RIGHT', row, 'RIGHT', -pad, 0)
        if data.preview == 2 then
            row.eye:SetRestColor(theme.accent, 1)
        elseif data.preview == 1 then
            row.eye:SetRestColor(theme.textPrimary, 0.9)
        else
            row.eye:SetRestColor(muted, 0.3)
        end
        gui:SetTooltip(row.eye, L['View'], data.preview == 2 and L['Pinned: shown while the options are open. Click to hide.']
            or L['Click to keep this display shown while the options are open.'])

        -- A warning shows on the row, so a problem is seen without opening the display
        gui:SetNotice(row, nil, data.warnings and { text = data.warnings } or nil, row.eye)

        -- The title runs up to the marker or the eye, whichever is shown first
        local marker = row._noticeMarker
        local edge = marker and marker:IsShown() and marker or data.preview ~= nil and row.eye or nil
        if edge then
            row.title:NCSetPoint('RIGHT', edge, 'LEFT', -4, 0)
        else
            row.title:NCSetPoint('RIGHT', row, 'RIGHT', -pad, 0)
        end

        row.dropFill:Hide()
        ApplyRowState(row, true)
        activeRows[#activeRows + 1] = row
    end

    -- Section headers --

    ---@return KajiGUITreeSection
    local function CreateSection()
        -- Its fields go on below
        ---@type KajiGUITreeSection
        local section = CreateFrame('Frame', nil, scrollChild, 'BackdropTemplate')
        section:NCSetHeight(theme.captionHeight)
        -- The band shares the panel's fill, so it's outlined as a button is to stand off it
        gui:SetBackdrop(section, { bg = 'bgMedium', border = 'widgetBorder', edgeSize = 'borderSize' })

        section.label = section:CreateFontString(nil, 'OVERLAY')
        section.label:SetJustifyH('LEFT')
        section.label:NCSetPoint('LEFT', section, 'LEFT', 6, 0)

        section.collapse = gui:CreateIconButton(section, MEDIA .. 'minus-sign.png', SMALL_BUTTON - 2)
        section.collapse:NCSetPoint('RIGHT', section, 'RIGHT', -pad, 0)
        section.collapse:SetScript('OnClick', function()
            tree:ToggleExpanded(section.data.key, section.data.collapsed == true)
        end)

        section.eye = gui:CreateIconButton(section, MEDIA .. 'eye.png', SMALL_BUTTON + 2)
        section.eye:NCSetPoint('RIGHT', section.collapse, 'LEFT', -6, 0)
        section.eye:SetScript('OnClick', function() tree.sd.onSectionPreview(section.data.key) end)

        return section
    end

    ---@param section KajiGUITreeSection
    ---@param data table
    local function ConfigureSection(section, data)
        section.data = data
        Kaji.RefreshBackdrop(section)

        gui:ApplyFont(section.label, 'normal')
        section.label:SetText(data.text)
        section.label:SetTextColor(theme.accent[1], theme.accent[2], theme.accent[3], 1)

        section.collapse.icon:SetTexture(MEDIA .. (data.collapsed and 'plus-sign.png' or 'minus-sign.png'))
        gui:SetTooltip(section.collapse, data.collapsed and L['Expand'] or L['Collapse'], data.collapseText)

        section.eye:SetShown(data.preview ~= nil)
        if data.preview then
            local c = data.preview == 2 and theme.accent or (data.preview == 1 and theme.textPrimary or theme.textMuted)
            section.eye:SetRestColor(c, data.preview == 0 and 0.3 or 1)
            gui:SetTooltip(section.eye, L['View'], data.previewText)
            section.eye:SetEnabled(not tree.locked)
        end

        activeSections[#activeSections + 1] = section
    end

    -- Rendering --

    local function Acquire(pool, create)
        for _, f in ipairs(pool) do
            if not f.inUse then
                f.inUse = true
                f:Show()
                return f
            end
        end
        local f = create()
        f.inUse = true
        pool[#pool + 1] = f
        return f
    end

    local clipPool = {}
    -- Rows and section headers top to bottom, open and close markers around an animating block
    local layout = {}

    ---@return Frame
    local function CreateClip()
        local clip = CreateFrame('Frame', nil, scrollChild)
        clip:SetClipsChildren(true)
        return clip
    end

    local Snap = Core.Pixel.ToPixelGrid

    -- Places everything every frame
    -- Offsets are differences of snapped absolute y, so a row in a clip never rounds twice
    local function Relayout()
        local y, stack = 0, {}
        local container, origin = scrollChild, 0
        for _, item in ipairs(layout) do
            if item.clip then
                local anim = item.open and tree.anims[item.open]
                stack[#stack + 1] = { container = container, origin = origin, start = y, clip = item.clip, p = anim and anim.p or 1 }
                local clip = item.clip
                clip:SetParent(container)
                clip:ClearAllPoints()
                local offset = Snap(origin) - Snap(y)
                clip:SetPoint('TOPLEFT', container, 'TOPLEFT', 0, offset)
                clip:SetPoint('TOPRIGHT', container, 'TOPRIGHT', 0, offset)
                container, origin = clip, y
            elseif item.close then
                local block = tremove(stack)
                local shown = floor((y - block.start) * block.p + 0.5)
                block.clip:SetHeight(max(Snap(block.start + shown) - Snap(block.start), 1))
                block.clip:SetShown(shown > 0)
                container, origin, y = block.container, block.origin, block.start + shown
            else
                local f = item.frame
                f:SetParent(container)
                f:ClearAllPoints()
                local offset = Snap(origin) - Snap(y)
                f:SetPoint('TOPLEFT', container, 'TOPLEFT', 0, offset)
                f:SetPoint('TOPRIGHT', container, 'TOPRIGHT', 0, offset)
                y = y + item.height + ROW_GAP
            end
        end
        scrollChild:NCSetHeight(max(y, 1))
        UpdateScrollbar()
    end

    ---@param text string?
    ---@return boolean
    local function Matches(text)
        return tree.search == '' or (text ~= nil and strfind(strlower(text), tree.search, 1, true) ~= nil)
    end

    ---@param reuse boolean? Draw the last content again, when only expansion or the search changed
    function tree:Render(reuse)
        if not self.sd then return end
        renameBox:End(false)
        for _, pool in ipairs({ rowPool, sectionPool, clipPool }) do
            for _, f in ipairs(pool) do
                f.inUse = false
            end
        end
        wipe(layout)
        wipe(activeRows)
        wipe(activeSections)

        -- The module is off, so rows can still be browsed but nothing in them edits
        self.locked = self.sd.locked ~= nil and self.sd.locked() == true
        local content = reuse and self.content or self.sd.items()
        self.content = content
        self.generalKey = content.general and content.general.key
        local leaves = {}
        if content.general then
            leaves[1] = content.general
        end
        -- Selectable, never drawn as rows
        for _, page in ipairs(content.pages or {}) do
            leaves[#leaves + 1] = page
        end

        local searching = self.search ~= ''

        -- A row stays while it or anything under it matches the search
        local function Visible(data)
            if Matches(data.text) then return true end
            for _, child in ipairs(data.children or {}) do
                if Visible(child) then return true end
            end
            return false
        end

        local rowKeys, order = self.rowKeys, self.order
        wipe(rowKeys)
        wipe(order)
        local function Collect(data)
            leaves[#leaves + 1] = data
            rowKeys[data.key] = true
            for _, child in ipairs(data.children or {}) do
                Collect(child)
            end
        end

        -- Every open block keeps its rows in a clip, so an animation never reparents them
        local function Add(data)
            if searching and not Visible(data) then return end
            order[#order + 1] = data.key
            local row = Acquire(rowPool, CreateRow)
            ConfigureRow(row, data)
            layout[#layout + 1] = { frame = row, height = theme.iconRowHeight }
            local children = data.children
            if children and children[1] and (data.expanded or searching or self.anims[data.key]) then
                layout[#layout + 1] = { open = not searching and data.key or nil, clip = Acquire(clipPool, CreateClip) }
                for _, child in ipairs(children) do
                    Add(child)
                end
                layout[#layout + 1] = { close = true }
            end
        end

        for _, section in ipairs(content.sections) do
            -- A section with no title is just its rows, for a page whose groups are its only structure
            if section.text then
                local header = Acquire(sectionPool, CreateSection)
                ConfigureSection(header, section)
                layout[#layout + 1] = { frame = header, height = theme.captionHeight }
            end

            local open = not section.collapsed or self.anims[section.key] ~= nil
            if open and section.rows[1] then
                layout[#layout + 1] = { open = section.key, clip = Acquire(clipPool, CreateClip) }
            end
            for _, data in ipairs(section.rows) do
                Collect(data)
                if open then
                    Add(data)
                end
            end
            if open and section.rows[1] then
                layout[#layout + 1] = { close = true }
            end
        end

        for _, pool in ipairs({ rowPool, sectionPool, clipPool }) do
            for _, f in ipairs(pool) do
                if not f.inUse then
                    f:Hide()
                end
            end
        end

        for key in pairs(self.picked) do
            if not rowKeys[key] then
                self.picked[key] = nil
            end
        end

        self.leaves = leaves
        Relayout()
    end

    -- Expand animation --

    -- Expand eases out and collapse eases in, as in the MiniSidebar
    -- A finished block renders once to drop closed rows
    local driver = CreateFrame('Frame', nil, frame)
    local function StepAnimations(_, elapsed)
        local finished, running = Kaji.StepFolds(tree.anims, elapsed)
        if not running then
            driver:SetScript('OnUpdate', nil)
        end
        if finished then
            for _, key in ipairs(finished) do
                tree.anims[key] = nil
            end
            tree:Render(true)
        else
            Relayout()
        end
    end

    ---@param key string
    ---@param expanded boolean
    local function PatchExpanded(key, expanded)
        if not tree.content then return end
        for _, section in ipairs(tree.content.sections) do
            if section.key == key then
                section.collapsed = not expanded
                return
            end
        end
        for _, data in ipairs(tree.leaves) do
            if data.key == key then
                data.expanded = expanded
                return
            end
        end
    end

    ---Opens or closes a group or section with the animation, the caller remembers the state
    ---@param key string
    ---@param expanded boolean
    function tree:ToggleExpanded(key, expanded)
        self.sd.onToggleExpanded(key, expanded)
        if self.search == '' then
            gui:StartFold(self.anims, key, expanded and 1 or 0)
            driver:SetScript('OnUpdate', StepAnimations)
        end
        PatchExpanded(key, expanded)
        self:Render(true)
    end

    -- Rename --

    renameBox = gui:CreateRenameBox(scrollChild)

    ---@param key string
    function tree:BeginRename(key)
        local row
        for _, r in ipairs(activeRows) do
            if r.data.key == key then
                row = r
            end
        end
        if not row then return end

        renameBox:Begin(row, row.title, row.data.text or '', function(text)
            if tree.sd.onRename then
                return tree.sd.onRename(key, text, row.data)
            end
        end)
    end

    -- Drag and drop --

    dragger = gui:CreateListDrag({
        owner = frame,
        scrollFrame = scrollFrame,
        scrollChild = scrollChild,
        scrollbar = scrollbar,
        iconSize = iconSize - 4,
        iconInset = 2,
        find = function(drag, cursorY)
            for _, row in ipairs(activeRows) do
                if row:IsVisible() and row:IsMouseOver() and not drag.moving[row.data.key] then
                    local position = 'into'
                    if not row.data.isGroup then
                        position = (row:GetTop() - cursorY) < row:GetHeight() / 2 and 'before' or 'after'
                    end
                    local fits = true
                    for _, key in ipairs(drag.keys) do
                        if tree.sd.canDrop and not tree.sd.canDrop(key == drag.key and drag.data or { key = key }, row.data, position) then
                            fits = false
                            break
                        end
                    end
                    if fits then
                        return row, row.data.key, position
                    end
                end
            end
        end,
        ---@param drag table
        ---@param row? KajiGUITreeRow
        mark = function(drag, row)
            for _, r in ipairs(activeRows) do
                r.dropFill:Hide()
            end
            if not row then return end

            if drag.position == 'into' then
                local accent = theme.accent
                row.dropFill:ClearAllPoints()
                row.dropFill:NCSetPoint('TOPLEFT', row.iconBorder, 'TOPRIGHT', 2, 0)
                row.dropFill:NCSetPoint('BOTTOMRIGHT', row, 'BOTTOMRIGHT', -1, 1)
                row.dropFill:SetColorTexture(accent[1], accent[2], accent[3], 0.2)
                row.dropFill:Show()
                return
            end
            dragger:ShowLine(row, drag.position, ROW_GAP, row.bg)
        end,
        ---@param row KajiGUITreeRow
        canOpen = function(row)
            return row.data.isGroup and not row.data.expanded and (row.data.childCount or 0) > 0
        end,
        ---@param row KajiGUITreeRow
        open = function(row) tree:ToggleExpanded(row.data.key, true) end,
        onDrop = function(drag) tree.sd.onMove(drag.keys, drag.target, drag.position) end,
        onChange = function()
            for _, row in ipairs(activeRows) do
                ApplyRowState(row)
            end
        end,
    })

    ---@param row KajiGUITreeRow
    function BeginDrag(row)
        renameBox:End(false)
        -- A row of a multi selection carries the whole selection
        local keys = { row.data.key }
        if tree.picked[row.data.key] then
            local picked = tree:GetPicked()
            if #picked > 1 then
                keys = picked
            end
        end
        local moving = {}
        for _, key in ipairs(keys) do
            moving[key] = true
        end
        dragger:Begin({ key = row.data.key, data = row.data, keys = keys, moving = moving }, row, {
            icon = row.data.icon or Core.QuestionMarkTexture,
            text = #keys > 1 and format(L['%d Displays'], #keys) or row.data.text or '',
        })
    end

    -- Column contract --

    ---@param sd table
    ---@return table leaves
    function tree:SetConfig(sd)
        if dragger.state then
            dragger:Stop()
        end
        -- Every tree page shares this column, so another page's search and picks stay behind
        if self.sd ~= sd then
            wipe(self.picked)
            wipe(self.anims)
            self.search = ''
            searchBox.editBox:ClearFocus()
            if searchBox.text ~= '' then
                searchBox.Clear()
            end
        end
        self.sd = sd

        for _, button in pairs(buttons) do
            button:Hide()
        end
        wipe(shownButtons)
        for _, def in ipairs(sd.actions or {}) do
            local button = buttons[def]
            if not button then
                button = gui:CreateButton(panel, '', {
                    width = fieldHeight,
                    height = fieldHeight,
                    image = def.icon,
                    imageSize = ACTION_ICON,
                    imageColor = theme.accent,
                    bgColor = theme.bgDark,
                    tooltip = def.text,
                    callback = def.onClick,
                })
                buttons[def] = button
            end
            button:Show()
            shownButtons[#shownButtons + 1] = button
        end
        AnchorTop(scrollbarVisible)

        -- The search restyles itself, the panel follows the theme on every page showing the column
        RestylePanel()
        self:Render()
        -- The column has no size yet on its first show
        After(0, UpdateScrollbar)
        return self.leaves
    end

    ---@return table leaves
    function tree:SetItems()
        self:Render()
        return self.leaves
    end

    ---@param key string
    ---@param expanded boolean
    function tree:SetExpanded(key, expanded)
        self.sd.onToggleExpanded(key, expanded)
        self:Render()
    end

    ---@param key string?
    ---@param animate? boolean Crossfade, for a click
    function tree:SetSelected(key, animate)
        -- Selected from outside, as a new or duplicated display, so the old multi selection goes
        if not (key and self.picked[key]) then
            wipe(self.picked)
            if key then
                self.picked[key] = true
            end
        end
        self.selected = key
        for _, row in ipairs(activeRows) do
            ApplyRowState(row, not animate)
        end
        if self.sd and self.sd.onSelectionChanged then
            self.sd.onSelectionChanged(key)
        end
    end

    ---@param key string
    ---@param keepPicked boolean? Leave the multi selection, when it only moves the shown display
    function tree:Select(key, keepPicked)
        if not keepPicked then
            wipe(self.picked)
            if self.rowKeys[key] then
                self.picked[key] = true
            end
        end
        self:SetSelected(key, true)
        -- A page without a general row deselects to nothing and its content has to follow
        if key == nil then
            onSelect(nil, nil)
            return
        end
        for _, data in ipairs(self.leaves) do
            if data.key == key then
                onSelect(key, data)
                return
            end
        end
    end

    function tree:GetSelected() return self.selected end

    ---Every selected display, top to bottom as drawn
    ---@return string[]
    function tree:GetPicked()
        local list, listed = {}, {}
        for _, key in ipairs(self.order) do
            if self.picked[key] then
                list[#list + 1] = key
                listed[key] = true
            end
        end
        -- Then those inside a collapsed group
        for key in pairs(self.picked) do
            if not listed[key] then
                list[#list + 1] = key
            end
        end
        return list
    end

    ---Ctrl click adds or removes one row, removing the shown display shows another picked one
    ---@param key string
    function tree:TogglePick(key)
        local picked = self.picked
        picked[self.selected] = true
        if not picked[key] then
            picked[key] = true
        else
            picked[key] = nil
            if key == self.selected then
                local nextKey = next(picked)
                if not nextKey then
                    self:Select(self.generalKey)
                    return
                end
                self:Select(nextKey, true)
                return
            end
        end
        for _, row in ipairs(activeRows) do
            ApplyRowState(row)
        end
        if self.sd.onPicksChanged then
            self.sd.onPicksChanged()
        end
    end

    ---Shift click picks everything drawn between the shown display and this row
    ---@param anchor string
    ---@param key string
    function tree:PickRange(anchor, key)
        local from, to
        for index, rowKey in ipairs(self.order) do
            if rowKey == anchor then
                from = index
            end
            if rowKey == key then
                to = index
            end
        end
        if not (from and to) then
            return self:TogglePick(key)
        end

        wipe(self.picked)
        for index = min(from, to), max(from, to) do
            self.picked[self.order[index]] = true
        end
        for _, row in ipairs(activeRows) do
            ApplyRowState(row)
        end
        if self.sd.onPicksChanged then
            self.sd.onPicksChanged()
        end
    end

    gui.RegisterCallback(tree, 'ThemeChanged', function()
        RestylePanel()
        -- Drawn again from the last content, so every row takes the new colors
        tree:Render(true)
    end)

    return tree
end

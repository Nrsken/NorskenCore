---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local Smooth = Core.Animations.Smooth

--[[
# MiniSidebar

A list column a content host puts beside its scroll region, with folding sections, captions,
renaming in place and drag and drop

## Example

local ms = gui:CreateMiniSidebar(parent, { onSelect = ShowItem })
ms:SetConfig({ items = { { key = 'general', text = L['General'] } } })
]]

local CreateFrame = CreateFrame
local floor = math.floor
local wipe = table.wipe
local ipairs = ipairs
local max = math.max
local min = math.min
local PI = math.pi
local type = type

local After = C_Timer.After

local DEFAULT_WIDTH = 192
-- Sizes and steps match the main sidebar's, so this list reads as a small copy of it
local ITEM_SPACING = 1
local TEXT_INSET = 8 -- Heads and rows outside any head, from the panel's edge
local ROW_STEP = 8 -- A head's rows step in to its text, so their bar sits under it
local STEPPED_TEXT = 12 -- Those rows' text from their bar
local CHEVRON_SIZE = 10
local GLYPH_SIZE = 10 -- An action row's +
local MARK_SIZE = 12
local HOVER_FADE = 0.15 -- As long as the rows' selection fade
local ICON_SIZE = 22
local DRAG_SOURCE_ALPHA = 0.35
local DROP_TINT_ALPHA = 0.15
local ICON_BORDER = { 0, 0, 0, 1 }
-- Above a head after rows, not between folded sections
local SECTION_GAP = 8

-- An item's crop and tint, back to the default zoomed icon when it names neither
---@param texture Texture
---@param data table
---@param theme KajiTheme
local function ApplyIconLook(texture, data, theme)
    local coords, tint = data.iconCoords, data.iconColor
    if coords then
        texture:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
    else
        texture:SetTexCoord(theme.iconCrop, 1 - theme.iconCrop, theme.iconCrop, 1 - theme.iconCrop)
    end
    if tint then
        texture:SetVertexColor(tint[1], tint[2], tint[3], tint[4] or 1)
    else
        texture:SetVertexColor(1, 1, 1, 1)
    end
end

---Creates a mini sidebar column. The caller anchors, shows and hides ms.frame
---@param parent Frame
---@param opts { onSelect: fun(key: string, item: table) }
---@return table ms
function InstanceMixin:CreateMiniSidebar(parent, opts)
    opts = opts or {}
    local gui = self
    local theme = self.theme
    local onSelect = opts.onSelect
    local pad = theme.paddingSmall

    local frame = CreateFrame('Frame', nil, parent)
    frame:NCSetWidth(DEFAULT_WIDTH)

    -- A panel as the module header's, inset as it is
    -- Flush right, where the page's card inset is the gap
    local panel = CreateFrame('Frame', nil, frame, 'BackdropTemplate')
    panel:NCSetPoint('TOPLEFT', frame, 'TOPLEFT', pad, -pad)
    panel:NCSetPoint('BOTTOMRIGHT', frame, 'BOTTOMRIGHT', 0, pad)
    local RestyleChrome = gui:CreatePanelChrome(panel)

    local scrollFrame = CreateFrame('ScrollFrame', nil, panel)
    scrollFrame:SetFrameLevel(panel:GetFrameLevel() + 5)
    scrollFrame:SetClipsChildren(true)
    -- Inside the panel's border, which the list would otherwise scroll over
    scrollFrame:NCSetPoint('TOPLEFT', panel, 'TOPLEFT', theme.borderSize, -theme.borderSize)
    scrollFrame:NCSetPoint('BOTTOMRIGHT', panel, 'BOTTOMRIGHT', -theme.borderSize, theme.borderSize)

    local scrollChild = CreateFrame('Frame', nil, scrollFrame)
    scrollChild:NCSetHeight(1)
    scrollChild:SetFrameLevel(scrollFrame:GetFrameLevel() + 1)
    scrollFrame:SetScrollChild(scrollChild)

    local scrollbar = gui:CreateScrollbar(scrollFrame, {
        width = theme.scrollbarWidth,
        thumbHeight = 40,
        -- Flush with the panel's edge, so the track's own border lies on the panel's
        padding = { top = 0, bottom = 0, right = 0 },
        scrollStep = 40,
    })

    local scrollbarVisible = false
    local function UpdateScrollChildWidth()
        local w = panel:GetWidth()
        if not w or w <= 0 then return end
        scrollChild:NCSetWidth(scrollbarVisible and (w - theme.scrollbarWidth - theme.borderSize) or (w - theme.borderSize * 2))
    end
    local function UpdateScrollbar()
        scrollbarVisible = scrollbar:UpdateVisibility(scrollChild:GetHeight(), scrollFrame:GetHeight())
        UpdateScrollChildWidth()
        -- A scroll child resized before its ScrollFrame has a rect isn't redrawn once it does
        scrollFrame:UpdateScrollChildRect()
    end
    scrollChild:HookScript('OnSizeChanged', UpdateScrollbar)
    scrollFrame:HookScript('OnSizeChanged', UpdateScrollbar)
    scrollFrame:HookScript('OnShow', function() UpdateScrollbar() end)
    panel:HookScript('OnSizeChanged', UpdateScrollChildWidth)

    local ms = {
        frame = frame,
        items = nil, -- The tree as given
        leaves = nil, -- Selectable entries only, flattened in display order
        expanded = {}, -- [headerKey] = true
        anims = {}, -- [headerKey] = { p, from, to, t, duration }, a section opening or closing
        selected = nil,
        renderItem = nil,
    }

    local itemPool, activeItems = {}, {}
    local headerPool, activeHeaders = {}, {}
    local labelPool = {}
    local containerPool = {}
    -- Blocks in order, { frame, height }, { frame, section, full } or { gap }
    local layout = {}

    local BeginDrag, renameBox, dragger -- Made with their features below

    -- An item's label is textSecondary at rest, lighter on hover and the accent when selected
    -- SetTextColor's alpha overrides FontString:SetAlpha, so the disabled dim rides on the color
    local function PaintLabel(item)
        local l, h = Kaji.RowSelectionProgress(item)
        local rest, ac = theme.textSecondary, theme.accent
        local r, g, b = gui:HoverColor(rest, h)
        local alpha = item.item and item.item.disabled and theme.disabledAlpha or 1
        item.label:SetTextColor(r + (ac[1] - r) * l, g + (ac[2] - g) * l, b + (ac[3] - b) * l, alpha)
    end

    ---@param instant? boolean snap instead of crossfading, for a row just rendered or reconfigured
    local function ApplyItemState(item, instant)
        local selected = item.key == ms.selected
        gui:SetRowSelection(item, selected and 1 or 0, item.hovered and not selected and 1 or 0, instant)
        if instant then
            PaintLabel(item)
        end
        item:SetAlpha(dragger.state and dragger.state.key == item.key and DRAG_SOURCE_ALPHA or 1)
    end

    local function CreateItem()
        ---@type KajiGUIMiniSidebarRow
        local item = CreateFrame('Button', nil, scrollChild)
        item:NCSetHeight(theme.navRowHeight)
        item:RegisterForClicks('LeftButtonUp', 'RightButtonUp')

        gui:CreateRowSelection(item)

        local glyph = item:CreateTexture(nil, 'ARTWORK')
        glyph:NCSetSize(GLYPH_SIZE, GLYPH_SIZE)
        glyph:NCSetPoint('LEFT', item, 'LEFT', TEXT_INSET, 0)
        glyph:NCDisablePixelSnap()
        glyph:SetTexture(theme.plusTexture)
        glyph:Hide()
        item.glyph = glyph

        local iconBorder = item:CreateTexture(nil, 'ARTWORK', nil, -1)
        iconBorder:NCSetSize(ICON_SIZE, ICON_SIZE)
        iconBorder:Hide()
        item.iconBorder = iconBorder

        local icon = item:CreateTexture(nil, 'ARTWORK')
        icon:NCSetSize(ICON_SIZE - 2, ICON_SIZE - 2)
        icon:NCSetPoint('CENTER', iconBorder, 'CENTER', 0, 0)
        icon:SetTexCoord(theme.iconCrop, 1 - theme.iconCrop, theme.iconCrop, 1 - theme.iconCrop)
        icon:Hide()
        item.icon = icon

        local mark = item:CreateTexture(nil, 'ARTWORK')
        mark:NCSetSize(MARK_SIZE, MARK_SIZE)
        mark:NCSetPoint('RIGHT', item, 'RIGHT', -theme.paddingMedium, 0)
        mark:NCDisablePixelSnap()
        mark:Hide()
        item.mark = mark

        local label = item:CreateFontString(nil, 'OVERLAY')
        label:SetJustifyH('LEFT')
        label:SetWordWrap(false)
        item.label = label

        item:SetScript('OnUpdate', function(self, elapsed)
            if gui:StepRowSelection(self, elapsed) then
                PaintLabel(self)
            end
        end)
        item:SetScript('OnEnter', function(self)
            self.hovered = true
            ApplyItemState(self)
        end)
        item:SetScript('OnLeave', function(self)
            self.hovered = nil
            ApplyItemState(self)
        end)
        item:SetScript('OnClick', function(self, button)
            if button == 'RightButton' then
                if ms.onContextMenu then
                    Core:SafeCall(ms.onContextMenu, self.key, self.item, self)
                end
                return
            end
            if self.item and self.item.action then
                Core:SafeCall(self.item.action)
            elseif self.key ~= ms.selected then
                ms:Select(self.key)
            end
        end)
        item:SetScript('OnDoubleClick', function(self, button)
            if button == 'LeftButton' and self.item and self.item.renamable and ms.onRename then
                ms:BeginRename(self.key)
            end
        end)
        item:RegisterForDrag('LeftButton')
        item:SetScript('OnDragStart', function(self)
            if self.item and self.item.draggable and ms.onMove then
                BeginDrag(self)
            end
        end)

        return item
    end

    -- A section's accent title whitens on hover as the main sidebar's headers, with no wash
    local function PaintHeader(header)
        local p = header.lit
        p = Smooth(p) -- The rows' selection eases the same way
        local rest, hot = theme.accent, theme.textPrimary
        local dim, lit = theme.textMuted, theme.textPrimary
        header.label:SetTextColor(rest[1] + (hot[1] - rest[1]) * p, rest[2] + (hot[2] - rest[2]) * p, rest[3] + (hot[3] - rest[3]) * p, 1)
        header.arrow:SetVertexColor(dim[1] + (lit[1] - dim[1]) * p, dim[2] + (lit[2] - dim[2]) * p, dim[3] + (lit[3] - dim[3]) * p, 1)
    end

    local function StepHeader(header, elapsed)
        local step = elapsed / HOVER_FADE
        header.lit = header.litTo > header.lit and min(header.lit + step, 1) or max(header.lit - step, 0)
        PaintHeader(header)
        if header.lit == header.litTo then
            header:SetScript('OnUpdate', nil)
        end
    end

    ---@param on boolean
    local function FadeHeader(header, on)
        header.litTo = on and 1 or 0
        header:SetScript('OnUpdate', StepHeader)
    end

    local function CreateHeader()
        ---@type KajiGUIMiniSidebarRow
        local header = CreateFrame('Button', nil, scrollChild)
        header:NCSetHeight(theme.navHeaderHeight)
        header:RegisterForClicks('LeftButtonUp', 'RightButtonUp')

        local dropBg = header:CreateTexture(nil, 'BACKGROUND', nil, 1)
        dropBg:SetAllPoints()
        dropBg:Hide()
        header.dropBg = dropBg

        local label = header:CreateFontString(nil, 'OVERLAY')
        label:SetJustifyH('LEFT')
        label:SetWordWrap(false)
        label:NCSetPoint('LEFT', header, 'LEFT', TEXT_INSET, 0)
        header.label = label

        -- The section's size reads on after its name
        local count = header:CreateFontString(nil, 'OVERLAY')
        count:NCSetPoint('BOTTOMLEFT', label, 'BOTTOMRIGHT', 6, 1)
        header.count = count

        local arrow = header:CreateTexture(nil, 'OVERLAY')
        arrow:NCSetSize(CHEVRON_SIZE, CHEVRON_SIZE)
        arrow:SetTexture(theme.stepperTexture)
        arrow:NCDisablePixelSnap()
        arrow:NCSetPoint('RIGHT', header, 'RIGHT', -TEXT_INSET, 0)
        header.arrow = arrow
        header.lit, header.litTo = 0, 0

        header:SetScript('OnEnter', function(self) FadeHeader(self, true) end)
        header:SetScript('OnLeave', function(self) FadeHeader(self, false) end)
        header:SetScript('OnClick', function(self, button)
            if button == 'RightButton' then
                if ms.onContextMenu then
                    Core:SafeCall(ms.onContextMenu, self.key, self.item, self)
                end
                return
            end
            ms:ToggleSection(self.key)
        end)

        return header
    end

    local function CreateLabel()
        local label = CreateFrame('Frame', nil, scrollChild)
        label:NCSetHeight(theme.navHeaderHeight)

        local text = label:CreateFontString(nil, 'OVERLAY')
        text:SetJustifyH('LEFT')
        text:SetWordWrap(false)
        text:NCSetPoint('LEFT', label, 'LEFT', TEXT_INSET, 0)
        label.text = text

        return label
    end

    -- A head's rows, clipped so a folding section slides
    local function CreateContainer()
        local c = CreateFrame('Frame', nil, scrollChild)
        c:SetClipsChildren(true)
        c:SetFrameLevel(scrollChild:GetFrameLevel() + 1)

        return c
    end

    -- Only SweepUnused hides rows, so a row that stays is never re-shown and never blinks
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

    local function ReleaseAll()
        for _, pool in ipairs({ itemPool, headerPool, labelPool, containerPool }) do
            for _, f in ipairs(pool) do
                f.inUse = false
            end
        end
        wipe(activeItems)
        wipe(activeHeaders)
        wipe(layout)
    end

    local function SweepUnused()
        for _, h in ipairs(headerPool) do
            if not h.inUse and h:IsShown() then
                h.key = nil
                h.item = nil
                h.lit, h.litTo = 0, 0
                h:SetScript('OnUpdate', nil)
                h.dropBg:Hide()
                h:Hide()
                h:ClearAllPoints()
            end
        end
        for _, it in ipairs(itemPool) do
            if not it.inUse and it:IsShown() then
                it.key = nil
                it.item = nil
                it.hovered = nil
                gui:SetRowSelection(it, 0, 0, true)
                it:Hide()
                it:ClearAllPoints()
            end
        end
        for _, pool in ipairs({ labelPool, containerPool }) do
            for _, f in ipairs(pool) do
                if not f.inUse and f:IsShown() then
                    f:Hide()
                    f:ClearAllPoints()
                end
            end
        end
    end

    ---@param host Frame the scroll child or a head's container
    ---@param yOffset? number a head's row's place in its container, Relayout places the rest
    local function ConfigureItem(item, data, host, yOffset)
        item:SetParent(host)
        item:SetFrameLevel(host:GetFrameLevel() + 2)
        item:ClearAllPoints()
        if yOffset then
            item:NCSetPoint('TOPLEFT', host, 'TOPLEFT', 0, -yOffset)
            item:NCSetPoint('TOPRIGHT', host, 'TOPRIGHT', 0, -yOffset)
        end
        item.key = data.key
        item.item = data
        local inset = yOffset and STEPPED_TEXT or TEXT_INSET

        gui:ApplyFont(item.label, 'normal')
        item.label:SetText(data.text or '')
        item.label:Show()
        item.label:ClearAllPoints()
        item.glyph:SetShown(data.action ~= nil)
        if data.action then
            local ac = theme.accent
            item.glyph:ClearAllPoints()
            item.glyph:NCSetPoint('LEFT', item, 'LEFT', inset, 0)
            item.glyph:SetVertexColor(ac[1], ac[2], ac[3], 1)
            item.iconBorder:Hide()
            item.icon:Hide()
            item.label:NCSetPoint('LEFT', item.glyph, 'RIGHT', 6, 0)
        elseif data.icon then
            local border = data.accent or ICON_BORDER
            item.iconBorder:SetColorTexture(border[1], border[2], border[3], 1)
            item.iconBorder:ClearAllPoints()
            item.iconBorder:NCSetPoint('LEFT', item, 'LEFT', inset, 0)
            item.iconBorder:Show()
            item.icon:SetTexture(data.icon)
            ApplyIconLook(item.icon, data, theme)
            item.icon:Show()
            item.label:NCSetPoint('LEFT', item.iconBorder, 'RIGHT', 6, 0)
        else
            item.iconBorder:Hide()
            item.icon:Hide()
            item.label:NCSetPoint('LEFT', item, 'LEFT', inset, 0)
        end
        local mark = data.mark
        item.mark:SetShown(mark ~= nil)
        if mark then
            local color = theme[mark.color]
            item.mark:SetTexture(mark.texture)
            item.mark:SetVertexColor(color[1], color[2], color[3], 1)
            item.label:NCSetPoint('RIGHT', item.mark, 'LEFT', -pad, 0)
        else
            item.label:NCSetPoint('RIGHT', item, 'RIGHT', -pad, 0)
        end

        item.icon:SetDesaturated(data.disabled == true)
        item.icon:SetAlpha(data.disabled and theme.disabledAlpha or 1)

        ApplyItemState(item, true)
        if ms.renderItem then
            Core:SafeCall(ms.renderItem, item, data, data.key == ms.selected)
        end
        activeItems[#activeItems + 1] = item
    end

    local function ConfigureLabel(label, data)
        gui:ApplyFont(label.text, 'medium')
        label.text:SetText(data.text or '')
        label.text:SetTextColor(theme.accent[1], theme.accent[2], theme.accent[3], 1)
    end

    local function ConfigureHeader(header, data)
        header.key = data.key
        header.item = data

        local muted = theme.textMuted
        gui:ApplyFont(header.count, 'normal')
        header.count:SetText(#(data.items or {}))
        header.count:SetTextColor(muted[1], muted[2], muted[3], 1)

        -- A long name stops short of the count and chevron instead of running under them
        gui:ApplyFont(header.label, 'medium')
        header.label:SetWidth(0)
        header.label:SetText(data.text or '')
        header.label:Show()
        local gaps = 6 * 2 + TEXT_INSET -- Before the count, before the chevron and the chevron's own inset
        local room = scrollChild:GetWidth() - TEXT_INSET - header.count:GetStringWidth() - CHEVRON_SIZE - gaps
        if room > 0 and header.label:GetStringWidth() > room then
            header.label:NCSetWidth(room)
        end
        PaintHeader(header)
        header.dropBg:SetColorTexture(theme.accent[1], theme.accent[2], theme.accent[3], DROP_TINT_ALPHA)
        local drag = dragger.state
        header.dropBg:SetShown(drag ~= nil and drag.target == data.key and drag.position == 'into')

        activeHeaders[#activeHeaders + 1] = header
    end

    ---@param key any
    ---@return number progress 0 closed .. 1 open
    local function SectionProgress(key)
        local anim = ms.anims[key]
        if anim then
            return anim.p
        end
        return ms.expanded[key] and 1 or 0
    end

    -- Flush with the panel's border so the selection bar sits on its edge
    -- A head's rows step in
    local function Place(block, y, x)
        block:ClearAllPoints()
        block:NCSetPoint('TOPLEFT', scrollChild, 'TOPLEFT', x or 0, -y)
        block:NCSetPoint('TOPRIGHT', scrollChild, 'TOPRIGHT', 0, -y)
    end

    local function AcquireGroup()
        return Acquire(containerPool, CreateContainer)
    end

    -- Cheap, so an animating section calls it every frame
    local function Relayout()
        local y = pad
        for _, block in ipairs(layout) do
            if block.gap then
                -- A gap under a section opens and closes with it
                y = y + floor(block.gap * (block.after and SectionProgress(block.after) or 1) + 0.5)
            elseif block.full then
                -- A caption's rows never fold, a section's follow its animation
                local height = floor(block.full * (block.section and SectionProgress(block.section) or 1) + 0.5)
                Place(block.frame, y, ROW_STEP)
                block.frame:NCSetHeight(max(height, 1))
                block.frame:SetShown(height > 0)
                y = y + height
            else
                Place(block.frame, y)
                if block.frame.arrow then
                    block.frame.arrow:SetRotation((1 - SectionProgress(block.frame.key)) * PI / 2)
                end
                y = y + block.height
            end
        end
        scrollChild:NCSetHeight(y + pad)
        UpdateScrollbar()
    end

    -- Walks the tree, rendering it and collecting the selectable leaves in display order
    local function RenderList()
        renameBox:End(false)
        ReleaseAll()
        local leaves = {}

        -- Buttons are the first rows and keyed ones lead the leaves
        -- So a default or remembered key can land on them
        for _, def in ipairs(ms.buttons or {}) do
            local data = def
            if def.key == nil then
                data = { key = def, text = def.text, action = def.onClick or function() end }
            else
                leaves[#leaves + 1] = def
            end
            local item = Acquire(itemPool, CreateItem)
            ConfigureItem(item, data, scrollChild)
            layout[#layout + 1] = { frame = item, height = theme.navRowHeight + ITEM_SPACING }
        end

        -- Plain rows get the full gap above the next head, a section's rows one folding with them
        local afterRows = ms.buttons ~= nil and ms.buttons[1] ~= nil
        local afterSection
        local captionGroup -- The rows after a caption, stepped in until the next head
        for _, data in ipairs(ms.items or {}) do
            if data.type == 'header' or data.type == 'label' then
                if afterRows then
                    layout[#layout + 1] = { gap = SECTION_GAP }
                elseif afterSection then
                    layout[#layout + 1] = { gap = SECTION_GAP, after = afterSection }
                end
                afterRows = false
                afterSection = data.type == 'header' and data.items and data.items[1] and data.key or nil
                captionGroup = nil
            elseif not data.hidden then
                afterRows, afterSection = true, nil
            end

            -- Opened from elsewhere, so it can be selected but has no row
            if data.hidden then
                leaves[#leaves + 1] = data
            elseif data.type == 'header' then
                local header = Acquire(headerPool, CreateHeader)
                ConfigureHeader(header, data)
                layout[#layout + 1] = { frame = header, height = theme.navHeaderHeight + ITEM_SPACING }

                -- A closing section keeps its rows until the animation has closed over them
                local open = ms.expanded[data.key] or ms.anims[data.key]
                local container = open and AcquireGroup()
                local y = 0
                local children = data.items or {}
                for _, child in ipairs(children) do
                    -- Still selectable while closed, so restoring a remembered item finds it
                    leaves[#leaves + 1] = child
                    if container then
                        ConfigureItem(Acquire(itemPool, CreateItem), child, container, y)
                        y = y + theme.navRowHeight + ITEM_SPACING
                    end
                end
                if container then
                    layout[#layout + 1] = { frame = container, section = data.key, full = y }
                end
            elseif data.type == 'label' then
                local label = Acquire(labelPool, CreateLabel)
                ConfigureLabel(label, data)
                layout[#layout + 1] = { frame = label, height = theme.navHeaderHeight + ITEM_SPACING }
                captionGroup = { frame = AcquireGroup(), full = 0 }
                layout[#layout + 1] = captionGroup
            elseif captionGroup then
                ConfigureItem(Acquire(itemPool, CreateItem), data, captionGroup.frame, captionGroup.full)
                captionGroup.full = captionGroup.full + theme.navRowHeight + ITEM_SPACING
                leaves[#leaves + 1] = data
            else
                local item = Acquire(itemPool, CreateItem)
                ConfigureItem(item, data, scrollChild)
                layout[#layout + 1] = { frame = item, height = theme.navRowHeight + ITEM_SPACING }
                leaves[#leaves + 1] = data
            end
        end

        ms.leaves = leaves
        Relayout()
        SweepUnused()
    end

    ---Re-render in place, keeping the current items and expansion state
    function ms:Render()
        RenderList()
        for _, it in ipairs(activeItems) do
            ApplyItemState(it, true)
        end
    end

    -- Section animation --

    -- Expanding eases out and collapsing eases in, a finished section renders again once
    local driver = CreateFrame('Frame', nil, frame)
    local function StepAnimations(_, elapsed)
        local finished, running = Kaji.StepFolds(ms.anims, elapsed)
        if not running then
            driver:SetScript('OnUpdate', nil)
        end
        if finished then
            for _, key in ipairs(finished) do
                ms.anims[key] = nil
            end
            ms:Render()
        else
            Relayout()
        end
    end

    ---Opens or closes a section with the animation and tells the caller so it can remember it
    ---@param key any
    function ms:ToggleSection(key)
        local expanding = not self.expanded[key]
        -- False and not nil, as nil is unseen and SetItems would seed it from defaultExpanded
        self.expanded[key] = expanding

        gui:StartFold(self.anims, key, expanding and 1 or 0)
        self:Render()
        driver:SetScript('OnUpdate', StepAnimations)

        if self.onToggle then
            Core:SafeCall(self.onToggle, key, expanding)
        end
    end

    -- Rename in place --

    renameBox = gui:CreateRenameBox(scrollChild)

    ---Swaps the label of an item or section header for an edit box holding its name
    ---@param key any
    function ms:BeginRename(key)
        if not self.onRename then return end

        local row
        for _, list in ipairs({ activeItems, activeHeaders }) do
            for _, f in ipairs(list) do
                if f.key == key then
                    row = f
                end
            end
        end
        if not row then return end

        -- A render may hand the row to another item meanwhile
        renameBox:Begin(row, row.label, row.item and row.item.text or '', function(text)
            return ms.onRename(key, text, row.item)
        end, function()
            if row.key == key then
                row.label:Show()
            end
        end)
    end

    -- Drag and drop --

    dragger = gui:CreateListDrag({
        owner = frame,
        scrollFrame = scrollFrame,
        scrollChild = scrollChild,
        scrollbar = scrollbar,
        iconSize = ICON_SIZE - 2,
        iconInset = 7,
        find = function(drag, cursorY)
            local function Allowed(row, position)
                if row.key == drag.key then return false end
                if not ms.canDrop then return true end
                return select(2, Core:SafeCall(ms.canDrop, drag.item, row.item, position)) == true
            end

            for _, header in ipairs(activeHeaders) do
                if header:IsVisible() and header:IsMouseOver() and Allowed(header, 'into') then
                    return header, header.key, 'into'
                end
            end
            for _, row in ipairs(activeItems) do
                if row:IsVisible() and row:IsMouseOver() then
                    local position = (row:GetTop() - cursorY) < row:GetHeight() / 2 and 'before' or 'after'
                    if Allowed(row, position) then
                        return row, row.key, position
                    end
                end
            end
        end,
        ---@param drag table
        ---@param row? KajiGUIMiniSidebarRow
        mark = function(drag, row)
            for _, h in ipairs(activeHeaders) do
                h.dropBg:SetShown(row ~= nil and drag.position == 'into' and h.key == drag.target)
            end
            if row and drag.position ~= 'into' then
                dragger:ShowLine(row, drag.position, ITEM_SPACING)
            end
        end,
        ---@param row KajiGUIMiniSidebarRow
        canOpen = function(row) return not ms.expanded[row.key] end,
        ---@param row KajiGUIMiniSidebarRow
        open = function(row) ms:ToggleSection(row.key) end,
        onDrop = function(drag) ms.onMove(drag.key, drag.target, drag.position) end,
        onChange = function()
            for _, it in ipairs(activeItems) do
                ApplyItemState(it)
            end
        end,
    })

    ---@param row KajiGUIMiniSidebarRow the item a drag started on
    function BeginDrag(row)
        renameBox:End(false)
        local data = row.item
        dragger:Begin({ key = row.key, item = data }, row, {
            icon = data.icon,
            text = data.text or '',
            look = function(icon) ApplyIconLook(icon, data, theme) end,
        })
    end

    -- Seeds expansion for any section seen for the first time, so a header's defaultExpanded is
    -- honoured once and the user's own collapsing survives a re-render
    local function SeedExpansion(items)
        for _, data in ipairs(items or {}) do
            if data.type == 'header' and ms.expanded[data.key] == nil then
                ms.expanded[data.key] = data.defaultExpanded ~= false
            end
        end
    end

    ---Applies a sidebar descriptor and renders the list
    ---Returns the selectable leaves in display order, so a caller picks by key without the tree
    ---@param sd KajiGUIMiniSidebarConfig
    ---@return table leaves
    function ms:SetConfig(sd)
        if dragger.state then
            dragger:Stop()
        end
        -- Section keys repeat between pages, so each page's descriptor keeps its own open state
        if self._sd ~= sd then
            self._sd = sd
            sd._expanded = sd._expanded or {}
            self.expanded = sd._expanded
            wipe(self.anims)
        end
        frame:NCSetWidth(sd.width or DEFAULT_WIDTH)
        self.renderItem = sd.renderItem
        self.onContextMenu = sd.onContextMenu
        self.onToggle = sd.onToggle
        self.onRename = sd.onRename
        self.onMove = sd.onMove
        self.canDrop = sd.canDrop
        self.buttons = sd.buttons
        self.items = type(sd.items) == 'function' and sd.items() or sd.items
        SeedExpansion(self.items)
        RenderList()
        -- On first show this runs before layout has sized the column
        After(0, UpdateScrollbar)
        return self.leaves
    end

    ---@param items table[]
    ---@return table leaves
    function ms:SetItems(items)
        self.items = items
        SeedExpansion(items)
        RenderList()
        return self.leaves
    end

    ---Opens or closes a section from outside, to reveal a child just added
    ---@param key any
    ---@param expanded boolean
    function ms:SetExpanded(key, expanded)
        if (self.expanded[key] == true) == expanded then return end
        self:ToggleSection(key)
    end

    ---Marks an item selected visually without firing onSelect
    ---@param key any
    ---@param animate? boolean crossfade, for a click; a page opening on its remembered item snaps
    function ms:SetSelected(key, animate)
        self.selected = key
        for _, it in ipairs(activeItems) do
            ApplyItemState(it, not animate)
        end
    end

    ---Selects an item and fires onSelect
    ---@param key any
    function ms:Select(key)
        self:SetSelected(key, true)
        if onSelect then
            for _, data in ipairs(self.leaves or {}) do
                if data.key == key then
                    Core:SafeCall(onSelect, key, data)
                    return
                end
            end
        end
    end

    function ms:GetSelected() return self.selected end

    gui.RegisterCallback(ms, 'ThemeChanged', function()
        RestyleChrome()
        -- Through :Render, so selection coloring is reapplied to the freshly configured rows
        ms:Render()
    end)

    return ms
end

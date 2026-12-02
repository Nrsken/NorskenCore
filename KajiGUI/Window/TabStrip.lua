---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local pixel = Core.Pixel

--[[
# TabStrip

A row of tabs that wraps onto more rows when they don't fit, for a page split into tabs

## Example

local strip = gui:CreateTabStrip(parent, { onSelect = ShowTab, rightReserve = 16 })
strip:SetTabs({ { id = 'general', text = L['General'], disabled = false } })
]]

local CreateFrame = CreateFrame
local PlaySound = PlaySound
local wipe = table.wipe
local ipairs = ipairs
local max = math.max
local min = math.min
local Mixin = Mixin

local After = C_Timer.After

local SOUNDKIT = SOUNDKIT

local TAB_HPAD = 14
local SLASH = 8 -- The 45° divider between tabs, as tall as it is wide

-- Scratch tables reused across a single Layout pass
local widths, rowwidths, rowends = {}, {}, {}

-- Tab --

---@class KajiTabMixin
local TabMixin = {}

-- SetTextColor's alpha overrides FontString:SetAlpha, so the disabled dim rides on the color
function TabMixin:PaintLabel()
    local theme = self.gui.theme
    local l, h = Kaji.RowSelectionProgress(self)
    local ac = theme.accent
    local r, g, b = self.gui:HoverColor(theme.textSecondary, h)
    self.label:SetTextColor(r + (ac[1] - r) * l, g + (ac[2] - g) * l, b + (ac[3] - b) * l,
        self.disabled and theme.disabledAlpha or 1)
end

---Aims the line at selected and hovered, snapping for a tab just set up or restyled
---@param instant? boolean
function TabMixin:ApplyState(instant)
    local selected = self.selected and not self.disabled
    self.gui:SetRowSelection(self, selected and 1 or 0, self.hovered and not selected and 1 or 0, instant)
    if instant then
        self:PaintLabel()
    end
end

---A tab with its label centered and its stretch of the bottom line lit when selected
---The owner sets selected, disabled and its OnClick
---@param parent Frame
---@param height number
---@return KajiTab
function InstanceMixin:CreateTab(parent, height)
    ---@type KajiTab
    local tab = Mixin(CreateFrame('Button', nil, parent), TabMixin)
    tab.gui = self
    tab:NCSetHeight(height)
    self:CreateRowSelection(tab, 'bottom', true)

    local label = tab:CreateFontString(nil, 'OVERLAY')
    self:ApplyFont(label, 'normal') -- SetText errors on a FontString with no font yet
    label:NCSetPoint('CENTER', tab, 'CENTER', 0, 0)
    label:SetJustifyH('CENTER')
    label:SetWordWrap(false)
    tab.label = label

    tab:SetScript('OnUpdate', function(self, elapsed)
        if self.gui:StepRowSelection(self, elapsed) then
            self:PaintLabel()
        end
    end)
    tab:SetScript('OnEnter', function(self)
        self.hovered = true
        self:ApplyState()
    end)
    tab:SetScript('OnLeave', function(self)
        self.hovered = nil
        self:ApplyState()
    end)
    return tab
end

-- Strip --

-- Creates a tab strip that wraps to multiple rows when the tabs overflow the content width
---@param parent Frame the strip pins to the top of this frame; its height grows with the row count
---@param opts { onSelect: fun(tabId: any), rightReserve?: number }
---@return table strip
function InstanceMixin:CreateTabStrip(parent, opts)
    local gui = self
    local theme = gui.theme
    local onSelect = opts.onSelect
    -- Space kept clear on the right (the scroll region's scrollbar). Reserved unconditionally so
    -- the tabs don't jump when switching between tabs that scroll and tabs that don't
    local rightReserve = opts.rightReserve or 0
    local MARGIN = theme.paddingSmall -- Around the panel, as around the module header and the cards
    local EDGE = theme.borderSize
    local ROW_HEIGHT = theme.barControlHeight

    local frame = CreateFrame('Frame', nil, parent)
    frame:NCSetPoint('TOPLEFT', parent, 'TOPLEFT', 0, 0)
    frame:NCSetHeight(MARGIN + EDGE * 2 + ROW_HEIGHT)

    -- One panel for the whole strip, as the module header has, with the tabs as text on it
    local panel = CreateFrame('Frame', nil, frame, 'BackdropTemplate')
    panel:NCSetPoint('TOPLEFT', frame, 'TOPLEFT', MARGIN, -MARGIN)
    panel:NCSetPoint('BOTTOMRIGHT', frame, 'BOTTOMRIGHT', -MARGIN - rightReserve, 0)
    gui:SetBackdrop(panel, { bg = 'bgMedium', border = 'border', edgeSize = 'borderSize' })
    local cornerTicks = gui:CreateCornerTicks(panel, panel)

    -- Sized from the parent, never measured, as a frame moved this tick reports its old rect
    -- Rows laid out against the width before the sidebar and spilled past the right edge
    local leftInset, topInset, stripWidth = 0, 0, 0
    local function ApplyWidth()
        stripWidth = max(0, (parent:GetWidth() or 0) - leftInset)
        frame:NCSetWidth(stripWidth)
    end
    ApplyWidth()

    -- Moves the strip right of a full height mini sidebar and under the host's header
    -- 0 puts either back
    local function SetLeftInset(inset)
        leftInset = inset
        frame:ClearAllPoints()
        frame:NCSetPoint('TOPLEFT', parent, 'TOPLEFT', inset, -topInset)
        ApplyWidth()
    end

    local strip = { frame = frame, selected = nil }
    local pool, active = {}, {}
    local slashes = {}
    local currentRows = 0 -- Forces the first layout to size the strip

    ---Re-anchors the strip beside a mini sidebar (or back to the full width) and reflows
    ---@param inset number
    function strip:SetLeftInset(inset)
        if inset == leftInset then return end
        SetLeftInset(inset)
        self:Layout()
    end

    ---Moves the strip down to sit below the host's header
    ---@param top number
    function strip:SetTopInset(top)
        if top == topInset then return end
        topInset = top
        SetLeftInset(leftInset)
    end

    -- Label widths change only with text or font, so they're measured then and not per resize
    -- A cold font measured mid-drag would resize tabs under the cursor
    local function MeasureTabs()
        for _, tab in ipairs(active) do
            tab.naturalWidth = tab.label:GetStringWidth() + TAB_HPAD * 2
        end
    end

    ---@param instant? boolean
    local function ApplyTabState(tab, instant)
        tab.selected = tab.value == strip.selected
        tab:ApplyState(instant)
    end

    local function CreateTab()
        -- The header's role tabs, on its own panel so the two rows differ
        local tab = gui:CreateTab(panel, ROW_HEIGHT)
        tab:RegisterForClicks('LeftButtonUp')
        tab:SetScript('OnClick', function(self)
            if self.disabled or self.value == strip.selected then return end
            PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
            strip:Select(self.value, true)
        end)

        return tab
    end

    local function AcquireTab()
        for _, t in ipairs(pool) do
            if not t.inUse then
                t.inUse = true
                t:Show()
                return t
            end
        end
        local t = CreateTab()
        t.inUse = true
        pool[#pool + 1] = t
        return t
    end

    local function ReleaseAll()
        for _, t in ipairs(pool) do
            t.inUse = false
            t.disabled = nil
            t.value = nil
            t.hovered = nil
            gui:SetRowSelection(t, 0, 0, true)
            t:Hide()
            t:ClearAllPoints()
        end
        wipe(active)
    end

    -- The 45° recipe of the module header's dive, one pixel thick with ends on the grid
    local function PlaceSlash(index, x, rowTop)
        local slash = slashes[index]
        if not slash then
            slash = panel:CreateLine(nil, 'ARTWORK')
            slashes[index] = slash
        end
        local c = theme.widgetBorder
        local size = pixel.ToPixelGrid(SLASH)
        local left = pixel.ToPixelGrid(x - size / 2)
        local top = pixel.ToPixelGrid(rowTop + (ROW_HEIGHT - size) / 2)
        slash:SetColorTexture(c[1], c[2], c[3], 1)
        slash:NCSetDiagonal(panel, left, -top - size, left + size, -top)
        slash:Show()
    end

    -- Greedy line-wrap into justified rows. Runs on tab change and on width change
    function strip:Layout()
        local width = stripWidth - MARGIN * 2 - rightReserve - EDGE * 2
        if width <= 0 or #active == 0 then return end

        wipe(widths)
        wipe(rowwidths)
        wipe(rowends)
        for i, tab in ipairs(active) do
            widths[i] = min(tab.naturalWidth, width)
        end

        -- Pass 1 packs tabs into rows, a new row when the next tab won't fit
        local numrows, used = 1, 0
        for i = 1, #active do
            if used ~= 0 and used + widths[i] > width then
                rowwidths[numrows] = used
                rowends[numrows] = i - 1
                numrows = numrows + 1
                used = widths[i]
            else
                used = used + widths[i]
            end
        end
        rowwidths[numrows] = used
        rowends[numrows] = #active

        -- No lone tab on the last row, one is pulled down from the row above
        -- When that row has tabs to spare and the last has room, as AceGUI fixed it
        if numrows > 1 and (rowends[numrows] - rowends[numrows - 1]) == 1 then
            local prevCount = rowends[numrows - 1] - (rowends[numrows - 2] or 0)
            local moved = widths[rowends[numrows - 1]]
            if prevCount > 2 and (rowwidths[numrows] + moved) <= width then
                rowends[numrows - 1] = rowends[numrows - 1] - 1
                rowwidths[numrows] = rowwidths[numrows] + moved
                rowwidths[numrows - 1] = rowwidths[numrows - 1] - moved
            end
        end

        -- Pass 2 stacks rows top down, each row's tabs stretched to fill it with slashes between
        -- Placed off the panel at an unrounded running sum, as chained rects stack rounding
        local starttab, slashCount = 1, 0
        for row, endtab in ipairs(rowends) do
            -- Every row is justified to the full width, however few tabs it holds
            local extra = max(0, (width - rowwidths[row]) / (endtab - starttab + 1))
            -- A row that can't fit (an oversized tab, a width change mid-layout) shrinks its tabs
            local shrink = rowwidths[row] > width and max(0.1, width / rowwidths[row]) or 1
            local y = EDGE + (row - 1) * ROW_HEIGHT
            local x = EDGE
            for i = starttab, endtab do
                if i > starttab then
                    slashCount = slashCount + 1
                    PlaceSlash(slashCount, x, y)
                end
                local tab = active[i]
                local tabWidth = widths[i] * shrink + extra
                tab:ClearAllPoints()
                tab:NCSetPoint('TOPLEFT', panel, 'TOPLEFT', x, -y)
                tab:NCSetWidth(tabWidth)
                x = x + tabWidth
            end
            starttab = endtab + 1
        end
        for i = slashCount + 1, #slashes do
            slashes[i]:Hide()
        end

        -- Height drives the scroll region below, so it changes only with the rows
        -- Resizing the strip every tick reflows the whole page behind it
        if numrows ~= currentRows then
            currentRows = numrows
            frame:NCSetHeight(MARGIN + EDGE * 2 + numrows * ROW_HEIGHT)
        end
    end

    ---@param tabs table[] { {id, text, disabled?}, ... }
    function strip:SetTabs(tabs)
        ReleaseAll()
        for i, t in ipairs(tabs) do
            local tab = AcquireTab()
            tab.value = t.id
            tab.disabled = t.disabled or false
            tab:EnableMouse(not tab.disabled)
            tab.label:Show()
            gui:ApplyFont(tab.label, 'normal')
            tab.label:SetText(t.text or '')
            active[i] = tab
        end
        MeasureTabs()
        self:Layout()
        -- Measured again once fonts settle, as a label measured before its font loads reads short
        -- AceGUI does the same with a one-shot OnUpdate
        After(0, function()
            MeasureTabs()
            strip:Layout()
        end)
        for _, tab in ipairs(active) do
            ApplyTabState(tab, true)
        end
    end

    ---Selects a tab and fires onSelect
    ---@param value any
    ---@param animate? boolean crossfade, for a click; a page opening on its remembered tab snaps
    function strip:Select(value, animate)
        self.selected = value
        for _, tab in ipairs(active) do
            ApplyTabState(tab, not animate)
        end
        if onSelect then
            Core:SafeCall(onSelect, value)
        end
    end

    -- Tracks the host, not the strip, whose own size changes are ours
    parent:HookScript('OnSizeChanged', function()
        ApplyWidth()
        strip:Layout()
    end)

    local function Restyle()
        Kaji.RefreshBackdrop(panel)
        gui:PaintCornerTicks(cornerTicks)
        for _, tab in ipairs(active) do
            gui:ApplyFont(tab.label, 'normal')
            ApplyTabState(tab, true)
        end
        MeasureTabs()
        strip:Layout()
    end
    Restyle()
    gui.RegisterCallback(strip, 'ThemeChanged', Restyle)

    return strip
end

---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local pixel = Core.Pixel

--[[
# PageHeader

A content host's header, a title with tabs, a switch and a row of actions, one per window

## Example

local header = gui:CreatePageHeader(host.frame, { onTabSelect = SelectTab })
header:SetTitle('Unit Frames')
header:SetTabs({ { value = false, text = 'All Roles' } }, false)
host:SetHeader(header.frame, header:Render())
]]

local CreateFrame = CreateFrame
local format = string.format
local floor = math.floor
local sqrt = math.sqrt
local ipairs = ipairs
local max = math.max

local After = C_Timer.After

local TITLE_SIZE = 22
local TAB_PAD = 12 -- Either side of a tab's label
-- The cross the + is cut from, smaller than the close button's so it sits back
local CROSS = 17
-- Turned 45° the close button's arms span 1/√2 of it, so the + crops to that
local CROSS_CROP = (1 - 1 / sqrt(2)) / 2
local ACTION_GAP = 2 -- Between the action row and the title
local GHOST_SIZE = 72
local GHOST_ALPHA = 0.04
local GHOST_BLEED = 14 -- How far the number runs off the right edge
local TICK_STEP = 6
local TICK_MINOR, TICK_MAJOR = 2, 4 -- Every fifth tick is major
local HALFTONE_WIDTH = 1024 -- Texels, one per physical pixel
local HALFTONE_ROWS = 128 -- The dots repeat every 128 texels
local SEPARATOR = ' · '

---Creates the header, the caller hands header.frame and :Render()'s height to host:SetHeader
---@param parent Frame the host's frame
---@param opts? { onTabSelect?: fun(value: any), onTabMenu?: fun(value: any) }
---@return KajiGUIPageHeader
function InstanceMixin:CreatePageHeader(parent, opts)
    opts = opts or {}
    local gui = self
    local theme = self.theme
    -- Around the panel as around the cards, the page below brings its own
    local MARGIN = theme.paddingSmall
    local INSET = theme.paddingMedium -- Where the card titles below start
    local TOP = theme.paddingMedium + theme.paddingSmall
    local LINE_GAP = theme.paddingSmall -- Between the title and the row under it
    local BOTTOM = theme.paddingMedium
    local UNDER_GAP = theme.paddingSmall -- Between the title and its underline
    local TAB_HEIGHT = theme.barControlHeight
    -- A hairline, so only the selected tab's bar reads as the accent
    local PATH = theme.borderSize

    ---@class KajiGUIPageHeader
    local header = {}

    local frame = CreateFrame('Frame', nil, parent)
    frame:Hide()
    header.frame = frame

    local panel = CreateFrame('Frame', nil, frame, 'BackdropTemplate')
    panel:NCSetPoint('TOPLEFT', frame, 'TOPLEFT', MARGIN, -MARGIN)
    panel:NCSetPoint('BOTTOMRIGHT', frame, 'BOTTOMRIGHT', -MARGIN, 0)
    gui:SetBackdrop(panel, { bg = 'bgMedium', border = 'border', edgeSize = 'borderSize' })

    -- Dressing --

    -- The dot field right of the slash and above the track, thickening toward the right end
    local halftone = panel:CreateTexture(nil, 'BACKGROUND', nil, 3)
    halftone:SetTexture(theme.headerHalftoneTexture, 'CLAMP', 'REPEAT')
    halftone:NCDisablePixelSnap()

    -- Cuts the field along the slash, past the slash's box it stays whole
    local cut = panel:CreateMaskTexture()
    cut:SetTexture(theme.diagonalMask, 'CLAMPTOWHITE', 'CLAMPTOWHITE')
    cut:NCDisablePixelSnap()
    halftone:AddMaskTexture(cut)

    -- Set by Render, down and across from the panel's top left
    local fieldLeft, fieldBottom = 0, 0

    -- One texel per physical pixel, right end on the panel's, so the dots stay crisp
    local function LayoutField()
        local step = pixel.GetStep(panel)
        local w = (panel:GetWidth() - fieldLeft - theme.borderSize) / step
        local h = (fieldBottom - theme.borderSize) / step
        if w <= 0 or h <= 0 then return end
        halftone:SetTexCoord(max(0, 1 - w / HALFTONE_WIDTH), 1, 0, h / HALFTONE_ROWS)
    end

    -- The ruler under the track, from the slash's foot to the right end
    local ticks = {}
    local rulerLeft, rulerTop = 0, 0 -- Set by Render, as the field's

    local function LayoutRuler()
        -- The panel can resize before Render placed the track, ticks would sit on the top edge
        if rulerTop == 0 then return end
        local right = panel:GetWidth() - INSET
        local count = right > rulerLeft and floor((right - rulerLeft) / TICK_STEP) + 1 or 0
        local c = theme.widgetBorder
        for i = 1, max(count, #ticks) do
            local tick = ticks[i]
            if i > count then
                tick:Hide()
            else
                if not tick then
                    tick = panel:CreateTexture(nil, 'ARTWORK')
                    tick:NCDisablePixelSnap()
                    ticks[i] = tick
                end
                tick:SetColorTexture(c[1], c[2], c[3], 1)
                tick:NCSetSize(PATH, (i - 1) % 5 == 0 and TICK_MAJOR or TICK_MINOR)
                tick:ClearAllPoints()
                tick:NCSetPoint('TOPLEFT', panel, 'TOPLEFT', rulerLeft + (i - 1) * TICK_STEP, -rulerTop)
                tick:Show()
            end
        end
    end

    panel:SetScript('OnSizeChanged', function()
        LayoutField()
        LayoutRuler()
    end)

    local corners = gui:CreateCornerTicks(panel, panel)

    -- The faint index running off the right edge behind the dots and tabs
    -- A frame deeper than the clipping one, since that clips its children
    local ghostClip = CreateFrame('Frame', nil, panel)
    ghostClip:NCSetInside(panel, 0, 0)
    ghostClip:SetClipsChildren(true)

    local ghostHolder = CreateFrame('Frame', nil, ghostClip)
    ghostHolder:NCSetInside(ghostClip, 0, 0)

    local ghost = ghostHolder:CreateFontString(nil, 'BACKGROUND')
    gui:ApplyFont(ghost, GHOST_SIZE)
    ghost:NCSetPoint('RIGHT', panel, 'RIGHT', GHOST_BLEED, 0)

    -- Grows right from a fixed edge, the first letter shifted per title
    local title = panel:CreateFontString(nil, 'OVERLAY')
    title:SetJustifyH('LEFT')
    title:SetWordWrap(false)
    gui:ApplyFont(title, TITLE_SIZE)

    -- The underline out from the title, down the slash, then along under the tabs
    local underline = panel:CreateTexture(nil, 'ARTWORK')
    underline:NCSetHeight(PATH)
    underline:NCDisablePixelSnap()

    local dive = panel:CreateLine(nil, 'ARTWORK')

    local track = panel:CreateTexture(nil, 'ARTWORK')
    track:NCSetHeight(PATH)
    track:NCDisablePixelSnap()

    -- State --

    local titleText = ''
    local index ---@type number?
    local actionDefs = {}
    local switchDef ---@type table?
    local noteText ---@type string?
    local tabDefs, selectedTab = {}, nil
    local addDef ---@type table?
    local dimmed = false

    -- Actions --

    -- Small words above the title, muted at rest and the accent while what they toggle is on
    -- Color only, so the tabs keep the header's one lit line
    local actionRow = CreateFrame('Frame', nil, panel)
    local actions, separators = {}, {}
    -- Inside an action's click, whose state changes always fade
    local clicking = false

    ---@param button Button
    local function PaintAction(button)
        local def = button.def
        if not def then return end
        local l, h = Kaji.RowSelectionProgress(button)
        local rest, ac = theme.textMuted, theme.accent
        local r, g, b = gui:HoverColor(rest, h)
        local off = dimmed and not def.keepLive or def.isDisabled and def.isDisabled()
        button.label:SetTextColor(r + (ac[1] - r) * l, g + (ac[2] - g) * l, b + (ac[3] - b) * l, off and theme.disabledAlpha or 1)
        button:EnableMouse(not off)
    end

    -- Aims an action's line at its state
    ---@param instant? boolean Snap, for state that changed with the page and not by a click
    local function ApplyAction(button, instant)
        local def = button.def
        if not def then return end
        local lit = def.isActive and def.isActive() and true or false
        local snap = instant and not clicking
        gui:SetRowSelection(button, lit and 1 or 0, button.hovered and not lit and 1 or 0, snap)
        if snap then
            PaintAction(button)
        end
    end

    local function CreateAction()
        local button = CreateFrame('Button', nil, actionRow)
        button._tooltipAnchor = 'above'
        button.label = button:CreateFontString(nil, 'OVERLAY')
        button.label:SetJustifyH('LEFT')
        gui:ApplyFont(button.label, 'small')
        button.label:NCSetPoint('LEFT', button, 'LEFT', 0, 0)
        -- The selection's fade drives the label alone, no line
        gui:CreateRowSelection(button, 'bottom', 'none')
        button:SetScript('OnUpdate', function(self, elapsed)
            if gui:StepRowSelection(self, elapsed) then
                PaintAction(self)
            end
        end)
        button:SetScript('OnEnter', function(self)
            self.hovered = true
            ApplyAction(self)
            if self.def.tooltip then
                Kaji.ShowTooltip(self)
            end
        end)
        button:SetScript('OnLeave', function(self)
            self.hovered = nil
            ApplyAction(self)
            Kaji.HideTooltip()
        end)
        button:SetScript('OnClick', function(self)
            clicking = true
            Core:SafeCall(self.def.onClick, self.def)
            header:RefreshActions()
            clicking = false
        end)
        return button
    end

    ---@return number width the row's
    ---@return number height the row's, 0 without actions
    local function LayoutActions()
        local x, height = 0, 0
        for i, def in ipairs(actionDefs) do
            local button = actions[i] or CreateAction()
            actions[i] = button
            button.def = def
            button.label:SetText(def.text)
            gui:SetTooltip(button, def.text, def.tooltip)
            local w, h = button.label:GetStringWidth(), button.label:GetStringHeight()
            button:NCSetSize(w, h)
            height = max(height, h)
            button:ClearAllPoints()
            button:NCSetPoint('BOTTOMLEFT', actionRow, 'BOTTOMLEFT', x, 0)
            button:Show()
            -- A render follows a page or theme change, never a click, so the line snaps
            ApplyAction(button, true)
            x = x + w

            local separator = separators[i]
            if i < #actionDefs then
                if not separator then
                    separator = actionRow:CreateFontString(nil, 'OVERLAY')
                    separator:SetJustifyH('LEFT')
                    gui:ApplyFont(separator, 'small')
                    separator:SetText(SEPARATOR)
                    separators[i] = separator
                end
                local m = theme.textMuted
                separator:SetTextColor(m[1], m[2], m[3], dimmed and theme.disabledAlpha or 1)
                separator:ClearAllPoints()
                separator:NCSetPoint('LEFT', actionRow, 'LEFT', x, 0)
                separator:Show()
                x = x + separator:GetStringWidth()
            elseif separator then
                separator:Hide()
            end
        end
        for i = #actionDefs + 1, #actions do
            actions[i]:Hide()
            actions[i].def = nil
            if separators[i] then
                separators[i]:Hide()
            end
        end
        return x, height
    end

    -- Tabs --

    -- Label-width tabs at the track's right end, + after the last
    local row = CreateFrame('Frame', nil, panel)
    row:NCSetHeight(TAB_HEIGHT)

    -- A tab on the panel's track, its stretch of it lights when selected
    local function CreateTab()
        local tab = gui:CreateTab(row, TAB_HEIGHT)
        tab:RegisterForClicks('LeftButtonUp', 'RightButtonUp')
        tab:SetScript('OnClick', function(self, button)
            if button == 'RightButton' then
                if opts.onTabMenu then
                    Core:SafeCall(opts.onTabMenu, self.value)
                end
                return
            end
            if not self.selected and opts.onTabSelect then
                Core:SafeCall(opts.onTabSelect, self.value)
            end
        end)
        return tab
    end

    local tabs = {}

    local plus = gui:CreateIconButton(row, theme.plusTexture, TAB_HEIGHT)
    plus.icon:ClearAllPoints()
    plus.icon:SetTexCoord(CROSS_CROP, 1 - CROSS_CROP, CROSS_CROP, 1 - CROSS_CROP)
    plus.icon:NCSetSize(CROSS * (1 - CROSS_CROP * 2), CROSS * (1 - CROSS_CROP * 2))
    plus.icon:NCSetPoint('CENTER', plus, 'CENTER', 0, 0)

    plus:SetScript('OnClick', function()
        if addDef then
            Core:SafeCall(addDef.onClick)
        end
    end)

    ---@return number width the row's
    local function LayoutTabs()
        local on = not dimmed
        local x = 0
        for i, def in ipairs(tabDefs) do
            local tab = tabs[i] or CreateTab()
            tabs[i] = tab
            local changed = tab.value ~= def.value
            tab.value = def.value
            tab.selected = def.value == selectedTab
            tab.label:SetText(def.text)
            local width = floor(tab.label:GetStringWidth() + TAB_PAD * 2 + 0.5)
            tab:NCSetWidth(width)
            tab:ClearAllPoints()
            tab:NCSetPoint('BOTTOMLEFT', row, 'BOTTOMLEFT', x, 0)
            tab:EnableMouse(on)
            if not on then
                tab.hovered = nil
            end
            tab:Show()
            tab:ApplyState(changed)
            x = x + width
        end
        for i = #tabDefs + 1, #tabs do
            tabs[i]:Hide()
            tabs[i].value = nil
        end

        plus:SetShown(addDef ~= nil)
        plus:EnableMouse(on)
        gui:SetTooltip(plus, addDef and addDef.tooltip)
        plus:ClearAllPoints()
        plus:NCSetPoint('BOTTOMLEFT', row, 'BOTTOMLEFT', x, 0)
        if addDef then
            x = x + TAB_HEIGHT
        end
        row:SetAlpha(on and 1 or theme.disabledAlpha)
        return x
    end

    -- Switch --

    local switchLabel = panel:CreateFontString(nil, 'OVERLAY')
    switchLabel:SetJustifyH('LEFT')
    gui:ApplyFont(switchLabel, 'normal')

    local switch, switchFor

    -- Made again when the flash message would name something else
    local function EnsureSwitch()
        if switch and switchFor == switchDef.msgText then return end
        if switch then
            switch.glow:SetAlpha(1) -- Pooled, so the next checkbox gets its glow back
            gui:ReleaseWidget(switch)
        end
        switch = gui:CreateCheckbox(panel, nil, {
            value = false,
            msgPopup = switchDef.msgText ~= nil,
            msgText = switchDef.msgText,
            callback = function(checked)
                if switchDef and switchDef.onToggle then
                    Core:SafeCall(switchDef.onToggle, checked)
                end
            end,
        })
        switch:NCSetWidth(switch.toggle:GetWidth())
        -- No on-state glow up here, so the lit tab stays the header's loudest accent
        switch.glow:SetAlpha(0)
        switchFor = switchDef.msgText
    end

    ---@param rowTop number the second line's top, down from the panel's
    ---@return number right where the switch's label ends, 0 without a switch
    local function LayoutSwitch(rowTop)
        switchLabel:SetShown(switchDef ~= nil)
        if not switchDef then
            if switch then
                switch:Hide()
            end
            return 0
        end

        EnsureSwitch()
        -- Under the title, centered on the tab row
        -- The toggle hangs 14 below the checkbox's empty label line
        switch:ClearAllPoints()
        switch:NCSetPoint('TOPLEFT', panel, 'TOPLEFT', INSET, -rowTop + 14 - (TAB_HEIGHT - switch.toggle:GetHeight()) / 2)
        switch:Show()
        switch:SetValue(switchDef.value and true or false)
        switch:SetEnabled(switchDef.enabled ~= false)
        switchLabel:SetText(switchDef.text or '')
        switchLabel:SetTextColor(theme.textSecondary[1], theme.textSecondary[2], theme.textSecondary[3], 1)
        switchLabel:ClearAllPoints()
        switchLabel:NCSetPoint('LEFT', switch.toggle, 'RIGHT', theme.paddingMedium, 0)
        return INSET + switch.toggle:GetWidth() + theme.paddingMedium + switchLabel:GetStringWidth()
    end

    -- Note --

    local note = panel:CreateFontString(nil, 'OVERLAY')
    note:SetJustifyH('LEFT')
    note:SetWordWrap(false)
    gui:ApplyFont(note, 'normal')

    ---@param rowTop number the second line's top, down from the panel's
    ---@return number right where the note ends, 0 without one
    local function LayoutNote(rowTop)
        note:SetShown(noteText ~= nil)
        if not noteText then
            return 0
        end

        note:SetText(noteText)
        note:SetTextColor(theme.textSecondary[1], theme.textSecondary[2], theme.textSecondary[3], 1)
        note:ClearAllPoints()
        note:NCSetPoint('LEFT', panel, 'TOPLEFT', INSET, -rowTop - TAB_HEIGHT / 2)
        return INSET + note:GetStringWidth()
    end

    -- Setters --

    ---@param text string
    function header:SetTitle(text)
        titleText = text or ''
    end

    ---@param number? number Shown faint behind the right end, nil hides it
    function header:SetIndex(number)
        index = number
    end

    ---The small words above the title, a keepLive one stays clickable while the header is dimmed
    ---@param defs table[]
    function header:SetActions(defs)
        actionDefs = defs or {}
    end

    ---Re-aims the actions at state changed outside the header, a click's own still fade
    ---@param instant? boolean Snap rather than fade
    function header:RefreshActions(instant)
        for _, button in ipairs(actions) do
            if button:IsShown() then
                ApplyAction(button, instant)
            end
        end
    end

    ---@param def? KajiGUIHeaderSwitch
    function header:SetSwitch(def)
        switchDef = def
    end

    ---@param text? string A line in the switch's place, for a header without one
    function header:SetNote(text)
        noteText = text
    end

    ---@param defs { value: any, text: string }[]
    ---@param selected any The value of the lit tab
    function header:SetTabs(defs, selected)
        tabDefs, selectedTab = defs or {}, selected
    end

    ---Lets every tab snap on the next render, for when the tabs stand for something else
    function header:ResetTabs()
        for _, tab in ipairs(tabs) do
            tab.value = nil
        end
    end

    ---@param def? { tooltip?: string, onClick: fun() } nil hides the +
    function header:SetAddButton(def)
        addDef = def
    end

    ---Grays the tabs, the path and the actions for something switched off, the switch stays live
    ---@param dim boolean
    function header:SetDimmed(dim)
        dimmed = dim and true or false
    end

    -- Render --

    ---Lays the header out from what the setters hold
    ---@return number height For host:SetHeader
    function header:Render()
        Kaji.RefreshBackdrop(panel)
        gui:PaintCornerTicks(corners)
        title:SetText(titleText)
        title:SetTextColor(theme.textPrimary[1], theme.textPrimary[2], theme.textPrimary[3], 1)
        ghost:SetText(index and format('%02d', index) or '')
        ghost:SetTextColor(theme.textPrimary[1], theme.textPrimary[2], theme.textPrimary[3], GHOST_ALPHA)
        halftone:SetVertexColor(theme.textMuted[1], theme.textMuted[2], theme.textMuted[3], theme.halftoneAlpha)

        local actionWidth, actionHeight = LayoutActions()
        actionRow:NCSetSize(actionWidth, max(actionHeight, 1))
        actionRow:ClearAllPoints()
        actionRow:NCSetPoint('TOPLEFT', panel, 'TOPLEFT', INSET, -TOP)

        local titleTop = TOP + (actionHeight > 0 and actionHeight + ACTION_GAP or 0)
        title:ClearAllPoints()
        title:NCSetPoint('TOPLEFT', panel, 'TOPLEFT', INSET, -titleTop)
        -- The hairlines sit on whole pixels so the slash between them steps evenly
        -- Where the underline runs
        local titleBottom = pixel.ToPixelGrid(titleTop + title:GetStringHeight() + UNDER_GAP)
        local rowTop = titleBottom + LINE_GAP
        local trackBottom = pixel.ToPixelGrid(rowTop + TAB_HEIGHT)

        local rowWidth = LayoutTabs()
        row:NCSetWidth(rowWidth)
        row:ClearAllPoints()
        row:NCSetPoint('BOTTOMRIGHT', panel, 'TOPRIGHT', -INSET, -trackBottom)

        -- The slash clears whichever is longer, the title or the line under it
        local labelRight = max(LayoutSwitch(rowTop), LayoutNote(rowTop))
        local titleWidth = title:GetStringWidth()
        local top = pixel.ToPixelGrid(max(INSET + titleWidth, labelRight) + theme.paddingLarge)
        -- 45° as the portrait headers' cut, one pixel across per pixel down
        local bottom = top + trackBottom - titleBottom
        local c = theme.widgetBorder
        underline:SetColorTexture(c[1], c[2], c[3], 1)
        track:SetColorTexture(c[1], c[2], c[3], 1)
        dive:SetColorTexture(c[1], c[2], c[3], 1)
        underline:ClearAllPoints()
        underline:NCSetPoint('BOTTOMLEFT', panel, 'TOPLEFT', INSET, -titleBottom)
        underline:NCSetPoint('BOTTOMRIGHT', panel, 'TOPLEFT', top, -titleBottom)
        track:ClearAllPoints()
        track:NCSetPoint('BOTTOMLEFT', panel, 'TOPLEFT', bottom, -trackBottom)
        track:NCSetPoint('BOTTOMRIGHT', panel, 'TOPRIGHT', -INSET, -trackBottom)
        dive:NCSetDiagonal(panel, top, -titleBottom, bottom, -trackBottom)

        fieldLeft, fieldBottom = top, trackBottom
        halftone:ClearAllPoints()
        halftone:NCSetPoint('TOPLEFT', panel, 'TOPLEFT', top, -theme.borderSize)
        halftone:NCSetPoint('BOTTOMRIGHT', panel, 'TOPRIGHT', -theme.borderSize, -trackBottom)
        cut:ClearAllPoints()
        cut:NCSetPoint('TOPLEFT', panel, 'TOPLEFT', top, -titleBottom)
        cut:NCSetPoint('BOTTOMRIGHT', panel, 'TOPLEFT', bottom, -trackBottom)
        LayoutField()
        rulerLeft, rulerTop = bottom, trackBottom
        LayoutRuler()

        -- A 22px face can measure 0 on a fresh login, so place the slash again once it loaded
        if titleWidth == 0 and titleText ~= '' then
            After(0, function()
                if frame:IsShown() then
                    header:Render()
                end
            end)
        end

        local alpha = dimmed and theme.disabledAlpha or 1
        underline:SetAlpha(alpha)
        track:SetAlpha(alpha)
        dive:SetAlpha(alpha)

        return trackBottom + BOTTOM + MARGIN
    end

    gui.RegisterCallback(header, 'ThemeChanged', function()
        if not frame:IsShown() then return end
        header:ResetTabs() -- Repaint in the new colors, no fade
        header:Render()
    end)

    return header
end

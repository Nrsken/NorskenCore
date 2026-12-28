---@class NorskenCore
local Core = select(2, ...)
---@class NorskenCore.Anchors
local Anchors = Core.Anchors
local Pixel = Core.Pixel
local Kaji = Core.Kaji
local L = Core.L
local ToPixelGrid = Pixel.ToPixelGrid
local LAYOUT_SETTLE_DELAY = Anchors._LAYOUT_SETTLE_DELAY
local PlaceOverlays = Anchors._PlaceOverlays
local CreateFader = Anchors._CreateFader
local GetTables = Anchors._GetTables
local Reapply = Anchors._Reapply

--[[
The session panel and its keys card, and what the popup shares with it
]]

local CreateFrame = CreateFrame
local tAppendAll = tAppendAll
local UIParent = UIParent
local ipairs = ipairs
local rawget = rawget
local rawset = rawset
local max = math.max
local pairs = pairs
local type = type

local After = C_Timer.After

-- Panel and popup --

local ARROW_TEXTURE = Core.Media.GUITextures .. 'collapse.tga'
local GAP = 6
local BUTTON_HEIGHT = 24
local SHOW_WIDTH, REVERT_WIDTH = 140, 90
local GROUP_SPACE = 10
local CAPTION_GAP = 4
local PANEL_LEVEL = 110
local STRIP_LEVEL = 120
local GRIP_DOT = 3
local GRIP_COLUMNS, GRIP_ROWS, GRIP_ALPHA = 2, 4, 0.7

-- The keys card closes with the session
local helpOpen = false

-- Made on the first Enter
---@type NorskenCore.AnchorsWindow?
local panel

-- Entries name their groups on Register, each has the English keys of its name and tooltip
local SHOW_GROUPS = {
    { 'all',        'All',             'Every element.' },
    { 'solo',       'Solo',            'Player, target, focus and pet frames, their targets and the focus castbar.' },
    { 'party',      'Party',           'The party frames.' },
    { 'raid',       'Raid',            'The raid frames.' },
    { 'bossArena',  'Boss & Arena',    'The boss frames.' },
    { 'actionBars', 'Action Bars',     'Every action bar, the pet and stance bars and the micro menu.' },
    { 'interface',  'Interface',       'Minimap, buffs, debuffs, chat, the tooltip, the experience bar and Details backdrops.' },
    { 'alerts',     'Alerts & Combat', 'Alerts, timers, combat texts, BigWigs bars, dungeon casts and missing buffs.' },
}

-- Left, up, down, right
---@type NorskenCore.AnchorArrow[]
local ARROWS = {
    { rotation = -90, dx = -1, dy = 0,  name = 'Nudge Left',  pair = 'row',    point = 'LEFT' },
    { rotation = 180, dx = 0,  dy = 1,  name = 'Nudge Up',    pair = 'column', point = 'TOP' },
    { rotation = 0,   dx = 0,  dy = -1, name = 'Nudge Down',  pair = 'column', point = 'BOTTOM' },
    { rotation = 90,  dx = 1,  dy = 0,  name = 'Nudge Right', pair = 'row',    point = 'RIGHT' },
}

---What nudges a selected box, for a list of keys
---@param when? fun(): boolean dims the arrows while false
---@return KajiGUIKeyListEntry[]
function Anchors:NudgeKeys(when)
    local arrows = {}
    for index, arrow in ipairs(ARROWS) do
        arrows[index] = arrow.rotation
    end
    return {
        { keys = arrows, text = L['Nudge one pixel'], when = when },
        { keys = { L['Ctrl'] }, text = L['With the arrows, ten pixels'], when = when },
        { keys = { L['Alt'] }, text = L['With the arrows, one grid cell'], when = when },
        { keys = { L['Wheel'] }, text = L['Nudge up and down, Shift sideways'] },
    }
end

---@param key string
---@return table? target where its position lives
---@return table? saved its fields when the view opened
---@return table? entry
local function Snapshotted(key)
    local entry = Anchors.registry[key]
    local saved = Anchors.snapshot and Anchors.snapshot[key]
    if not (entry and saved) then return end

    local posTable, db = GetTables(entry)
    local target = posTable or db
    if not target then return end

    return target, saved, entry
end

---@param key string
---@return boolean
local function MovedSinceOpen(key)
    local target, saved, entry = Snapshotted(key)
    if not (target and saved and entry) then return false end

    for index, field in ipairs(entry.fields) do
        if rawget(target, field) ~= saved[index] then return true end
    end
    return false
end

---Undo All only while something has moved since the view opened, as the toolbar's Undo
function Anchors:UpdateUndoAll()
    if not (panel and Anchors.snapshot) then return end

    for key in pairs(Anchors.snapshot) do
        if MovedSinceOpen(key) then
            panel.undoAll:SetEnabled(true)
            return
        end
    end
    panel.undoAll:SetEnabled(false)
end

---The keys card under the panel, above it once the panel sits in the lower half
function Anchors:UpdateHelp()
    -- The panel takes clicks while it fades out, the card mustn't come back then
    if not (panel and Anchors.isActive) then return end

    local help = panel.help
    panel.helpButton:SetActive(helpOpen)
    local _, centerY = panel:GetCenter()
    local below = centerY >= UIParent:GetHeight() / 2
    help:ClearAllPoints()
    if below then
        help:NCSetGridPoint('TOPRIGHT', panel, 'BOTTOMRIGHT', 0, -GAP)
    else
        help:NCSetGridPoint('BOTTOMRIGHT', panel, 'TOPRIGHT', 0, GAP)
    end
    help.fader(helpOpen and 1 or 0)
end

-- Back to where it was when the view opened, only what moved re-applies
---@param key string
local function RevertKey(key)
    if not MovedSinceOpen(key) then return end

    local target, saved, entry = Snapshotted(key)
    for index, field in ipairs(entry.fields) do
        rawset(target, field, saved[index])
    end
    Reapply(key)
end

-- A frame in the dialogs' look, their border, glow and shadow
---@param gui KajiGUIInstance
---@param detach boolean? hanging off a box, it lets go once faded out
---@param parent Frame? UIParent without one
---@return NorskenCore.AnchorsWindow
local function NewStrip(gui, detach, parent)
    ---@type NorskenCore.AnchorsWindow
    local frame = CreateFrame('Frame', nil, parent or UIParent, 'BackdropTemplate')
    frame:SetFrameStrata('FULLSCREEN_DIALOG')
    frame:SetFrameLevel(STRIP_LEVEL)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:Hide()
    gui:SetBackdrop(frame, {
        bg = 'bgLight',
        border = 'border',
        edgeSize = 'borderSize'
    })
    local stylePopup = gui:StylePopup(frame)
    stylePopup()
    gui.RegisterCallback(frame, 'ThemeChanged', function()
        Kaji.RefreshBackdrop(frame)
        stylePopup()
    end)
    frame.fader = CreateFader(frame, nil, detach and frame.ClearAllPoints or nil)
    return frame
end

---A help button's card of keys, hidden until its fader shows it and placed by its caller
---@param gui KajiGUIInstance
---@param rows (string|KajiGUIKeyListEntry)[]
---@param parent Frame? UIParent without one
---@return NorskenCore.KeysCard
function Anchors:CreateKeysCard(gui, rows, parent)
    local inset = gui.theme.paddingMedium
    ---@type NorskenCore.KeysCard
    local card = NewStrip(gui, false, parent)
    card:SetFrameLevel(PANEL_LEVEL)
    local keys = gui:CreateKeyList(card, nil, {
        rows = rows,
        onLayout = function(width, height)
            card:NCSetSize(width + inset * 2, height + inset * 2)
        end,
    })
    keys:NCSetPoint('TOPLEFT', card, 'TOPLEFT', inset, -inset)
    card.keys = keys
    return card
end

---The session's settings as a ribbon of groups, each named by a caption under it
---@return NorskenCore.AnchorsWindow
function Anchors:CreatePanel()
    if panel then
        return panel
    end

    local gui, settings, name = Anchors._activeAddon.GUI, Core:GetAnchorsSettings(), Anchors._activeAddon.shortName
    local theme = gui.theme
    local inset = theme.paddingMedium
    panel = NewStrip(gui)
    panel:SetFrameLevel(PANEL_LEVEL)

    panel:SetMovable(true)
    panel:RegisterForDrag('LeftButton')
    panel:SetScript('OnDragStart', panel.StartMoving)
    panel:SetScript('OnDragStop', function(frame)
        frame:StopMovingOrSizing()
        -- A drag leaves it between pixels
        local point, _, relPoint, x, y = frame:GetPoint(1)
        frame:ClearAllPoints()
        frame:NCSetGridPoint(point, UIParent, relPoint, x, y)
        settings.Panels[name] = { point, relPoint, x, y }
        Anchors:UpdateHelp()
    end)

    -- Groups --

    local view = CreateFrame('Frame', nil, panel)
    panel.grid = gui:CreateSlimCheckbox(view, L['Grid'], {
        value = settings.Grid,
        tooltip = L['Lines across the screen. While they show, dragging snaps to them too.'],
        callback = function(checked) Anchors:SetGrid(checked) end,
    })
    panel.snap = gui:CreateSlimCheckbox(view, L['Snap'], {
        value = settings.Snap,
        tooltip = L['Hold Shift while dragging to turn it off for a moment.'],
        callback = function(checked) settings.Snap = checked end,
    })
    panel.keys = gui:CreateSlimCheckbox(view, L['Arrow Keys'], {
        value = settings.ArrowKeys,
        tooltip = L['The arrow keys nudge the selected box. Off, they move you as usual.'],
        callback = function(checked) settings.ArrowKeys = checked end,
    })
    local gridWidth, snapWidth, keysWidth = panel.grid:GetFitWidth(), panel.snap:GetFitWidth(), panel.keys:GetFitWidth()
    panel.grid:NCSetWidth(gridWidth)
    panel.grid:NCSetPoint('LEFT', view, 'LEFT', 0, 0)
    panel.snap:NCSetWidth(snapWidth)
    panel.snap:NCSetPoint('LEFT', panel.grid, 'RIGHT', inset, 0)
    panel.keys:NCSetWidth(keysWidth)
    panel.keys:NCSetPoint('LEFT', panel.snap, 'RIGHT', inset, 0)
    view:NCSetWidth(gridWidth + inset + snapWidth + inset + keysWidth)

    -- Named here, as the chosen language isn't applied while Core loads
    local options = {}
    for index, group in ipairs(SHOW_GROUPS) do
        options[index] = { value = group[1], text = L[group[2]], tooltip = L[group[3]] }
    end
    local show = CreateFrame('Frame', nil, panel)
    panel.show = gui:CreateDropdown(show, nil, {
        options = options,
        value = settings.Show[name],
        callback = function(value)
            settings.Show[name] = value
            if not Anchors.isActive then return end

            Anchors:Select(nil)
            -- Previews first, as a group's box is sized from them
            Anchors._activeAddon.PreviewManager:Refresh()
            PlaceOverlays()
            Anchors:RefreshOverlayStates()
            After(LAYOUT_SETTLE_DELAY, function() Anchors:OnExternalPositionChange() end)
        end,
    })
    panel.show:NCSetWidth(SHOW_WIDTH)
    show:NCSetWidth(SHOW_WIDTH)

    local edit = CreateFrame('Frame', nil, panel)
    panel.undoAll = gui:CreateButton(edit, L['Undo All'], {
        width = REVERT_WIDTH,
        height = BUTTON_HEIGHT,
        tooltip = L['Put everything back where it was when anchors opened.'],
        callback = function()
            if Anchors.isActive then
                Anchors:RevertAll()
            end
        end,
    })
    panel.undoAll:NCSetPoint('TOPLEFT', edit, 'TOPLEFT', 0, 0)
    edit:NCSetWidth(REVERT_WIDTH)

    -- The window header's buttons, with their glow
    local helpGroup = CreateFrame('Frame', nil, panel)
    local helpIcon = Kaji.HeaderIcon('help')
    helpIcon.tooltip = L['Help']
    helpIcon.onClick = function()
        helpOpen = not helpOpen
        Anchors:UpdateHelp()
    end
    panel.helpButton = gui:CreateHeaderButton(helpGroup, helpIcon)
    panel.helpButton:ClearAllPoints()
    panel.helpButton:NCSetPoint('TOPLEFT', helpGroup, 'TOPLEFT', 0, 0)
    helpGroup:NCSetWidth(panel.helpButton:GetWidth())

    local leave = CreateFrame('Frame', nil, panel)
    local closeIcon = Kaji.HeaderIcon('close')
    closeIcon.tooltip = L['Close']
    closeIcon.onClick = function() Anchors:Exit() end
    local close = gui:CreateHeaderButton(leave, closeIcon)
    close:ClearAllPoints()
    close:NCSetPoint('TOPLEFT', leave, 'TOPLEFT', 0, 0)
    leave:NCSetWidth(close:GetWidth())

    -- Side by side with a hairline between, joined ones get a gap instead
    local groups = {
        { view,      L['View'] },
        { show,      L['Show'] },
        { edit,      L['Edit'] },
        { helpGroup, L['Help'] },
        { leave,     L['Leave'], joined = true },
    }
    local captions, dividers = {}, {}
    local mult = Pixel.GetMult()
    local dotSize = GRIP_DOT * mult
    local x = inset + dotSize * (GRIP_COLUMNS * 2 - 1)

    local function AddDivider()
        local line = panel:CreateTexture(nil, 'ARTWORK')
        line:NCDisablePixelSnap()
        line:NCSetPoint('TOPLEFT', panel, 'TOPLEFT', x + GROUP_SPACE, -inset)
        line:NCSetPoint('BOTTOMLEFT', panel, 'BOTTOMLEFT', x + GROUP_SPACE, inset)
        line:NCSetWidth(theme.borderSize)
        dividers[#dividers + 1] = line
        x = x + GROUP_SPACE * 2 + theme.borderSize
    end

    AddDivider()
    for index, group in ipairs(groups) do
        local frame = group[1]
        local caption = panel:CreateFontString(nil, 'OVERLAY')
        gui:ApplyFont(caption, 'small')
        caption:SetJustifyH('CENTER')
        caption:SetText(group[2]:upper())
        captions[index] = caption
        -- As wide as its controls or its caption, the controls centred on a whole pixel
        local width = ToPixelGrid(max(frame:GetWidth(), caption:GetStringWidth()))
        frame:NCSetHeight(BUTTON_HEIGHT)
        frame:NCSetPoint('TOPLEFT', panel, 'TOPLEFT', x + ToPixelGrid((width - frame:GetWidth()) / 2), -inset)
        caption:NCSetPoint('TOPLEFT', panel, 'TOPLEFT', x, -(inset + BUTTON_HEIGHT + CAPTION_GAP))
        caption:NCSetWidth(width)
        x = x + width
        local nextGroup = groups[index + 1]
        if nextGroup and nextGroup.joined then
            x = x + GROUP_SPACE
        elseif nextGroup then
            AddDivider()
        end
    end
    local captionHeight = captions[1]:GetStringHeight()
    local contentHeight = BUTTON_HEIGHT + CAPTION_GAP + captionHeight
    panel:NCSetSize(x + inset, inset + contentHeight + inset)

    -- A grip, so it reads as draggable
    local dots = {}
    local gripTop = inset + ToPixelGrid((contentHeight - dotSize * (GRIP_ROWS * 2 - 1)) / 2)
    for row = 0, GRIP_ROWS - 1 do
        for column = 0, GRIP_COLUMNS - 1 do
            local dot = panel:CreateTexture(nil, 'ARTWORK')
            dot:NCDisablePixelSnap()
            dot:NCSetSize(dotSize, dotSize)
            dot:NCSetPoint('TOPLEFT', panel, 'TOPLEFT', inset + column * dotSize * 2, -(gripTop + row * dotSize * 2))
            dots[#dots + 1] = dot
        end
    end

    -- The keys card
    local rows = { L['Selected Box'] }
    tAppendAll(rows, Anchors:NudgeKeys())
    tAppendAll(rows, {
        { keys = { L['RMB'] }, text = L['Open its settings'] },
        { keys = { L['Ctrl'], L['RMB'] }, text = L['Reset it to default'] },
        L['Anywhere'],
        { keys = { L['Shift'] }, text = L['Hold to fade the boxes'] },
        { keys = { L['Esc'] }, text = L['Leave anchors'] },
    })
    panel.help = Anchors:CreateKeysCard(gui, rows)

    -- Raised by the room it keeps for a label, measured once placed
    panel.show:NCSetPoint('TOPLEFT', show, 'TOPLEFT', 0, 0)
    local saved = settings.Panels[name]
    if saved then
        panel:NCSetGridPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
    else
        panel:NCSetGridPoint('TOP', UIParent, 'TOP', 0, -inset)
    end
    -- Before clearing, an unanchored frame has no top to read
    local room = ToPixelGrid(panel.show:GetTop() - panel.show:GetField():GetTop())
    panel.show:ClearAllPoints()
    panel.show:NCSetPoint('TOPLEFT', show, 'TOPLEFT', 0, room)

    local function Paint()
        local muted, line, accent = theme.textMuted, theme.widgetBorder, theme.accent
        for _, caption in ipairs(captions) do
            caption:SetTextColor(muted[1], muted[2], muted[3], 1)
        end
        for _, divider in ipairs(dividers) do
            divider:SetColorTexture(line[1], line[2], line[3], 1)
        end
        for _, dot in ipairs(dots) do
            dot:SetColorTexture(accent[1], accent[2], accent[3], GRIP_ALPHA)
        end
    end
    Paint()
    -- The panel's own frame already repaints its strip, the captions own the rest
    gui.RegisterCallback(captions, 'ThemeChanged', Paint)
    return panel
end

function Anchors:RevertAll()
    for key in pairs(Anchors.snapshot) do
        RevertKey(key)
    end
end

local function HidePanel()
    if not panel then return end

    helpOpen = false
    panel.fader(0)
    panel.help.fader(0)
end

-- Exports --

Anchors._ARROW_TEXTURE = ARROW_TEXTURE
Anchors._GAP = GAP
Anchors._BUTTON_HEIGHT = BUTTON_HEIGHT
Anchors._ARROWS = ARROWS
Anchors._NewStrip = NewStrip
Anchors._MovedSinceOpen = MovedSinceOpen
Anchors._RevertKey = RevertKey
Anchors._HidePanel = HidePanel

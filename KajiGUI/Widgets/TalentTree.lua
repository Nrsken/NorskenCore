---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local pixel = Core.Pixel
local L = Core.L

--[[
# TalentTree

One section of a spec's talents on Blizzard's node grid, main (class and spec trees), apex, hero or
PvP. A click cycles must have, must not have and ignore. Every section of a spec shares one scale

## Example

local height = Kaji.TalentTreeHeight(specID, width, 'main')
card:Row(height):Widget('TalentTree', nil, {
    specID = specID,
    section = 'main', -- 'main', 'apex', 'hero' or 'pvp'
    entries = picks, -- By entryID, a PvP talent's ID for pvp, true must have and false must not
    onChange = Apply,
})
]]

local GetMaxLevelForPlayerExpansion = GetMaxLevelForPlayerExpansion
local GameTooltip_Hide = GameTooltip_Hide
local CreateFrame = CreateFrame
local GameTooltip = GameTooltip
local floor = math.floor
local sort = table.sort
local ceil = math.ceil
local ipairs = ipairs
local max = math.max
local min = math.min
local Mixin = Mixin
local pairs = pairs

local GetHeroSpecs = C_ClassTalents.GetHeroTalentSpecsForClassSpec
local InitializeViewLoadout = C_ClassTalents.InitializeViewLoadout
local GetPvpTalentInfo = C_SpecializationInfo.GetPvpTalentInfo
local GetDefinitionInfo = C_Traits.GetDefinitionInfo
local GetSpellTexture = C_Spell.GetSpellTexture
local GetSubTreeInfo = C_Traits.GetSubTreeInfo
local ViewLoadout = C_ClassTalents.ViewLoadout
local GetConfigInfo = C_Traits.GetConfigInfo
local GetEntryInfo = C_Traits.GetEntryInfo
local GetTreeNodes = C_Traits.GetTreeNodes
local GetNodeInfo = C_Traits.GetNodeInfo

local TraitNodeEntryType = Enum.TraitNodeEntryType

local TraitConsts = Constants.TraitConsts
local huge = math.huge

local WIDGET_TYPE = 'TalentTree'
-- Blizzard's distance between neighboring talent columns and rows
local UNIT = 600
local CELL = 34 -- Pixels per UNIT at full size
local MIN_CELL = 16
-- Share of a cell, the rest is the gap between icons
local ICON_SHARE = 0.7
-- Each of a choice node's two icons, as a share of a full icon while the pair fits
local CHOICE_SHARE = 0.75
local CHOICE_GAP = 2
-- Apex and PvP talents are drawn as lines of large icons, a share of a cell
local LARGE_ICON_SHARE = 1.25
local LARGE_ICON_GAP = 8
local TREE_GAP = 1.5 -- In cells, between trees side by side
local RED = { 0.95, 0.25, 0.25, 1 }

---@class KajiGUITalentTreeMixin
local TalentTreeMixin = {}

---@param value number
---@return number size even whole pixels, so a centered icon's edges stay whole
local function Even(value)
    local size = floor(value)
    return max(2, size - size % 2)
end

-- Tree data --

local cache = {}
local SECTIONS = { 'main', 'apex', 'hero', 'pvp' }
local LARGE_SECTIONS = { apex = true, pvp = true }
local entryType = TraitNodeEntryType
local CAPSTONE = { [entryType.SpendCapstoneCircle or -1] = true, [entryType.SpendCapstoneSquare or -1] = true } -- Blizzard's apex nodes

---@return number
local function MaxLevel()
    return GetMaxLevelForPlayerExpansion and GetMaxLevelForPlayerExpansion() or 90
end

-- Class and spec share one Blizzard tree, split at its widest gap between columns
---@param main table
---@return table class, table? spec
local function SplitMain(main)
    local columns, seen = {}, {}
    for _, node in pairs(main.nodes) do
        if not seen[node.x] then
            seen[node.x] = true
            columns[#columns + 1] = node.x
        end
    end
    sort(columns)
    local split, widest = nil, UNIT * 2
    for i = 2, #columns do
        local gap = columns[i] - columns[i - 1]
        if gap > widest then
            split, widest = columns[i], gap
        end
    end
    if not split then
        return main
    end

    local class = { key = 'class', entries = {}, nodes = {} }
    local spec = { key = 'spec', entries = {}, nodes = {} }
    for nodeID, node in pairs(main.nodes) do
        (node.x < split and class or spec).nodes[nodeID] = node
    end
    for _, entry in ipairs(main.entries) do
        local tree = class.nodes[entry.nodeID] and class or spec
        tree.entries[#tree.entries + 1] = entry
    end
    return class, spec
end

---A spec's talents by tree (class, spec, apex, each hero subtree), kept for the session
---@param specID number
---@return table? data { trees = { { key, name?, section, entries = {...}, nodes = {...} } } }
function Kaji.GetTalentTreeData(specID)
    if cache[specID] then
        return cache[specID]
    end

    local configID = TraitConsts.VIEW_TRAIT_CONFIG_ID
    InitializeViewLoadout(specID, MaxLevel())
    ViewLoadout({})
    local config = GetConfigInfo(configID)
    if not config then return nil end

    -- The class's trees hold all its hero trees, a spec takes some and none before they unlock
    local heroTrees = {}
    local subTreeIDs = GetHeroSpecs(configID, specID)
    if subTreeIDs then
        for _, subTreeID in ipairs(subTreeIDs) do
            heroTrees[subTreeID] = true
        end
    end

    local trees, byKey = {}, {}
    local function Tree(key, name)
        local tree = byKey[key]
        if not tree then
            tree = { key = key, name = name, entries = {}, nodes = {} }
            byKey[key] = tree
            trees[#trees + 1] = tree
        end
        return tree
    end
    Tree('main')

    for _, treeID in ipairs(config.treeIDs) do
        for _, nodeID in ipairs(GetTreeNodes(treeID)) do
            local node = GetNodeInfo(configID, nodeID)
            if node and node.ID ~= 0 and node.isVisible and (not node.subTreeID or heroTrees[node.subTreeID]) then
                local tree, ox, oy = byKey.main, 0, 0
                if node.subTreeID then
                    local sub = GetSubTreeInfo(configID, node.subTreeID)
                    tree = Tree(node.subTreeID, sub and sub.name)
                    ox, oy = sub and sub.posX or 0, sub and sub.posY or 0
                end
                local spells = {}
                for _, entryID in ipairs(node.entryIDs) do
                    local entry = GetEntryInfo(configID, entryID)
                    if entry and CAPSTONE[entry.type] and tree == byKey.main then
                        tree = Tree('apex')
                    end
                    local definition = entry and entry.definitionID and GetDefinitionInfo(entry.definitionID)
                    -- Blizzard's buttons show spellID and overrideIcon, not the replaced spell
                    local spellID = definition and definition.spellID
                    if spellID then
                        spells[#spells + 1] = { entryID = entryID, spellID = spellID, icon = definition.overrideIcon }
                    end
                end
                if #spells > 0 then
                    tree.nodes[nodeID] = { x = node.posX - ox, y = node.posY - oy, edges = node.visibleEdges }
                    for index, spell in ipairs(spells) do
                        tree.entries[#tree.entries + 1] = {
                            entryID = spell.entryID, spellID = spell.spellID, icon = spell.icon, nodeID = nodeID,
                            choice = index, choices = #spells,
                        }
                    end
                end
            end
        end
    end

    -- The view loadout wasn't ready, try again next time
    if #byKey.main.entries == 0 then return nil end
    local class, spec = SplitMain(byKey.main)
    class.section = 'main'
    local ordered = { class }
    if spec then
        spec.section = 'main'
        ordered[2] = spec
    end
    if byKey.apex then
        byKey.apex.section = 'apex'
        ordered[#ordered + 1] = byKey.apex
    end
    for _, tree in ipairs(trees) do
        if tree ~= byKey.main and tree ~= byKey.apex then
            tree.section = 'hero'
            ordered[#ordered + 1] = tree
        end
    end

    -- A spec added since the PvP data was generated has none
    local pvpTalents = Kaji.PVP_TALENTS[specID]
    if pvpTalents then
        local pvp = { key = 'pvp', section = 'pvp', entries = {}, nodes = {} }
        for _, talentID in ipairs(pvpTalents) do
            local info = GetPvpTalentInfo(talentID)
            if info then
                pvp.entries[#pvp.entries + 1] = { entryID = talentID, spellID = info.spellID, icon = info.icon }
            end
        end
        if #pvp.entries > 0 then
            ordered[#ordered + 1] = pvp
        end
    end
    local data = { trees = ordered }
    cache[specID] = data
    return data
end

-- A tree's node bounds in Blizzard units, kept on the tree
---@param tree table
---@return table bounds { minX, maxX, minY, maxY }
local function Bounds(tree)
    if not tree.bounds then
        local minX, maxX, minY, maxY = huge, -huge, huge, -huge
        for _, node in pairs(tree.nodes) do
            minX, maxX = min(minX, node.x), max(maxX, node.x)
            minY, maxY = min(minY, node.y), max(maxY, node.y)
        end
        tree.bounds = { minX = minX, maxX = maxX, minY = minY, maxY = maxY }
    end
    return tree.bounds
end

-- A tree's size in cells, icon extents included
---@param tree table
---@return number width, number height
local function CellSize(tree)
    local bounds = Bounds(tree)
    if bounds.minX == huge then
        return 0, 0
    end
    return (bounds.maxX - bounds.minX) / UNIT + 1, (bounds.maxY - bounds.minY) / UNIT + 1
end

-- A section's trees, side by side
---@param data table
---@param section string
---@return table[]
local function SectionRow(data, section)
    local row = {}
    for _, tree in ipairs(data.trees) do
        if tree.section == section then
            row[#row + 1] = tree
        end
    end
    return row
end

---@param row table[]
---@return number width, number height in cells
local function RowSize(row)
    local width, height = 0, 0
    for i, tree in ipairs(row) do
        local w, h = CellSize(tree)
        width = width + w + (i > 1 and TREE_GAP or 0)
        height = max(height, h)
    end
    return width, height
end

-- The cell size that fits the widest section, shared by every section of the spec
---@param data table
---@param width number
---@return number cell
local function FitCell(data, width)
    local widest = 1
    for _, section in ipairs(SECTIONS) do
        widest = max(widest, (RowSize(SectionRow(data, section))))
    end
    return max(MIN_CELL, floor(min(CELL, width / widest)))
end

---@param count number
---@param width number
---@param size number
---@return number lines, number perLine
local function IconLines(count, width, size)
    local perLine = max(1, floor((width + LARGE_ICON_GAP) / (size + LARGE_ICON_GAP)))
    return ceil(count / perLine), perLine
end

---The sections a spec has in order, main then apex, hero and PvP when it has them
---@param specID number
---@return string[]
function Kaji.TalentTreeSections(specID)
    local data = Kaji.GetTalentTreeData(specID)
    local sections = {}
    for _, section in ipairs(SECTIONS) do
        if data and #SectionRow(data, section) > 0 then
            sections[#sections + 1] = section
        end
    end
    return sections
end

---Height a section needs at a width, for the row holding it
---@param specID number
---@param width number
---@param section string
---@return number
function Kaji.TalentTreeHeight(specID, width, section)
    local data = Kaji.GetTalentTreeData(specID)
    if not data then
        return 40
    end
    local cell = FitCell(data, width)
    local row = SectionRow(data, section)
    if LARGE_SECTIONS[section] then
        local size = Even(cell * LARGE_ICON_SHARE)
        local lines = IconLines(#row[1].entries, width, size)
        return lines * size + (lines - 1) * LARGE_ICON_GAP
    end
    local _, height = RowSize(row)
    return ceil(height * cell)
end

-- Buttons --

---@param button Button|BackdropTemplate
local function PaintButton(button)
    local state = button.owner._entries and button.owner._entries[button.entryID]
    local theme = button.owner.gui.theme
    local icon = button.icon
    if state == true then
        icon:SetDesaturated(false)
        icon:SetVertexColor(1, 1, 1, 1)
        button:SetBackdropBorderColor(theme.accent[1], theme.accent[2], theme.accent[3], 1)
        button:SetAlpha(1)
    elseif state == false then
        icon:SetDesaturated(false)
        icon:SetVertexColor(1, 0.35, 0.35, 1)
        button:SetBackdropBorderColor(RED[1], RED[2], RED[3], RED[4])
        button:SetAlpha(1)
    else
        icon:SetDesaturated(true)
        icon:SetVertexColor(1, 1, 1, 1)
        button:SetBackdropBorderColor(0, 0, 0, 1)
        button:SetAlpha(0.45)
    end
end

---@param self KajiGUITalentTreeMixin
---@param index number
---@return Button
local function AcquireButton(self, index)
    local button = self.buttons[index]
    if not button then
        button = CreateFrame('Button', nil, self, 'BackdropTemplate')
        button.owner = self
        button:SetBackdrop(Core.EdgeBackdrop)
        local icon = button:CreateTexture(nil, 'ARTWORK')
        icon:NCSetPoint('TOPLEFT', button, 'TOPLEFT', 1, -1)
        icon:NCSetPoint('BOTTOMRIGHT', button, 'BOTTOMRIGHT', -1, 1)
        icon:NCSetZoom()
        icon:NCDisablePixelSnap()
        button.icon = icon
        button:RegisterForClicks('LeftButtonUp', 'RightButtonUp')
        button:SetScript('OnClick', function(clicked, mouse)
            local owner = clicked.owner
            local entries = owner._entries
            if not entries then return end
            local state = entries[clicked.entryID]
            -- Left steps forward and right steps back through ignore, must have and must not have
            if mouse == 'RightButton' then
                if state == nil then
                    state = false
                elseif state == false then
                    state = true
                else
                    state = nil
                end
            else
                if state == nil then
                    state = true
                elseif state == true then
                    state = false
                else
                    state = nil
                end
            end
            entries[clicked.entryID] = state
            PaintButton(clicked)
            if owner._onChange then
                Core:SafeCall(owner._onChange)
            end
        end)
        button:SetScript('OnEnter', function(hovered)
            Kaji.AnchorTooltip(hovered)
            GameTooltip:SetSpellByID(hovered.spellID)
            local theme = hovered.owner.gui.theme
            local state = hovered.owner._entries and hovered.owner._entries[hovered.entryID]
            local text = state == true and L['Must be talented'] or state == false and L['Must not be talented'] or L['Ignored']
            GameTooltip:AddLine(' ')
            GameTooltip:AddLine(text, theme.accent[1], theme.accent[2], theme.accent[3])
            GameTooltip:AddLine(L['Left-click: next state, right-click: previous'], theme.textSecondary[1], theme.textSecondary[2], theme.textSecondary[3])
            GameTooltip:Show()
        end)
        button:SetScript('OnLeave', GameTooltip_Hide)
        self.buttons[index] = button
    end
    button:Show()
    return button
end

---@param self KajiGUITalentTreeMixin
---@param index number
---@return Line
local function AcquireLine(self, index)
    local line = self.lines[index]
    if not line then
        line = self:CreateLine(nil, 'BACKGROUND')
        line:NCDisablePixelSnap()
        self.lines[index] = line
    end
    line:SetThickness(pixel.GetMult())
    line:Show()
    return line
end

---@param button Button
---@param entry table
---@param size number
local function PlaceButton(self, button, entry, size, x, y)
    button.entryID, button.spellID = entry.entryID, entry.spellID
    button.icon:SetTexture(entry.icon or GetSpellTexture(entry.spellID))
    button:ClearAllPoints()
    button:NCSetSize(size, size)
    button:NCSetPoint('CENTER', self, 'TOPLEFT', x, y)
    PaintButton(button)
end

-- Layout --

-- One tree from its top-left corner, nodes on the cell grid and choice nodes split in two
---@return number buttonsUsed, number linesUsed
local function LayoutTree(self, tree, left, top, cell, icon, buttonIndex, lineIndex)
    local bounds = Bounds(tree)
    if bounds.minX == huge then
        return buttonIndex, lineIndex
    end

    -- Whole-pixel centers with even icon sizes keep every edge on a pixel
    local centers = {}
    for nodeID, node in pairs(tree.nodes) do
        centers[nodeID] = {
            pixel.ToPixelGrid(left + ((node.x - bounds.minX) / UNIT + 0.5) * cell),
            pixel.ToPixelGrid(top - ((node.y - bounds.minY) / UNIT + 0.5) * cell),
        }
    end
    local muted = self.gui.theme.textSecondary
    -- A 1px line drawn on a pixel edge would smear across two
    local half = pixel.GetMult() / 2
    for nodeID, node in pairs(tree.nodes) do
        for _, edge in ipairs(node.edges or {}) do
            local to = centers[edge.targetNode]
            if to then
                lineIndex = lineIndex + 1
                local line = AcquireLine(self, lineIndex)
                local from = centers[nodeID]
                line:SetColorTexture(muted[1], muted[2], muted[3], 0.35)
                line:SetStartPoint('TOPLEFT', self, from[1] + half, from[2] - half)
                line:SetEndPoint('TOPLEFT', self, to[1] + half, to[2] - half)
            end
        end
    end

    local choice = min(Even(icon * CHOICE_SHARE), Even((cell - CHOICE_GAP) / 2))
    for _, entry in ipairs(tree.entries) do
        buttonIndex = buttonIndex + 1
        local center = centers[entry.nodeID]
        if entry.choices > 1 then
            local step = choice + CHOICE_GAP
            local shift = (entry.choice - (entry.choices + 1) / 2) * step
            PlaceButton(self, AcquireButton(self, buttonIndex), entry, choice, center[1] + pixel.ToPixelGrid(shift), center[2])
        else
            PlaceButton(self, AcquireButton(self, buttonIndex), entry, icon, center[1], center[2])
        end
    end
    return buttonIndex, lineIndex
end

-- A row of trees side by side, centered in the width
local function LayoutRow(self, row, width, top, cell, icon, buttonIndex, lineIndex)
    local rowW = RowSize(row)
    local left = pixel.ToPixelGrid((width - rowW * cell) / 2)
    for _, tree in ipairs(row) do
        buttonIndex, lineIndex = LayoutTree(self, tree, left, top, cell, icon, buttonIndex, lineIndex)
        left = left + pixel.ToPixelGrid((CellSize(tree) + TREE_GAP) * cell)
    end
    return buttonIndex, lineIndex
end

-- One tree's entries in centered lines of large icons
---@return number buttonsUsed
local function LayoutLarge(self, entries, width, height, cell, buttonIndex)
    local size = Even(cell * LARGE_ICON_SHARE)
    local lines, perLine = IconLines(#entries, width, size)
    -- The row's height was set at build, so a wider window can't grow the icons past it
    size = min(size, Even((height - (lines - 1) * LARGE_ICON_GAP) / lines))
    local step = size + LARGE_ICON_GAP
    for index, entry in ipairs(entries) do
        local line = floor((index - 1) / perLine)
        local inLine = min(perLine, #entries - line * perLine)
        local left = pixel.ToPixelGrid((width - (inLine * step - LARGE_ICON_GAP)) / 2 + size / 2)
        buttonIndex = buttonIndex + 1
        PlaceButton(self, AcquireButton(self, buttonIndex), entry, size, left + (index - 1) % perLine * step, -(line * step + size / 2))
    end
    return buttonIndex
end

function TalentTreeMixin:Layout()
    local width, height = self:GetWidth(), self:GetHeight()
    if not width or width <= 0 or not self._data then return end

    local buttonIndex, lineIndex = 0, 0
    local row = SectionRow(self._data, self._section)
    if LARGE_SECTIONS[self._section] then
        buttonIndex = LayoutLarge(self, row[1].entries, width, height, FitCell(self._data, width), buttonIndex)
        for i = buttonIndex + 1, #self.buttons do
            self.buttons[i]:Hide()
        end
        for i = 1, #self.lines do
            self.lines[i]:Hide()
        end
        return
    end
    local _, rowH = RowSize(row)
    -- The row's height was set at build, so a resize since can't grow the icons past it
    local cell = max(MIN_CELL, min(FitCell(self._data, width), floor(height / max(rowH, 1))))
    buttonIndex, lineIndex = LayoutRow(self, row, width, 0, cell, Even(cell * ICON_SHARE), buttonIndex, lineIndex)

    for i = buttonIndex + 1, #self.buttons do
        self.buttons[i]:Hide()
    end
    for i = lineIndex + 1, #self.lines do
        self.lines[i]:Hide()
    end
end

-- Pool --

---@param parent Frame
---@param _ any unused
---@param config KajiGUITalentTreeConfig
function TalentTreeMixin:OnAcquire(parent, _, config)
    self:SetParent(parent)
    self:ClearAllPoints()
    self._data = config.specID and Kaji.GetTalentTreeData(config.specID)
    self._entries = config.entries
    self._onChange = config.onChange
    self._section = config.section or 'main'
    self:SetScript('OnSizeChanged', self.Layout)
    self:Show()
    self:Layout()
end

function TalentTreeMixin:OnRelease()
    self:SetScript('OnSizeChanged', nil)
    self._data, self._entries, self._onChange = nil, nil, nil
    for _, button in ipairs(self.buttons) do
        button:Hide()
    end
    for _, line in ipairs(self.lines) do
        line:Hide()
    end
end

Kaji:RegisterWidgetType(WIDGET_TYPE, function(gui)
    ---@type KajiGUITalentTree
    local frame = CreateFrame('Frame', nil, gui._poolHost)
    frame.gui = gui
    frame.buttons = {}
    frame.lines = {}
    return Mixin(frame, TalentTreeMixin)
end)

-- Create --

---@param parent Frame
---@param label? string
---@param config KajiGUITalentTreeConfig
---@return KajiGUITalentTree
function InstanceMixin:CreateTalentTree(parent, label, config)
    return self:BuildWidget(WIDGET_TYPE, parent, label, config)
end

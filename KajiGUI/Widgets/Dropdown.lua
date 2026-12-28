---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local AcquireItemAction = Kaji.DropdownItems.AcquireItemAction
local AcquireItemButton = Kaji.DropdownItems.AcquireItemButton
local ReleaseItemButton = Kaji.DropdownItems.ReleaseItemButton
local TEXT_RIGHT_INSET = Kaji.DropdownItems.TEXT_RIGHT_INSET
local PaintItemSwatch = Kaji.DropdownItems.PaintItemSwatch
local CreateSwatch = Kaji.DropdownItems.CreateSwatch
local ACTION_SIZE = Kaji.DropdownItems.ACTION_SIZE
local HideSwatch = Kaji.DropdownItems.HideSwatch
local IsMediaKey = Kaji.DropdownItems.IsMediaKey
local ShowSwatch = Kaji.DropdownItems.ShowSwatch
local Smooth = Core.Animations.Smooth
local Animations = Core.Animations
local LSM = Core.Libs.LSM
local L = Core.L

--[[
# Dropdown

A dropdown with search, font and media previews and colored options. The callback runs once the
list has closed, so one that rebuilds the page never cuts the close short

## Example

row:Dropdown(L['Font'], {
    media = 'font', -- 'font', 'statusbar', 'spark', 'sound', 'border' or 'background'
    options = { -- key to text, a list of texts or a list of these, in front of the media
        { value = 'None', text = L['None'] },
        {
            value = 'Custom',
            text = L['Custom'],
            color = { 1, 0.8, 0 }, -- The option's text, the selected one gets an accent dot too
            valueColor = { 1, 0.8, 0 }, -- The chosen value on the closed button only
            indicator = 'C', -- A letter at the right end, in place of the selected dot
            tooltip = L['Pick your own'],
            spellID = spellID, -- The spell's tooltip beside the list
        },
    },
    value = db.FontFace,
    callback = function(value)
        db.FontFace = value
    end,
    searchable = true,
    multiSelect = false, -- value is then a list and the list stays open on click
    accentColor = theme.accent,
    bgColor = theme.bgMedium,
    tooltip = L['The font of every text'],
    notice = { level = 'warning', text = L['Missing font'] },
    mixed = { { name = 'Display 1', value = 'Expressway' }, { name = 'Display 2', value = 'Arial' } },
    itemActions = function(value) -- Icon buttons on each option
        return {
            {
                icon = iconPath,
                tooltip = L['Play'],
                tooltipText = L['Plays the sound'],
                disabled = false,
                color = theme.textSecondary,
                rotation = 0,
                keepOpen = true,
                onClick = function(value) end,
            },
        }
    end,
})
]]

local IsMouseButtonDown = IsMouseButtonDown
local CreateFrame = CreateFrame
local strlower = string.lower
local tconcat = table.concat
local tinsert = table.insert
local tremove = table.remove
local strfind = string.find
local tostring = tostring
local UIParent = UIParent
local sort = table.sort
local wipe = table.wipe
local ipairs = ipairs
local min = math.min
local Mixin = Mixin
local pairs = pairs
local PI = math.pi
local next = next
local type = type

local After = C_Timer.After

local WIDGET_TYPE = 'Dropdown'
local FIELD_OFFSET = -14 -- Under the label
local HEADER_INDENT = 10
local MAX_DROPDOWN_HEIGHT = 400
local SCROLLBAR_WIDTH = 12 -- The shared scrollbar's default
local ARROW_SIZE = 16
local SWATCH_GAP = 8 -- Between the name and the swatch
local SWATCH_REST_ALPHA = 0.6 -- Full on hover
local ACTION_GAP = 6

-- Every sound list plays an option without picking it, the list stays open to try the next
---@type KajiGUIDropdownItemAction[]
local SOUND_ACTIONS = {
    {
        icon = Core.Media.SoundIcon,
        keepOpen = true,
        onClick = function(value) Core:PlaySafeSound(value) end,
    },
}
-- Core files load before the saved language is applied
Core:OnLanguageSet(function()
    SOUND_ACTIONS[1].tooltip = L['Play']
end)

---@param value any
---@return KajiGUIDropdownItemAction[]?
local function SoundActions(value)
    if value ~= 'None' then
        return SOUND_ACTIONS
    end
end

-- One shared watcher closes whichever dropdown is open when you click outside it
local mouseChecker = CreateFrame('Frame', nil, UIParent)
mouseChecker:Hide()
mouseChecker:SetScript('OnUpdate', function(self)
    local dropdown = self.activeDropdown
    if not dropdown then
        self:Hide()
        return
    end
    local isDown = IsMouseButtonDown('LeftButton')
    if self.wasMouseDown and not isDown then
        local list, button = dropdown._dropdownList, dropdown._dropdownButton
        if list and button and not list:IsMouseOver() and not button:IsMouseOver() then
            if dropdown._closeDropdown then
                dropdown._closeDropdown()
            end
        end
    end
    self.wasMouseDown = isDown
end)

---@class KajiGUIDropdownMixin
local DropdownMixin = {}

-- Options --

-- The options as lookups by key and a list of keys in order
local function NormalizeOptions(row, options)
    row._normalizedOptions = {}
    row._optionColors = {}
    row._valueColors = {}
    row._optionTooltips = {}
    row._optionSpells = {}
    row._optionIndicators = {}
    row._optionHeaders = {}
    row._optionActions = {}
    row._optionFonts = {}
    row._orderedKeys = nil
    if type(options) ~= 'table' then return end

    if options[1] and type(options[1]) == 'table' and (options[1].value or options[1].key) then
        row._orderedKeys = {}
        for _, opt in ipairs(options) do
            local optKey = opt.value or opt.key
            row._normalizedOptions[optKey] = opt.text
            if opt.color then
                row._optionColors[optKey] = opt.color
            end
            -- Colors the value on the closed button only, not the open list's
            if opt.valueColor then
                row._valueColors[optKey] = opt.valueColor
            end
            if opt.tooltip then
                row._optionTooltips[optKey] = opt.tooltip
            end
            if opt.spellID then
                row._optionSpells[optKey] = opt.spellID
            end
            if opt.indicator then
                row._optionIndicators[optKey] = opt.indicator
            end
            if opt.header then
                row._optionHeaders[optKey] = true
            end
            if opt.action then
                row._optionActions[optKey] = true
            end
            if opt.font then
                row._optionFonts[optKey] = opt.font
            end
            tinsert(row._orderedKeys, optKey)
        end
    elseif options[1] ~= nil and type(options[1]) == 'string' then
        for _, v in ipairs(options) do
            row._normalizedOptions[v] = v
        end
    else
        for k, v in pairs(options) do
            row._normalizedOptions[k] = v
        end
    end
end

-- Rebuilds the membership lookup a multi-select uses, from its array of chosen values
local function RebuildSelectedSet(row)
    local set = {}
    if row._multiSelect and type(row._currentValue) == 'table' then
        for _, value in ipairs(row._currentValue) do
            set[value] = true
        end
    end
    row._selectedSet = set
end

-- True when a value is part of the current selection, whichever mode the dropdown is in
local function IsValueSelected(row, value)
    if row._multiSelect then
        return row._selectedSet ~= nil and row._selectedSet[value] == true
    end
    return row._currentValue == value
end

-- Value --

---In multi-select value is a list of picks, kept in the order the caller built
---@param value any
function DropdownMixin:SetValue(value)
    self._currentValue = value
    RebuildSelectedSet(self)
    self._applySelected(value)
    for _, btn in ipairs(self._itemButtons) do
        if btn._updateState then
            btn._updateState()
        end
    end
end

function DropdownMixin:GetValue()
    return self._currentValue
end

---The clickable field under the label, for lining other widgets up with it
---@return Button
function DropdownMixin:GetField()
    return self._dropdownButton
end

---@param enabled boolean
function DropdownMixin:SetEnabled(enabled)
    if enabled then
        self.dropdown:Enable()
        self.dropdown:SetAlpha(1)
        self.label:SetAlpha(1)
    else
        self.dropdown:Disable()
        self.dropdown:SetAlpha(0.5)
        self.label:SetAlpha(0.5)
        if self._isOpen then
            self._closeDropdown()
        end
    end
    self._paintGlow()
end

---@param newOptions table
function DropdownMixin:SetOptions(newOptions)
    NormalizeOptions(self, newOptions)
    if self._itemsCreated then
        self._createItemButtons()
        if self._isOpen then
            self._updateScroll()
        end
    end
end

-- Pool --

-- Media mode lists LSM's options sorted, given ones like an inherit entry first
-- HashTable is nil until something registers under the type, custom ones included
---@param mediaType? string
---@param options? table
---@return table? options
local function ResolveMediaOptions(mediaType, options)
    local mediaHash = mediaType and LSM and LSM:HashTable(mediaType)
    if not mediaHash then
        return options
    end

    local names = {}
    for name in pairs(mediaHash) do
        names[#names + 1] = name
    end
    sort(names, function(a, b) return strlower(a) < strlower(b) end)

    local merged = {}
    if options then
        for _, opt in ipairs(options) do
            merged[#merged + 1] = opt
        end
    end
    for _, name in ipairs(names) do
        merged[#merged + 1] = { value = name, text = name }
    end
    return merged
end

Kaji:RegisterWidgetType(WIDGET_TYPE, function(gui)
    local theme = gui.theme
    gui._dropdownPool = gui._dropdownPool or {}

    ---@type KajiGUIDropdown
    local row = CreateFrame('Frame', nil, gui._poolHost)
    row:NCSetHeight(34)
    row.gui = gui
    -- Defaults only, OnAcquire decides these per use
    row._isFontPreview = false
    row._isStatusbarPreview = false
    row._searchable = false
    -- A copy per row, as the upvalues below hold this table and OnAcquire writes into it
    row._accentColor = { theme.accent[1], theme.accent[2], theme.accent[3], theme.accent[4] or 1 }
    row._bgColor = { theme.bgMedium[1], theme.bgMedium[2], theme.bgMedium[3] }

    local label = row:CreateFontString(nil, 'OVERLAY')
    label:NCSetPoint('TOPLEFT', row, 'TOPLEFT', 0, 1)
    label:SetJustifyH('LEFT')
    gui:ApplyFont(label, 'small')
    label:SetTextColor(theme.textSecondary[1], theme.textSecondary[2], theme.textSecondary[3], 1)
    row.label = label

    local dropdownButton = CreateFrame('Button', nil, row, 'BackdropTemplate')
    dropdownButton:NCSetHeight(theme.fieldHeight)
    -- Its fill is the row's bg table, which an override writes into
    gui:SetBackdrop(dropdownButton, { bg = row._bgColor, bgAlpha = 0.9, border = 'widgetBorder' })
    dropdownButton:NCDisablePixelSnap()

    local selectedBar = CreateSwatch(dropdownButton, ARROW_SIZE + theme.paddingSmall * 2, theme.fieldHeight)

    local accent = row._accentColor
    local bg = row._bgColor

    local selectedText = dropdownButton:CreateFontString(nil, 'OVERLAY')
    selectedText:NCSetPoint('LEFT', dropdownButton, 'LEFT', theme.paddingSmall, 0)
    selectedText:NCSetPoint('RIGHT', dropdownButton, 'RIGHT', -24, 0)
    selectedText:SetJustifyH('LEFT')
    selectedText:SetWordWrap(false)
    gui:ApplyFont(selectedText, 'normal')

    -- Plain text unless the caller passed its own accentColor
    local function PaintValue()
        local c = row._accentSource and accent or row.gui.theme.textPrimary
        selectedText:SetTextColor(c[1], c[2], c[3], c[4] or 1)
    end
    PaintValue()
    dropdownButton.selectedText = selectedText
    row._selectedText = selectedText

    local arrow = dropdownButton:CreateTexture(nil, 'ARTWORK')
    arrow:NCSetSize(ARROW_SIZE, ARROW_SIZE)
    arrow:NCSetPoint('RIGHT', dropdownButton, 'RIGHT', -theme.paddingSmall, 0)
    arrow:SetTexture(theme.stepperTexture)
    arrow:SetVertexColor(accent[1], accent[2], accent[3], accent[4] or 1)
    arrow:NCDisablePixelSnap()
    arrow:SetRotation(-PI / 2)
    dropdownButton.arrow = arrow

    NormalizeOptions(row)

    row._isOpen = false
    row._itemButtons = {}
    row._itemsCreated = false

    local startHeight, targetHeight = 0, 0
    local scrollHold = false
    local filteredKeys = {}
    local searchText = ''
    local firstVisibleKey = nil

    -- Every text path runs this, as a pooled button keeps its last owner's swatch
    local function FitSelectedSwatch(value)
        local swatched = row._isStatusbarPreview and IsMediaKey(row._mediaType, value)
        if swatched then
            ShowSwatch(selectedBar, row._mediaType, value)
        else
            HideSwatch(selectedBar)
        end
        selectedText:ClearAllPoints()
        selectedText:NCSetPoint('LEFT', dropdownButton, 'LEFT', theme.paddingSmall, 0)
        if swatched then
            selectedText:NCSetPoint('RIGHT', selectedBar._backing, 'LEFT', -SWATCH_GAP, 0)
        else
            selectedText:NCSetPoint('RIGHT', dropdownButton, 'RIGHT', -24, 0)
        end
    end

    local function ApplySelected(value)
        if row._multiSelect then
            -- Only a lone pick is named. Listing every one of them outgrew the button and the label
            -- reshuffled itself as the user toggled things on and off, so past one they collapse
            local count, firstName = 0, nil
            for _, key in ipairs(row._orderedKeys or {}) do
                if IsValueSelected(row, key) then
                    count = count + 1
                    firstName = firstName or row._normalizedOptions[key] or tostring(key)
                end
            end

            local text = L['Select...']
            if count == 1 then
                text = firstName
            elseif count > 1 then
                text = L['Multiple Selected']
            end

            selectedText:SetText(text)
            gui:ApplyFont(selectedText, 'normal')
            PaintValue()
            FitSelectedSwatch(nil)
            return
        end

        if row._normalizedOptions[value] then
            selectedText:SetText(row._normalizedOptions[value])
        else
            selectedText:SetText(value ~= nil and tostring(value) or L['Select...'])
        end

        local optionColor = (row._optionColors and row._optionColors[value]) or (row._valueColors and row._valueColors[value])
        if optionColor then
            selectedText:SetTextColor(optionColor.r or optionColor[1], optionColor.g or optionColor[2], optionColor.b or optionColor[3], 1)
        else
            PaintValue()
        end

        -- Always set, as a statusbar dropdown reused from a font one still needs its font back
        gui:ApplyFont(selectedText, 'normal', row._isFontPreview and value or row._optionFonts[value])

        FitSelectedSwatch(value)
    end
    row._applySelected = ApplySelected
    -- A value as the list names it, for the mixed tooltip
    -- A multi-select value names each pick
    row._describeValue = function(value)
        if type(value) ~= 'table' then
            return value ~= nil and (row._normalizedOptions[value] or tostring(value)) or L['None']
        end
        local names = {}
        for i, key in ipairs(value) do
            names[i] = row._normalizedOptions[key] or tostring(key)
        end
        return #names > 0 and tconcat(names, ', ') or L['None']
    end

    local dropdownList, restylePopup = gui:CreatePopupFrame(row)
    dropdownList:NCSetHeight(1)
    restylePopup()
    dropdownList:SetFrameStrata('FULLSCREEN_DIALOG')
    -- Always on, as it also cuts off the list's shadow, which would fall over the field's glow
    dropdownList:SetClipsChildren(true)
    dropdownList:Hide()

    local scrollFrame = CreateFrame('ScrollFrame', nil, dropdownList)
    scrollFrame:NCSetPoint('TOPLEFT', dropdownList, 'TOPLEFT', 0, 0)
    scrollFrame:NCSetPoint('BOTTOMRIGHT', dropdownList, 'BOTTOMRIGHT', 0, 0)

    local scrollChild = CreateFrame('Frame', nil, scrollFrame)
    scrollFrame:SetScrollChild(scrollChild)

    local searchBox, emptyLabel
    local scrollbar

    local function EnsureScrollbar()
        if scrollbar then return end
        scrollbar = gui:CreateScrollbar(scrollFrame, { scrollStep = theme.popupRowHeight })
        -- A drag on the thumb isn't a click outside the list
        scrollbar:HookScript('OnMouseDown', function(_, button)
            if button == 'LeftButton' then
                scrollHold = true
            end
        end)
        scrollbar:HookScript('OnMouseUp', function(_, button)
            if button == 'LeftButton' then
                After(0.1, function()
                    scrollHold = false
                end)
            end
        end)
    end

    local animGroup = dropdownList:CreateAnimationGroup()
    animGroup:CreateAnimation('Animation'):SetDuration(theme.animDuration)

    local arrowAnimGroup = arrow:CreateAnimationGroup()
    local arrowRotation = arrowAnimGroup:CreateAnimation('Rotation')
    arrowRotation:SetDuration(theme.animDuration)
    arrowRotation:SetOrigin('CENTER', 0, 0)
    arrowRotation:SetSmoothing('IN_OUT')
    arrowAnimGroup:SetScript('OnFinished', function() arrow:SetRotation(row._isOpen and 0 or -PI / 2) end)

    local SetBorderHover, SetBorderHoverSync = Animations:CreateHoverColorAnimator(dropdownButton,
        function(r, g, b, a) dropdownButton:SetBackdropBorderColor(r, g, b, a) end,
        theme.widgetBorder, accent, theme.animDuration)

    -- Hover level even when open, as full strength over the open list was too much
    local fieldGlow = gui:CreateFrameGlow(dropdownButton, gui.theme.glowReach, row)
    local listShown = false -- Until it has slid shut, _isOpen ends as that starts
    local fieldLit = false
    local function PaintFieldGlow()
        local lit = dropdownButton:IsEnabled() and (listShown or row._hovered == true)
        gui:SetFrameGlow(fieldGlow, lit and Kaji.GLOW_HOVER or 0, accent)
        -- Only on a change, as each call starts the fade again
        if lit ~= fieldLit then
            fieldLit = lit
            SetBorderHover(lit)
        end
    end
    row._paintGlow = PaintFieldGlow

    -- Without the fade, which stops halfway on a hidden field
    local function SettleBorder()
        local edge = fieldLit and accent or theme.widgetBorder
        SetBorderHoverSync(edge[1], edge[2], edge[3], edge[4] or 1)
        dropdownButton:SetBackdropBorderColor(edge[1], edge[2], edge[3], edge[4] or 1)
    end

    local function CloseDropdown(instant)
        if scrollHold then return end
        if not row._isOpen then return end
        row._isOpen = false

        if instant then
            dropdownList:NCSetHeight(1)
            dropdownList:Hide()
            if dropdownList._logicalParent then
                dropdownList:SetParent(dropdownList._logicalParent)
                dropdownList._logicalParent = nil
            end
            arrow:SetRotation(-PI / 2)
            animGroup:Stop()
            arrowAnimGroup:Stop()
        else
            startHeight = dropdownList:GetHeight()
            targetHeight = 1
            arrowAnimGroup:Stop()
            arrowRotation:SetRadians(-PI / 2)
            arrowAnimGroup:Play()
            animGroup:Stop()
            animGroup:Play()
        end

        if mouseChecker.activeDropdown == row then
            mouseChecker.activeDropdown = nil
            mouseChecker:Hide()
        end
        if gui._activeDropdown == dropdownButton then
            gui._activeDropdown = nil
        end
    end
    row._closeDropdown = CloseDropdown

    local function UpdateScroll()
        local contentHeight = scrollChild:GetHeight()
        local scrollFrameHeight = scrollFrame:GetHeight()
        local needsScrollbar = contentHeight > scrollFrameHeight and scrollFrameHeight > 0

        if needsScrollbar then
            EnsureScrollbar()
            scrollbar:UpdateVisibility(contentHeight, scrollFrameHeight)
            scrollbar:SetValue(0)
            scrollFrame:NCSetPoint('BOTTOMRIGHT', dropdownList, 'BOTTOMRIGHT', 1 - SCROLLBAR_WIDTH, 0)
        else
            if scrollbar then
                scrollbar:UpdateVisibility(0, 0)
            end
            scrollFrame:SetVerticalScroll(0)
            scrollFrame:NCSetPoint('BOTTOMRIGHT', dropdownList, 'BOTTOMRIGHT', 0, 0)
        end

        scrollChild:NCSetWidth(scrollFrame:GetWidth())
        for _, btn in ipairs(row._itemButtons) do
            btn:ClearAllPoints()
            btn:NCSetPoint('TOPLEFT', scrollChild, 'TOPLEFT', 0, -(btn._index - 1) * theme.popupRowHeight)
            btn:NCSetPoint('RIGHT', scrollChild, 'RIGHT', 0, 0)
        end
    end
    row._updateScroll = UpdateScroll

    animGroup:SetScript('OnUpdate', function(anim)
        local progress = anim:GetProgress() or 0
        local smooth = Smooth(progress)
        local newHeight = startHeight + (targetHeight - startHeight) * smooth
        dropdownList:NCSetHeight(newHeight)
    end)

    -- The callback waits for this, as run at once it could rebuild the dropdown mid-close
    animGroup:SetScript('OnFinished', function()
        dropdownList:NCSetHeight(targetHeight)
        if not row._isOpen then
            dropdownList:Hide()
            if dropdownList._logicalParent then
                dropdownList:SetParent(dropdownList._logicalParent)
                dropdownList._logicalParent = nil
            end
            if row._hasPending then
                local value = row._pendingValue
                row._hasPending, row._pendingValue = false, nil
                Kaji.ClearMixed(row)
                Core:SafeCall(row._callback, value)
            end
        end
    end)

    local function BuildFilteredKeys()
        wipe(filteredKeys)
        firstVisibleKey = nil

        local sortedKeys
        if row._orderedKeys then
            sortedKeys = row._orderedKeys
        else
            sortedKeys = {}
            for k in pairs(row._normalizedOptions) do
                tinsert(sortedKeys, k)
            end
            sort(sortedKeys, function(a, b) return tostring(a) < tostring(b) end)
        end

        local searchLower = strlower(tostring(searchText or ''))
        for _, key in ipairs(sortedKeys) do
            local haystack = strlower(tostring(row._normalizedOptions[key] or key or ''))
            if row._optionHeaders[key] then
                if searchLower == '' then
                    tinsert(filteredKeys, key)
                end
            elseif searchLower == '' or strfind(haystack, searchLower, 1, true) then
                tinsert(filteredKeys, key)
                if not firstVisibleKey then
                    firstVisibleKey = key
                end
            end
        end
    end

    local function SelectValue(value)
        if row._multiSelect then
            -- Toggling keeps the list open, so the callback fires now rather than being deferred to the
            -- close animation. A multi-select callback must therefore not rebuild its own widget
            local values = type(row._currentValue) == 'table' and row._currentValue or {}
            local removed = false

            for index, existing in ipairs(values) do
                if existing == value then
                    tremove(values, index)
                    removed = true
                    break
                end
            end
            if not removed then
                tinsert(values, value)
            end

            row._currentValue = values
            RebuildSelectedSet(row)
            ApplySelected(values)
            for _, btn in ipairs(row._itemButtons) do
                if btn._updateState then
                    btn._updateState()
                end
            end

            Kaji.ClearMixed(row)
            Core:SafeCall(row._callback, values)
            return
        end

        if not row._optionActions[value] then
            row._currentValue = value
            ApplySelected(value)
        end
        row._pendingValue = value
        row._hasPending = true
        CloseDropdown()
    end

    local function CreateItemButtons()
        for _, btn in ipairs(row._itemButtons) do
            ReleaseItemButton(gui, btn)
        end
        wipe(row._itemButtons)

        BuildFilteredKeys()
        local grouped = next(row._optionHeaders) ~= nil and (searchText or '') == ''

        for i, key in ipairs(filteredKeys) do
            local displayText = row._normalizedOptions[key]
            local btn = AcquireItemButton(gui, scrollChild)
            btn._itemValue = key
            btn._itemText = displayText
            btn._index = i
            btn._text:SetText(displayText or key)

            -- Each preview is set or cleared on every acquire, as a pooled button keeps the last one's
            gui:ApplyFont(btn._text, 'normal', row._isFontPreview and key or row._optionFonts[key])

            local swatched = row._isStatusbarPreview and IsMediaKey(row._mediaType, key)
            if swatched then
                ShowSwatch(btn._previewBar, row._mediaType, key)
            else
                HideSwatch(btn._previewBar)
            end

            local isHeader = row._optionHeaders[key]
            local optionColor = row._optionColors and row._optionColors[key]
            local letter = row._optionIndicators[key]
            gui:ApplyFont(btn._indicator, letter and 'normal' or 'large')
            btn._indicator:SetText(letter or '•')

            ---@param instant? boolean
            local function UpdateItemState(instant)
                local isSelected = IsValueSelected(row, btn._itemValue)
                btn._swatchRest = isSelected and 1 or SWATCH_REST_ALPHA
                gui:SetRowSelection(btn, isSelected and 1 or 0, btn.selection.hoverTo, instant)
                PaintItemSwatch(btn)
                local indicatorColor = isSelected and accent or theme.textSecondary
                btn._indicator:SetTextColor(indicatorColor[1], indicatorColor[2], indicatorColor[3], 1)
                btn._indicator:SetShown(isSelected or letter ~= nil)

                if optionColor then
                    btn._text:SetTextColor(optionColor.r or optionColor[1], optionColor.g or optionColor[2], optionColor.b or optionColor[3], isSelected and 1 or 0.7)
                elseif isSelected then
                    btn._text:SetTextColor(accent[1], accent[2], accent[3], accent[4] or 1)
                else
                    btn._text:SetTextColor(theme.textSecondary[1], theme.textSecondary[2], theme.textSecondary[3], 1)
                end
            end
            if isHeader then
                btn._indicator:Hide()
                btn._text:SetTextColor(accent[1], accent[2], accent[3], accent[4] or 1)
            else
                btn._updateState = UpdateItemState
                UpdateItemState(true)

                btn:SetScript('OnClick', function() SelectValue(btn._itemValue) end)
                btn:SetScript('OnEnter', function(self)
                    gui:SetRowSelection(self, self.selection.litTo, 1)
                    self._text:SetTextColor(theme.textPrimary[1], theme.textPrimary[2], theme.textPrimary[3], 1)
                    local tooltip = row._optionTooltips[self._itemValue]
                    local spellID = row._optionSpells[self._itemValue]
                    if spellID then
                        -- Beside the list rather than over it, level with the hovered option
                        local list = row._dropdownList
                        GameTooltip:SetOwner(self, 'ANCHOR_NONE')
                        GameTooltip:ClearAllPoints()
                        GameTooltip:SetPoint('TOPLEFT', self, 'TOPRIGHT', (list:GetRight() or 0) - (self:GetRight() or 0) + 2, 0)
                        GameTooltip:SetSpellByID(spellID)
                        GameTooltip:Show()
                    -- A name cut short by its swatch or actions shows in full, even without a tooltip
                    elseif tooltip or self._text:IsTruncated() then
                        Kaji.AnchorTooltip(self)
                        GameTooltip:ClearLines()
                        GameTooltip:AddLine(self._itemText or self._itemValue, accent[1], accent[2], accent[3], false)
                        if tooltip then
                            GameTooltip:AddLine(tooltip, theme.textSecondary[1], theme.textSecondary[2], theme.textSecondary[3], true)
                        end
                        GameTooltip:Show()
                    end
                end)
                btn:SetScript('OnLeave', function(self)
                    gui:SetRowSelection(self, self.selection.litTo, 0)
                    UpdateItemState()
                    GameTooltip:Hide()
                end)
            end

            -- Actions keep the right edge and the selected dot sits left of them, so an unselected
            -- row leaves no gap between its actions and the edge
            local actions = row._itemActions and row._itemActions(key)
            local actionCount = actions and #actions or 0
            local actionsWidth = actionCount * (ACTION_SIZE + ACTION_GAP)
            btn._indicator:ClearAllPoints()
            btn._indicator:NCSetPoint('RIGHT', btn, 'RIGHT', -theme.popupTextInset - actionsWidth, 0)
            for j = 1, actionCount do
                local def = actions[j]
                local action = AcquireItemAction(gui, btn, j)
                action.icon:SetTexture(def.icon)
                action.icon:SetRotation(def.rotation or 0)
                action:SetRestColor(def.color)
                -- A disabled one still shows its tooltip
                action:SetEnabled(not def.disabled)
                gui:SetTooltip(action, def.tooltip, def.tooltipText)
                action._onClick = function()
                    if not def.keepOpen then
                        CloseDropdown()
                    end
                    Core:SafeCall(def.onClick, key)
                end
                action:ClearAllPoints()
                action:NCSetPoint('RIGHT', btn, 'RIGHT', -theme.popupTextInset - (actionCount - j) * (ACTION_SIZE + ACTION_GAP), 0)
                action:Show()
            end
            btn._text:ClearAllPoints()
            btn._text:NCSetPoint('LEFT', btn, 'LEFT', theme.popupTextInset + (grouped and not isHeader and HEADER_INDENT or 0), 0)
            if swatched then
                btn._text:NCSetPoint('RIGHT', btn._previewBar._backing, 'LEFT', -SWATCH_GAP, 0)
            else
                btn._text:NCSetPoint('RIGHT', btn, 'RIGHT', -TEXT_RIGHT_INSET - actionsWidth, 0)
            end

            btn:NCSetPoint('TOPLEFT', scrollChild, 'TOPLEFT', 0, -(i - 1) * theme.popupRowHeight)
            btn:NCSetPoint('RIGHT', scrollChild, 'RIGHT', 0, 0)
            tinsert(row._itemButtons, btn)
        end

        if emptyLabel then
            emptyLabel:SetShown(#filteredKeys == 0)
        end
        scrollChild:NCSetHeight(#filteredKeys > 0 and (#filteredKeys * theme.popupRowHeight) or theme.popupRowHeight)
        row._itemsCreated = true
    end
    row._createItemButtons = CreateItemButtons

    -- Always built and shown only when searchable, so a reused dropdown never lacks a search box
    do
        searchBox = gui:CreateSearchBox(dropdownList, {
            onChanged = function(text)
                searchText = text
                -- Clearing it while closed only resets the filter
                if row._isOpen then
                    CreateItemButtons()
                    UpdateScroll()
                end
            end,
            onEnter = function()
                if firstVisibleKey ~= nil then
                    SelectValue(firstVisibleKey)
                else
                    CloseDropdown()
                end
            end,
            onEscape = function() CloseDropdown() end,
        })
        -- Clear of the scrollbar running down the list's right edge
        searchBox:NCSetPoint('TOPLEFT', dropdownList, 'TOPLEFT', 0, 0)
        searchBox:NCSetPoint('TOPRIGHT', dropdownList, 'TOPRIGHT', -SCROLLBAR_WIDTH, 0)
        searchBox:Hide()

        emptyLabel = scrollChild:CreateFontString(nil, 'OVERLAY')
        emptyLabel:NCSetPoint('TOPLEFT', scrollChild, 'TOPLEFT', 8, 0)
        emptyLabel:NCSetPoint('TOPRIGHT', scrollChild, 'TOPRIGHT', -8, 0)
        emptyLabel:NCSetHeight(theme.popupRowHeight)
        emptyLabel:SetJustifyH('LEFT')
        gui:ApplyFont(emptyLabel, 'normal')
        emptyLabel:SetText(L['No matches found'])
        emptyLabel:SetTextColor(theme.textSecondary[1], theme.textSecondary[2], theme.textSecondary[3], 1)
        emptyLabel:Hide()
    end

    local function ToggleDropdown()
        if row._isOpen then
            CloseDropdown()
            return
        end

        dropdownList._logicalParent = dropdownList:GetParent()
        dropdownList:SetParent(gui.overlay)
        dropdownList:SetFrameStrata('FULLSCREEN_DIALOG')
        dropdownList:ClearAllPoints()
        dropdownList:NCSetPoint('TOPLEFT', dropdownButton, 'BOTTOMLEFT', 0, -2)

        if row._searchable then
            searchBox:Show()
        end

        CreateItemButtons()
        local extraHeight = row._searchable and gui:SearchBoxHeight() or 0
        local contentHeight = (#filteredKeys > 0 and (#filteredKeys * theme.popupRowHeight) or theme.popupRowHeight) + extraHeight
        local maxHeight = min(contentHeight, MAX_DROPDOWN_HEIGHT)
        local needsScrollbar = contentHeight > MAX_DROPDOWN_HEIGHT

        startHeight = 1
        targetHeight = maxHeight

        local buttonWidth = dropdownButton:GetWidth()
        if buttonWidth and buttonWidth > 0 then
            dropdownList:NCSetWidth(buttonWidth)
            scrollChild:NCSetWidth(buttonWidth - (needsScrollbar and SCROLLBAR_WIDTH or 0))
        end

        if needsScrollbar then
            EnsureScrollbar()
        end
        if scrollbar then
            scrollbar:UpdateVisibility(contentHeight, maxHeight)
            scrollbar:SetValue(0)
        end

        -- A ScrollFrame keeps its offset when its child shrinks, so it starts at the top
        -- Or a pooled dropdown that scrolled a long list opens a short one empty
        scrollFrame:SetVerticalScroll(0)

        dropdownList:NCSetHeight(targetHeight)
        dropdownList:Show()
        dropdownList:NCSetHeight(startHeight)
        row._isOpen, listShown = true, true
        PaintFieldGlow()

        if gui._activeDropdown and gui._activeDropdown ~= dropdownButton then
            if gui._activeDropdown.closeDropdown then
                gui._activeDropdown.closeDropdown()
            end
        end
        gui._activeDropdown = dropdownButton

        arrowAnimGroup:Stop()
        arrowRotation:SetRadians(PI / 2)
        arrowAnimGroup:Play()
        animGroup:Play()

        mouseChecker.activeDropdown = row
        mouseChecker.wasMouseDown = false
        mouseChecker:Show()

        if row._searchable then
            After(0, function()
                if row._isOpen and searchBox:IsShown() then
                    searchBox.editBox:SetFocus()
                    searchBox.editBox:HighlightText(0, 0)
                end
            end)
        end
    end

    dropdownButton:SetScript('OnClick', ToggleDropdown)
    dropdownButton:SetScript('OnEnter', function()
        row._hovered = true
        PaintFieldGlow()
        if not row._isOpen then
            Kaji.ShowTooltip(row)
        end
    end)
    dropdownButton:SetScript('OnLeave', function()
        row._hovered = false
        PaintFieldGlow()
        Kaji.HideTooltip()
    end)

    -- Re-anchors the list contents for the searchable / plain layouts. Called per acquire
    -- because the search strip changes where the scroll area starts
    row._applySearchLayout = function()
        scrollFrame:ClearAllPoints()
        scrollFrame:NCSetPoint('TOPLEFT', dropdownList, 'TOPLEFT', 0,
            row._searchable and -gui:SearchBoxHeight() or 0)
        scrollFrame:NCSetPoint('BOTTOMRIGHT', dropdownList, 'BOTTOMRIGHT', 0, 0)
        searchBox:Hide()
        if emptyLabel then
            emptyLabel:Hide()
        end
    end

    -- The placeholder is not a font name and it is the one OnAcquire path that never
    -- reaches ApplySelected, so it restores the theme font itself
    row._setSelectedPlaceholder = function()
        selectedText:SetText(L['Select...'])
        gui:ApplyFont(selectedText, 'normal')
        PaintValue()
        FitSelectedSwatch(nil)
    end

    dropdownList:SetScript('OnHide', function()
        row._isOpen, listShown = false, false
        PaintFieldGlow()
        if not dropdownButton:IsVisible() then
            SettleBorder()
        end
        -- Focus first, so the cleared box shows its placeholder
        searchBox.editBox:ClearFocus()
        searchBox:Clear()
        searchBox:Hide()
        if emptyLabel then
            emptyLabel:Hide()
        end
    end)

    dropdownButton:SetScript('OnHide', function()
        CloseDropdown(true)
        row._hovered = false
        PaintFieldGlow()
        SettleBorder()
        if gui._activeDropdown == dropdownButton then
            gui._activeDropdown = nil
        end
    end)

    dropdownButton.closeDropdown = CloseDropdown
    row._dropdownList = dropdownList
    row._dropdownButton = dropdownButton
    row.dropdown = dropdownButton
    row._selectedTextRegion = selectedText

    -- Dropdown paints its chrome directly rather than through gui:SetBackdrop, so the
    -- re-tint is written once here and replayed by UpdateColors
    row._restyle = function()
        local active = row.gui.theme
        local accentSource = row._accentSource or active.accent
        accent[1], accent[2], accent[3], accent[4] = accentSource[1], accentSource[2], accentSource[3], accentSource[4] or 1
        local bgSource = row._bgSource or active.bgMedium
        bg[1], bg[2], bg[3] = bgSource[1], bgSource[2], bgSource[3]

        Kaji.RefreshBackdrop(dropdownButton)
        restylePopup(bg)
        PaintFieldGlow()
        row.label:SetTextColor(active.textSecondary[1], active.textSecondary[2], active.textSecondary[3], 1)

        if emptyLabel then
            emptyLabel:SetTextColor(active.textSecondary[1], active.textSecondary[2], active.textSecondary[3], 1)
        end

        arrow:SetVertexColor(active.textSecondary[1], active.textSecondary[2], active.textSecondary[3], 1)
        SettleBorder()

        -- Repaint the selection so its own option color (or the accent default) follows
        if row._currentValue ~= nil then
            row._applySelected(row._currentValue)
        end
    end

    ---Hands every live item button back to the shared pool
    row._releaseItemButtons = function()
        for _, btn in ipairs(row._itemButtons) do
            ReleaseItemButton(row.gui, btn)
        end
        wipe(row._itemButtons)
        row._itemsCreated = false
    end

    return Mixin(row, DropdownMixin)
end)

function DropdownMixin:ReleaseItemButtons()
    self._releaseItemButtons()
end

function DropdownMixin:UpdateColors()
    self._restyle()
    Kaji.PaintMixed(self, self.label)
end

---@param parent Frame
---@param labelText? string
---@param config table
function DropdownMixin:OnAcquire(parent, labelText, config)
    local mediaType = config.media
    local theme = self.gui.theme

    self:SetParent(parent)
    self:ClearAllPoints()
    local field = self:GetField()
    local offset = config.bare and 0 or FIELD_OFFSET
    self:NCSetHeight(config.bare and theme.fieldHeight or 34)
    field:NCSetPoint('TOPLEFT', self, 'TOPLEFT', 0, offset)
    field:NCSetPoint('TOPRIGHT', self, 'TOPRIGHT', 0, offset)

    self._mediaType = mediaType
    self._isFontPreview = mediaType == 'font'
    -- Every media type that is not a font or a sound previews as a texture swatch, so
    -- Custom types an addon registered (sparks, borders) get a preview too
    self._isStatusbarPreview = mediaType ~= nil and not self._isFontPreview and mediaType ~= 'sound'
    self._searchable = config.searchable == true
    self._multiSelect = config.multiSelect == true

    local source = config.accentColor or theme.accent
    local accent = self._accentColor
    accent[1], accent[2], accent[3], accent[4] = source[1], source[2], source[3], source[4] or 1
    self._accentSource = config.accentColor

    local bgSource = config.bgColor or theme.bgMedium
    local bg = self._bgColor
    bg[1], bg[2], bg[3] = bgSource[1], bgSource[2], bgSource[3]
    self._bgSource = config.bgColor

    self.label:SetText(labelText or '')
    self.gui:SetTooltip(self, labelText, config.tooltip)
    self.gui:SetNotice(self, self.label, config.notice)

    NormalizeOptions(self, ResolveMediaOptions(mediaType, config.options))
    self._applySearchLayout()

    -- Set before the callback is attached, so filling a reused dropdown isn't a pick
    -- Mixed has no one value, so it shows the empty pick until something is chosen
    Kaji.SetMixed(self, config.mixed, self._describeValue)
    local value = not config.mixed and config.value or nil
    self._callback = nil
    self._currentValue = value
    RebuildSelectedSet(self)
    if value ~= nil then
        self._applySelected(value)
    else
        self._setSelectedPlaceholder()
    end
    self._callback = config.callback
    self._itemActions = config.itemActions or (mediaType == 'sound' and SoundActions or nil)

    self:SetEnabled(true)
    self:SetAlpha(1)
    self:UpdateColors()
    self:Show()
end

function DropdownMixin:OnRelease()
    self._hovered = false
    -- Close first so the shared mouseChecker stops poking a reused widget's open list
    if self._closeDropdown then
        self._closeDropdown(true)
    end
    if mouseChecker.activeDropdown == self then
        mouseChecker.activeDropdown = nil
        mouseChecker:Hide()
    end
    if self.gui._activeDropdown == self._dropdownButton then
        self.gui._activeDropdown = nil
    end

    self:ReleaseItemButtons()

    self._callback = nil
    self._itemActions = nil
    self._currentValue = nil
    self._multiSelect = false
    self._accentSource = nil
    self._bgSource = nil
    self._selectedSet = nil
    self._mediaType = nil
    self._hasPending, self._pendingValue = false, nil
    self.label:SetText('')
    Kaji.ClearTooltip(self)
end

-- Create --

---@param parent Frame
---@param labelText? string
---@param config? KajiGUIDropdownConfig
---@return KajiGUIDropdown
function InstanceMixin:CreateDropdown(parent, labelText, config)
    return self:BuildWidget(WIDGET_TYPE, parent, labelText, config)
end

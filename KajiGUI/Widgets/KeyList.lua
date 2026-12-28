---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local Pixel = Core.Pixel
local ToPixelGrid = Pixel.ToPixelGrid

--[[
# KeyList

What the mouse and keys do, rows of keycaps right-aligned against their text under captions

## Example

local list = gui:CreateKeyList(parent, nil, {
    rows = {
        L['Selected Box'], -- A string is a caption
        { keys = { -90, 90 }, text = L['Nudge sideways'] }, -- A number is an arrow, in degrees
        { keys = { L['Ctrl'], L['RMB'] }, text = L['Reset'], when = function() return db.Reset end }, -- Dimmed while false
    },
    onLayout = function(width, height) card:NCSetSize(width, height) end, -- On every layout, a cold font takes two
})
list:UpdateStates() -- After what a when reads changed
]]

local CreateFrame = CreateFrame
local strupper = string.upper
local ceil = math.ceil
local ipairs = ipairs
local max = math.max
local rad = math.rad
local Mixin = Mixin
local type = type

local After = C_Timer.After

local WIDGET_TYPE = 'KeyList'
local ROW_GAP = 6
local KEY_SIZE = 16
local KEY_GAP = 2
local KEY_TEXT_INSET = 4
local KEY_ARROW_SIZE = 10

---@class KajiGUIKeyListMixin
local KeyListMixin = {}

-- Layout --

---Places every row and takes the size they need
function KeyListMixin:Layout()
    local cold = false
    local keyColumn = 0
    for _, row in ipairs(self.rows) do
        row.keysWidth = 0
        for index, keycap in ipairs(row.keycaps) do
            if not keycap._hasIcon then
                local textWidth = keycap.text:GetStringWidth()
                cold = cold or textWidth == 0
                keycap:NCSetWidth(max(KEY_SIZE, ToPixelGrid(textWidth) + KEY_TEXT_INSET * 2))
            end
            row.keysWidth = row.keysWidth + keycap:GetWidth() + (index > 1 and KEY_GAP or 0)
        end
        keyColumn = max(keyColumn, row.keysWidth)
    end

    local textLeft = keyColumn + ROW_GAP
    local textWidth, y = 0, 0
    for index, row in ipairs(self.rows) do
        row.label:ClearAllPoints()
        if row.isCaption then
            if index > 1 then
                y = y + ROW_GAP
            end
            row.label:SetWidth(0)
            row.label:NCSetPoint('TOPLEFT', self, 'TOPLEFT', 0, -y)
            y = y + ToPixelGrid(row.label:GetStringHeight()) + ROW_GAP
        else
            local x = keyColumn - row.keysWidth
            for _, keycap in ipairs(row.keycaps) do
                keycap:ClearAllPoints()
                keycap:NCSetPoint('TOPLEFT', self, 'TOPLEFT', x, -y)
                x = x + keycap:GetWidth() + KEY_GAP
            end

            row.label:SetWidth(0)
            local textHeight = row.label:GetStringHeight()
            row.label:NCSetPoint('TOPLEFT', self, 'TOPLEFT', textLeft, -(y + max(ToPixelGrid((KEY_SIZE - textHeight) / 2), 0)))
            textWidth = max(textWidth, row.label:GetStringWidth())
            y = y + max(KEY_SIZE, ToPixelGrid(textHeight)) + ROW_GAP
        end
    end

    local mult = Pixel.GetMult()
    self:NCSetSize(textLeft + ceil(textWidth / mult) * mult, y - ROW_GAP)
    if self._onLayout then
        self._onLayout(self:GetSize())
    end

    -- A cold font measures 0 on a fresh login's first pass, so lay out again once loaded
    if cold then
        local alive = Kaji.Generation(self)
        After(0, function()
            if not alive() then return end
            self:Layout()
        end)
    end
end

-- State --

---Dims each row whose when says no
function KeyListMixin:UpdateStates()
    local disabledAlpha = self.gui.theme.disabledAlpha
    for _, row in ipairs(self.rows) do
        local alpha = (not row.when or row.when()) and 1 or disabledAlpha
        row.label:SetAlpha(alpha)
        for _, keycap in ipairs(row.keycaps) do
            keycap:SetAlpha(alpha)
        end
    end
end

function KeyListMixin:UpdateColors()
    local theme = self.gui.theme
    for _, row in ipairs(self.rows) do
        local color = row.isCaption and theme.textMuted or theme.textSecondary
        row.label:SetTextColor(color[1], color[2], color[3], 1)
    end
end

-- Pool --

---@param parent Frame
---@param _ any unused, a key list has no label
---@param config KajiGUIKeyListConfig
function KeyListMixin:OnAcquire(parent, _, config)
    local gui = self.gui
    local theme = gui.theme
    self:SetParent(parent)
    self:ClearAllPoints()
    self._onLayout = config.onLayout

    for index, entry in ipairs(config.rows) do
        local label = self.labels[index]
        if not label then
            label = self:CreateFontString(nil, 'OVERLAY')
            label:SetJustifyH('LEFT')
            self.labels[index] = label
        end

        local row = { label = label, keycaps = {}, keysWidth = 0 }
        if type(entry) == 'string' then
            row.isCaption = true
            gui:ApplyFont(label, 'small')
            label:SetText(strupper(entry))
        else
            row.when = entry.when
            gui:ApplyFont(label, 'normal')
            label:SetText(entry.text)
            for _, key in ipairs(entry.keys) do
                local isArrow = type(key) == 'number'
                local keycap = gui:CreateButton(self, isArrow and '' or strupper(key), {
                    width = KEY_SIZE,
                    height = KEY_SIZE,
                    fontSize = 'small',
                    bgColor = theme.bgDark,
                    -- Latched only for its accent label
                    selected = true,
                    selectionStyle = 'text',
                    image = isArrow and theme.stepperTexture or nil,
                    imageSize = KEY_ARROW_SIZE,
                    imageRotation = isArrow and rad(key) or nil,
                    imageColor = theme.accent,
                })
                -- A keycap, not a control, so it never takes the mouse
                keycap:EnableMouse(false)
                row.keycaps[#row.keycaps + 1] = keycap
            end
        end
        label:Show()
        self.rows[index] = row
    end

    self:Layout()
    self:UpdateStates()
    self:UpdateColors()
    self:Show()
end

function KeyListMixin:OnRelease()
    self._onLayout = nil
    for index, row in ipairs(self.rows) do
        self.gui:ReleaseAll(row.keycaps)
        row.label:SetText('')
        row.label:Hide()
        self.rows[index] = nil
    end
end

Kaji:RegisterWidgetType(WIDGET_TYPE, function(gui)
    ---@type KajiGUIKeyList
    local list = Mixin(CreateFrame('Frame', nil, gui._poolHost), KeyListMixin)
    list.gui = gui
    list.rows = {}
    list.labels = {}
    return list
end)

-- Create --

---@param parent Frame
---@param labelText? string unused
---@param config KajiGUIKeyListConfig
---@return KajiGUIKeyList
function InstanceMixin:CreateKeyList(parent, labelText, config)
    return self:BuildWidget(WIDGET_TYPE, parent, labelText, config)
end

---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local Animations = Core.Animations

--[[
# ColorPicker

A color swatch with a hex readout, opening Blizzard's color picker on click

## Example

row:ColorPicker(L['Custom Color'], {
    value = db.Color,
    callback = function(r, g, b, a)
        db.Color = { r, g, b, a }
    end,
    hideHex = false, -- The swatch alone, for a narrow table column
    notice = { level = 'info', text = L['Only used in Custom mode'] },
    mixed = { { name = 'Display 1', value = { 1, 0, 0, 1 } }, { name = 'Display 2', value = { 0, 1, 0, 1 } } },
})
]]

local ColorPickerFrame = ColorPickerFrame
local CreateFrame = CreateFrame
local Mixin = Mixin

local After = C_Timer.After

local WIDGET_TYPE = 'ColorPicker'
-- Blizzard's picker reports every mouse move and a pick may rebuild the page each time
local THROTTLE_DELAY = 0.1

-- The mixed swatch waiting on the picker's Okay
---@type KajiGUIColorPicker?
local mixedPick
local okayHooked = false

---@class KajiGUIColorPickerMixin
local ColorPickerMixin = {}

-- Value --

---@param color number[]
function ColorPickerMixin:SetValue(color)
    local r, g, b, a = color[1], color[2], color[3], color[4] or 1
    local swatch = self.swatch
    swatch.r, swatch.g, swatch.b, swatch.a = r, g, b, a
    -- The fill is the user's color, so it is stored on the backdrop spec rather than
    -- resolved from the theme as UpdateColors does
    swatch._kajiBackdrop.bg = { r, g, b, a }
    swatch:SetBackdropColor(r, g, b, a)
    self.hexText:SetText('#' .. Core:RGBAToHex(r, g, b))
end

---A color picked in Blizzard's picker, handed to the callback once the throttle passes
---@param r number
---@param g number
---@param b number
---@param a? number
function ColorPickerMixin:Pick(r, g, b, a)
    Kaji.ClearMixed(self) -- A pick gives them all this color
    self._pendingColor = { r, g, b, a or 1 }
    self:SetValue(self._pendingColor)
    if self._flushScheduled then return end
    self._flushScheduled = true
    After(THROTTLE_DELAY, function()
        self._flushScheduled = false
        self:FlushColor()
    end)
end

---Hand over the latest pick now instead of waiting for the throttle
function ColorPickerMixin:FlushColor()
    local color = self._pendingColor
    if not color then return end
    self._pendingColor = nil
    Core:SafeCall(self._callback, color[1], color[2], color[3], color[4])
end

---@return number[]
function ColorPickerMixin:GetValue()
    local swatch = self.swatch
    return { swatch.r, swatch.g, swatch.b, swatch.a }
end

-- State --

---@param enabled boolean
function ColorPickerMixin:SetEnabled(enabled)
    self:SetAlpha(enabled and 1 or self.gui.theme.disabledAlpha)
    self.swatch:EnableMouse(enabled)
end

function ColorPickerMixin:UpdateColors()
    local theme = self.gui.theme
    Kaji.RefreshBackdrop(self.swatch)
    self.swatchBg:SetTexture(theme.colorSwatchTexture)
    self.label:SetTextColor(theme.textSecondary[1], theme.textSecondary[2], theme.textSecondary[3], 1)
    self.hexText:SetTextColor(theme.textSecondary[1], theme.textSecondary[2], theme.textSecondary[3], 1)
    self._syncBorder(theme.widgetBorder[1], theme.widgetBorder[2], theme.widgetBorder[3], theme.widgetBorder[4] or 1)
    Kaji.PaintMixed(self, self.label)
end

-- Pool --

---@param parent Frame
---@param labelText? string
---@param config table
function ColorPickerMixin:OnAcquire(parent, labelText, config)
    local color = config.value or { 1, 1, 1, 1 }
    if config.mixed then
        color = { 0, 0, 0, 1 } -- Black with no hex, as WA's
    end

    self:SetParent(parent)
    self:ClearAllPoints()
    self:NCSetHeight(34)

    self.label:SetText(labelText or '')
    self.gui:SetTooltip(self, labelText) -- Only shown while mixed, for the list of colors
    self.gui:SetNotice(self, self.label, config.notice)
    Kaji.SetMixed(self, config.mixed, self._describeValue)
    self._pendingColor = nil
    self._callback = nil -- Set after the initial color, so seeding never notifies
    self:SetValue(color)
    if config.mixed then
        self.hexText:SetText('')
    end
    self.hexText:SetShown(not config.hideHex)
    self._callback = config.callback

    self.swatch:EnableMouse(true)
    self:SetAlpha(1)
    self:UpdateColors()
    self:Show()
end

function ColorPickerMixin:OnRelease()
    if mixedPick == self then
        mixedPick = nil
    end
    self:FlushColor() -- A page rebuilt or closed mid-drag still keeps the last pick
    self._callback = nil
    self.label:SetText('')
    self.hexText:SetText('')
    Kaji.ClearTooltip(self)
end

Kaji:RegisterWidgetType(WIDGET_TYPE, function(gui)
    local theme = gui.theme

    ---@type KajiGUIColorPicker
    local row = CreateFrame('Frame', nil, gui._poolHost)
    row.gui = gui

    local label = row:CreateFontString(nil, 'OVERLAY')
    label:NCSetPoint('TOPLEFT', row, 'TOPLEFT', 0, 1)
    label:SetJustifyH('LEFT')
    gui:ApplyFont(label, 'small')
    row.label = label

    -- Checkerboard behind the swatch, so a translucent color reads as translucent
    local swatchBg = row:CreateTexture(nil, 'BACKGROUND')
    swatchBg:NCSetSize(48, 24)
    swatchBg:NCSetPoint('TOPLEFT', row, 'TOPLEFT', 0, -14)
    swatchBg:SetTexture(theme.colorSwatchTexture)
    swatchBg:SetAlpha(0.8)
    swatchBg:NCDisablePixelSnap()
    row.swatchBg = swatchBg

    ---@type KajiGUIColorSwatch
    local swatch = CreateFrame('Button', nil, row, 'BackdropTemplate')
    swatch:NCSetSize(48, 24)
    swatch:NCSetPoint('TOPLEFT', row, 'TOPLEFT', 0, -14)
    gui:SetBackdrop(swatch, { bg = { 1, 1, 1, 1 }, border = 'widgetBorder', borderAlpha = 1 })
    swatch.r, swatch.g, swatch.b, swatch.a = 1, 1, 1, 1
    swatch.isKajiColorPicker = true
    swatch.colorPickerRow = row
    row.swatch = swatch

    local hexText = row:CreateFontString(nil, 'OVERLAY')
    hexText:NCSetPoint('LEFT', swatch, 'RIGHT', 8, 0)
    gui:ApplyFont(hexText, 'small')
    hexText:SetShadowColor(0, 0, 0, 0)
    row.hexText = hexText

    Mixin(row, ColorPickerMixin)

    row._animateBorder, row._syncBorder = Animations:CreateHoverColorAnimator(swatch,
        function(r, g, b, a) swatch:SetBackdropBorderColor(r, g, b, a) end,
        theme.widgetBorder, theme.accent, theme.animDuration)

    -- A color has no tooltip of its own but a mixed one lists what each one has
    row._describeValue = function(value)
        if not value then
            return ''
        end
        local hex = Core:RGBAToHex(value[1], value[2], value[3])
        return '|cff' .. hex .. '#' .. hex .. '|r'
    end

    swatch:SetScript('OnEnter', function()
        row._animateBorder(true)
        if row._mixed then
            Kaji.ShowTooltip(row)
        end
    end)
    swatch:SetScript('OnLeave', function()
        row._animateBorder(false)
        Kaji.HideTooltip()
    end)
    swatch:SetScript('OnClick', function()
        local prevR, prevG, prevB, prevA = swatch.r, swatch.g, swatch.b, swatch.a
        local wasMixed = row._mixed ~= nil
        local info = { r = prevR, g = prevG, b = prevB, opacity = prevA, hasOpacity = true }
        info.swatchFunc = function()
            local r, g, b = ColorPickerFrame:GetColorRGB()
            local a = ColorPickerFrame:GetColorAlpha()
            if not wasMixed then
                row:Pick(r or 1, g or 1, b or 1, a or 1)
            elseif mixedPick == row then
                row:SetValue({ r or 1, g or 1, b or 1, a or 1 })
            end
        end
        info.opacityFunc = info.swatchFunc
        -- Each one's own color can't be put back from here, so a mixed swatch previews until Okay
        info.cancelFunc = function()
            if not wasMixed then
                row:Pick(prevR, prevG, prevB, prevA)
                return
            end
            if mixedPick ~= row then return end

            mixedPick = nil
            row:SetValue({ prevR, prevG, prevB, prevA })
            row.hexText:SetText('')
        end
        mixedPick = wasMixed and row or nil
        -- Okay is the only way out that skips cancelFunc and it has no callback of its own
        if wasMixed and not okayHooked then
            okayHooked = true
            ColorPickerFrame.Footer.OkayButton:HookScript('OnClick', function()
                local picked = mixedPick
                if not picked then return end

                mixedPick = nil
                picked:Pick(picked.swatch.r, picked.swatch.g, picked.swatch.b, picked.swatch.a)
            end)
        end
        ColorPickerFrame:SetupColorPickerAndShow(info)
    end)

    return row
end)

-- Create --

---@param parent Frame
---@param labelText? string
---@param config? KajiGUIColorPickerConfig
---@return KajiGUIColorPicker
function InstanceMixin:CreateColorPicker(parent, labelText, config)
    return self:BuildWidget(WIDGET_TYPE, parent, labelText, config)
end

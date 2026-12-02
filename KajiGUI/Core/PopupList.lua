---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin

--[[
# PopupList

The frame and rows a dropdown's open list and the context menu are both made of: the popup look on a
flat background, rows with the list selection and a label at the shared inset

## Example

local frame, restyle = gui:CreatePopupFrame(parent)
local row = gui:CreatePopupRow(frame, PaintLabel)
row.text:SetText(L['Rename'])
restyle()
]]

local CreateFrame = CreateFrame

---@param parent Frame
---@return Frame|BackdropTemplate frame
---@return fun(bg?: number[]) restyle call again on theme changes, bg over theme.bgMedium
function InstanceMixin:CreatePopupFrame(parent)
    local frame = CreateFrame('Frame', nil, parent, 'BackdropTemplate')
    -- Opaque, as glows and scenery bled through a translucent list as a tint
    local spec = { bg = 'bgMedium', bgAlpha = 1, border = 'widgetBorder' }
    self:SetBackdrop(frame, spec)
    local restylePopup = self:StylePopup(frame)

    -- The popup look paints the edge after the backdrop
    local function Restyle(bg)
        spec.bg = bg or 'bgMedium'
        Kaji.RefreshBackdrop(frame)
        restylePopup()
    end
    return frame, Restyle
end

---A row stepping its selection every frame, onStep repainting what follows it
---@param parent Frame
---@param onStep? fun(row: KajiPopupRow)
---@return KajiPopupRow
function InstanceMixin:CreatePopupRow(parent, onStep)
    local gui = self
    local theme = self.theme

    ---@type KajiPopupRow
    local row = CreateFrame('Button', nil, parent)
    row:NCSetHeight(theme.popupRowHeight)
    gui:CreateRowSelection(row)
    row:SetScript('OnUpdate', function(button, elapsed)
        if gui:StepRowSelection(button, elapsed) and onStep then
            onStep(button)
        end
    end)

    local text = row:CreateFontString(nil, 'OVERLAY')
    text:NCSetPoint('LEFT', row, 'LEFT', theme.popupTextInset, 0)
    text:SetJustifyH('LEFT')
    text:SetWordWrap(false)
    gui:ApplyFont(text, 'normal')
    row.text = text
    return row
end

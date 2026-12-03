---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin

--[[
# RenameBox

An edit box that takes a row label's place to rename what the row stands for. Enter commits, Escape
or a click away cancels, and an empty or refused name keeps it open on a red edge

## Example

local renameBox = gui:CreateRenameBox(scrollChild)
renameBox:Begin(row, row.label, item.text, function(text) return Rename(key, text) end, ShowLabel)
renameBox:End(false) -- Before a render recycles the row under it
]]

local CreateFrame = CreateFrame
local strtrim = string.trim
local select = select
local Mixin = Mixin

local HEIGHT = 18
local INSET = 4 -- Its text from its edges, the label's start

---@class KajiRenameBoxMixin
local RenameBoxMixin = {}

---@param failed boolean
function RenameBoxMixin:PaintEdge(failed)
    self._kajiBackdrop.border = failed and 'error' or 'accent'
    Kaji.RefreshBackdrop(self)
end

---Takes label's place on row, onCommit returning false refuses the name
---@param row Frame
---@param label FontString
---@param text string
---@param onCommit fun(text: string): boolean?
---@param onEnd? fun() once it closes, for an owner showing the label again on a row it still holds
function RenameBoxMixin:Begin(row, label, text, onCommit, onEnd)
    self:End(false)
    local theme = self._gui.theme
    self._onCommit, self._onEnd, self._label = onCommit, onEnd, label

    self._gui:ApplyFont(self, 'normal')
    self:SetTextColor(theme.textPrimary[1], theme.textPrimary[2], theme.textPrimary[3], 1)
    self:PaintEdge(false)
    self:SetParent(row)
    self:SetFrameLevel(row:GetFrameLevel() + 5)
    self:ClearAllPoints()
    self:NCSetHeight(HEIGHT)
    self:NCSetPoint('LEFT', label, 'LEFT', -INSET, 0)
    self:NCSetPoint('RIGHT', row, 'RIGHT', -theme.paddingSmall, 0)
    label:Hide()
    self:SetText(text)
    self:Show()
    self:SetFocus()
    self:HighlightText()
end

---Puts the label back, committing first when asked
---@param commit boolean
function RenameBoxMixin:End(commit)
    local onCommit = self._onCommit
    if not onCommit then return end

    if commit then
        local text = strtrim(self:GetText() or '')
        local ok = text ~= '' and select(2, Core:SafeCall(onCommit, text))
        if ok == false or text == '' then
            self:PaintEdge(true)
            return
        end
        -- A rename can render the list again, which ends the box itself
        if self._onCommit ~= onCommit then return end
    end

    local onEnd, label = self._onEnd, self._label
    self._onCommit, self._onEnd, self._label = nil, nil, nil
    self:ClearFocus()
    self:Hide()
    if onEnd then
        onEnd()
    else
        label:Show()
    end
end

---@param parent Frame
---@return KajiRenameBox
function InstanceMixin:CreateRenameBox(parent)
    ---@type KajiRenameBox
    local box = Mixin(CreateFrame('EditBox', nil, parent, 'BackdropTemplate'), RenameBoxMixin)
    box._gui = self
    box:SetAutoFocus(false)
    self:SetBackdrop(box, { bg = 'bgDark', border = 'accent' })
    box:NCSetTextInsets(INSET, INSET, 0, 0)
    box:Hide()

    box:SetScript('OnEnterPressed', function(self) self:End(true) end)
    box:SetScript('OnEscapePressed', function(self) self:End(false) end)
    box:SetScript('OnEditFocusLost', function(self) self:End(false) end)
    box:SetScript('OnTextChanged', function(self, userInput)
        if userInput then
            self:PaintEdge(false)
        end
    end)
    return box
end

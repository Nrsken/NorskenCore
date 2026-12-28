---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local L = Core.L

--[[
# Dialog

A fading message, modal prompts and a copy box, on every addon's GUI. A GUI keeps one prompt
open at a time

## Example

addon.GUI:FlashMessage(L['Saved'], { duration = 1 })
addon.GUI:Prompt({ title = L['Delete'], text = L['Delete this display?'], onAccept = Delete })
addon.GUI:ReloadPrompt(L['The new language shows after a reload.'])
addon.GUI:CopyDialog(L['Export'], exportString)
]]

local InCombatLockdown = InCombatLockdown
local IsControlKeyDown = IsControlKeyDown
local UIFrameFadeOut = UIFrameFadeOut
local IsMetaKeyDown = IsMetaKeyDown
local UIFrameFadeIn = UIFrameFadeIn
local CreateFrame = CreateFrame
local tinsert = table.insert
local ReloadUI = ReloadUI
local UIParent = UIParent
local ipairs = ipairs
local max = math.max

local After = C_Timer.After

local BUTTON_WIDTH = 100
local BUTTON_HEIGHT = 26
local BUTTON_GAP = 8
local HEADER_HEIGHT = 28
local EDITBOX_HEIGHT = 38
local PADDING = 12

-- Flash --

---Flashes an accent-colored message that fades in, holds, then fades out
---@param text string
---@param opts? KajiFlashOptions
function InstanceMixin:FlashMessage(text, opts)
    opts = opts or {}

    -- Reuse a single container per instance so rapid toggles don't stack messages
    local container = self._flashContainer
    if not container then
        container = CreateFrame('Frame', nil, opts.parent or UIParent)
        container:SetToplevel(true)
        container:SetFrameStrata('TOOLTIP')
        container.text = container:CreateFontString(nil, 'OVERLAY')
        container.text:NCSetPoint('CENTER')
        self._flashContainer = container
    end

    container:SetParent(opts.parent or UIParent)
    container:ClearAllPoints()
    container:NCSetPoint(opts.anchorFrom or 'CENTER', opts.parent or UIParent, opts.anchorTo or 'CENTER', opts.x or 0, opts.y or 250)

    local fontString = container.text
    self:ApplyFont(fontString, opts.size or 'large')
    fontString:SetTextColor(self:Color('accent'))
    fontString:SetText(text)

    -- A 0x0 frame has no rect for its regions to resolve against, so the text would never draw
    container:SetSize(max(fontString:GetStringWidth(), 1), max(fontString:GetStringHeight(), 1))

    -- UIFrameFade* take any region, the stub types it as a Frame
    ---@diagnostic disable-next-line: param-type-mismatch
    UIFrameFadeIn(fontString, 0.2, 0, 1)
    container:Show()

    -- Cancel any in-flight fade-out from a previous call, then schedule this one
    self._flashToken = (self._flashToken or 0) + 1
    local token = self._flashToken
    After(opts.duration or 2, function()
        if self._flashToken ~= token then return end
        ---@diagnostic disable-next-line: param-type-mismatch
        UIFrameFadeOut(fontString, 1.5, 1, 0)
        After(1.6, function()
            if self._flashToken == token then
                container:Hide()
            end
        end)
    end)

    return container
end

-- Prompts --

local function CalculateDialogHeight(opts, textHeight)
    local height = HEADER_HEIGHT + PADDING

    if opts.editBox then
        height = height + EDITBOX_HEIGHT + 4
        if opts.editBoxLabel then
            height = height + 16
        end
    else
        height = height + (textHeight or 30) + PADDING
    end

    if opts.onAccept or opts.onCancel then
        height = height + BUTTON_HEIGHT + PADDING
    else
        height = height + 4
    end

    return height
end

local function CreateHeaderTexture(gui, header, opts)
    if not opts.texture then return end
    local tex = opts.texture

    local frame = CreateFrame('Button', nil, header)
    frame:SetSize(tex.width or 20, tex.height or 20)
    frame:SetPoint('LEFT', header, 'LEFT', 6, 0)

    local texture = frame:CreateTexture(nil, 'ARTWORK')
    texture:SetAllPoints()
    texture:SetTexture(tex.path)
    if tex.color then
        texture:SetVertexColor(tex.color.r, tex.color.g, tex.color.b, 1)
    end
    texture:NCDisablePixelSnap()

    local color = tex.color and { tex.color.r, tex.color.g, tex.color.b }
    gui:AddIconGlow(frame, texture, tex.width or 20, tex.height or 20, tex.glow)(1, color)
end

local function MeasureTextHeight(gui, text, width, fontStyle)
    local measureFrame = CreateFrame('Frame', nil, UIParent)
    measureFrame:SetSize(width, 200)

    local measureLabel = measureFrame:CreateFontString(nil, 'OVERLAY')
    measureLabel:SetWidth(width)
    measureLabel:SetPoint('TOPLEFT', measureFrame, 'TOPLEFT', 0, 0)
    measureLabel:SetJustifyH('CENTER')
    measureLabel:SetJustifyV('TOP')
    measureLabel:SetWordWrap(true)
    gui:ApplyFont(measureLabel, fontStyle or 'normal')
    measureLabel:SetText(text or '')

    local height = measureLabel:GetStringHeight()
    measureFrame:Hide()
    measureFrame:SetParent(nil)

    return max(height + 4, 20)
end

local function SetupEscapeHandler(gui, dialog, onCancel)
    -- Reading keys is protected in combat, its buttons still close it
    if InCombatLockdown() then return end

    -- Every key passes from the start, as one still open when a fight begins can't change that
    dialog:SetPropagateKeyboardInput(true)
    dialog:SetScript('OnKeyDown', function(self, key)
        if InCombatLockdown() then return end

        if key == 'ESCAPE' then
            self:SetPropagateKeyboardInput(false)
            if onCancel then
                onCancel()
            end
            self:Hide()
            if gui._activePrompt == self then
                gui._activePrompt = nil
            end
        else
            self:SetPropagateKeyboardInput(true)
        end
    end)
    dialog:EnableKeyboard(true)
end

---Opens a modal prompt, only one is active per instance at a time
---@param opts KajiPromptOptions
---@return Frame
function InstanceMixin:Prompt(opts)
    if self._activePrompt then
        self._activePrompt:Hide()
    end

    local theme = self.theme
    local dialog = CreateFrame('Frame', nil, UIParent, 'BackdropTemplate')
    dialog:SetFrameStrata('FULLSCREEN_DIALOG') -- Below TOOLTIP so its own button tooltips draw on top
    dialog:SetFrameLevel(100)
    dialog:EnableMouse(true)
    dialog:SetMovable(true)
    dialog:RegisterForDrag('LeftButton')
    dialog:SetScript('OnDragStart', dialog.StartMoving)
    dialog:SetScript('OnDragStop', dialog.StopMovingOrSizing)
    self:SetBackdrop(dialog, { bg = 'bgLight', border = 'border' })
    -- Built fresh per prompt, so the edge and shadow are painted once, not subscribed
    self:StylePopup(dialog)()

    local header = CreateFrame('Frame', nil, dialog, 'BackdropTemplate')
    header:NCSetHeight(HEADER_HEIGHT)
    header:SetPoint('TOPLEFT', dialog, 'TOPLEFT', 1, -1)
    header:SetPoint('TOPRIGHT', dialog, 'TOPRIGHT', -1, -1)
    self:SetBackdrop(header, { bg = 'bgMedium', bgAlpha = 1 })

    local bottomBorder = header:CreateTexture(nil, 'BORDER')
    bottomBorder:SetHeight(theme.borderSize or 1)
    bottomBorder:SetPoint('BOTTOMLEFT', header, 'BOTTOMLEFT', 0, 0)
    bottomBorder:SetPoint('BOTTOMRIGHT', header, 'BOTTOMRIGHT', 0, 0)
    bottomBorder:SetColorTexture(theme.border[1], theme.border[2], theme.border[3], theme.border[4] or 1)

    local titleLabel = header:CreateFontString(nil, 'OVERLAY')
    titleLabel:SetPoint('CENTER', header, 'CENTER', 0, 0)
    self:ApplyFont(titleLabel, 'large')
    titleLabel:SetText(opts.title or L['Confirm'])
    titleLabel:SetTextColor(theme.accent[1], theme.accent[2], theme.accent[3], 1)

    local function CloseDialog()
        dialog:Hide()
        -- onAccept may already have opened the next prompt
        if self._activePrompt == dialog then
            self._activePrompt = nil
        end
    end

    -- The window's close, as a dialog is a small window
    local close = Kaji.HeaderIcon('close')
    close.onClick = function()
        if opts.onCancel then
            opts.onCancel()
        end
        CloseDialog()
    end
    -- A prompt is built fresh each time, so its button lets the theme go with it
    local closeButton = self:CreateHeaderButton(header, close)
    dialog:SetScript('OnHide', function()
        self.UnregisterCallback(closeButton, 'ThemeChanged')
        self.UnregisterCallback(closeButton.icon, 'ThemeChanged')
    end)

    CreateHeaderTexture(self, header, opts)

    -- Wide enough for its buttons and for the centered title to clear close on both sides
    local buttonCount = opts.altText and 3 or 2
    local titleClear = closeButton:GetWidth() + theme.paddingMedium + 2 + PADDING
    local width = max(opts.width or 300, buttonCount * (BUTTON_WIDTH + BUTTON_GAP) - BUTTON_GAP + PADDING * 2,
        titleLabel:GetUnboundedStringWidth() + titleClear * 2)

    local textHeight
    if not opts.editBox and opts.text then
        textHeight = MeasureTextHeight(self, opts.text, width - PADDING * 2, 'normal')
    end
    dialog:NCSetSize(width, CalculateDialogHeight(opts, textHeight))
    dialog:NCSetGridPoint('CENTER', UIParent, 'CENTER', 0, 350)

    local isCopyMode = opts.editBox and not opts.onAccept

    if opts.editBox then
        local editBoxWidget = self:CreateEditBox(dialog, opts.editBoxLabel or '', {
            value = opts.text or '',
            autoFocus = true,
        })
        editBoxWidget:SetPoint('TOPLEFT', header, 'BOTTOMLEFT', PADDING, -8)
        editBoxWidget:SetPoint('TOPRIGHT', header, 'BOTTOMRIGHT', -PADDING, -8)

        local editBox = editBoxWidget.editBox
        editBox:HighlightText()
        editBox:SetJustifyH('CENTER')

        if isCopyMode then
            editBox:SetScript('OnKeyDown', function(_, key)
                if key == 'C' and (IsControlKeyDown() or IsMetaKeyDown()) then
                    self:FlashMessage(L['Copied to clipboard'], { duration = 2, size = 18, y = 350 })
                    CloseDialog()
                end
            end)
        else
            editBox:SetScript('OnEnterPressed', function(eb)
                if opts.onAccept then
                    opts.onAccept(eb:GetText())
                end
                CloseDialog()
            end)
        end

        dialog.editBox = editBox
    else
        local messageLabel = dialog:CreateFontString(nil, 'OVERLAY')
        messageLabel:SetPoint('TOPLEFT', header, 'BOTTOMLEFT', PADDING, -PADDING)
        messageLabel:SetPoint('TOPRIGHT', header, 'BOTTOMRIGHT', -PADDING, -PADDING)
        messageLabel:SetJustifyH('CENTER')
        messageLabel:SetJustifyV('TOP')
        self:ApplyFont(messageLabel, 'normal')
        messageLabel:SetText(opts.text or '')
        messageLabel:SetTextColor(theme.textPrimary[1], theme.textPrimary[2], theme.textPrimary[3], 1)
    end

    if not isCopyMode then
        local buttonContainer = CreateFrame('Frame', nil, dialog)
        buttonContainer:SetHeight(BUTTON_HEIGHT)
        buttonContainer:SetPoint('BOTTOMLEFT', dialog, 'BOTTOMLEFT', PADDING, PADDING)
        buttonContainer:SetPoint('BOTTOMRIGHT', dialog, 'BOTTOMRIGHT', -PADDING, PADDING)

        local function Accept()
            if not opts.onAccept then return end
            if dialog.editBox then
                opts.onAccept(dialog.editBox:GetText())
            else
                opts.onAccept()
            end
        end

        -- Accept, the alternative and Cancel, centered as a group
        local buttons = { { text = opts.acceptText or L['Accept'], onClick = Accept } }
        if opts.altText then
            tinsert(buttons, { text = opts.altText, onClick = opts.onAlt })
        end
        tinsert(buttons, { text = opts.cancelText or L['Cancel'], onClick = opts.onCancel, neutral = true })
        for i, def in ipairs(buttons) do
            local button = self:CreateButton(buttonContainer, def.text, {
                width = BUTTON_WIDTH,
                height = BUTTON_HEIGHT,
                neutral = def.neutral,
                callback = function()
                    if def.onClick then
                        def.onClick()
                    end
                    CloseDialog()
                end,
            })
            local x = (i - (#buttons + 1) / 2) * (BUTTON_WIDTH + BUTTON_GAP)
            button:NCSetPoint('CENTER', buttonContainer, 'CENTER', x, 0)
        end
    end

    SetupEscapeHandler(self, dialog, opts.onCancel)

    dialog:Show()
    self._activePrompt = dialog

    return dialog
end

---Asks to reload now or later, the reason said or a plain ask without one
---@param reason? string
function InstanceMixin:ReloadPrompt(reason)
    return self:Prompt({
        title = L['Reload Required'],
        text = reason or L['Would you like to reload your UI now?'],
        width = 340,
        onAccept = ReloadUI,
        acceptText = L['Reload Now'],
        cancelText = L['Later'],
    })
end

-- Copy --

---Opens a copy dialog, a read-only-feel edit box the user copies with CTRL-C
---@param title string
---@param text string
---@param label? string
---@return Frame
function InstanceMixin:CopyDialog(title, text, label)
    return self:Prompt({
        title = title,
        text = text,
        editBox = true,
        editBoxLabel = label or L['CTRL-C to copy'],
    })
end

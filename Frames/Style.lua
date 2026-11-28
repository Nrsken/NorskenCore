---@class NorskenCore
local Core = select(2, ...)
local ButtonStyle = Core.Enum.ButtonStyle
local methods = Core.FrameMethods

local ipairs = ipairs
local select = select
local type = type
local _G = _G

-- Icons --

-- Crop an icon's edges, by Core.GlobalZoom unless given a zoom
---@param object Texture
---@param zoom number?
local function SetZoom(object, zoom)
    local crop = 0.25 * (zoom or Core.GlobalZoom)
    object:SetTexCoord(crop, 1 - crop, crop, 1 - crop)
end

-- Buttons --

local BUTTON_STATES = {
    { field = 'hover',   set = 'SetHighlightTexture', get = 'GetHighlightTexture' },
    { field = 'pushed',  set = 'SetPushedTexture',    get = 'GetPushedTexture' },
    { field = 'checked', set = 'SetCheckedTexture',   get = 'GetCheckedTexture' },
}

-- A white fill or a 1px border texture with any fill baked in under the state's alpha
local BUTTON_LOOKS = {
    [ButtonStyle.Overlay] = {
        hover = { alpha = 0.3 },
        pushed = { alpha = 0.4 },
        checked = { alpha = 0.3 },
    },
    [ButtonStyle.Border] = {
        hover = { file = 'Border', alpha = 0.8 },
        pushed = { file = 'Border', alpha = 1 },
        checked = { file = 'Border', alpha = 0.8 },
    },
    [ButtonStyle.BorderOverlay] = {
        hover = { file = 'BorderFillHover', alpha = 0.8 },
        pushed = { file = 'BorderFillPushed', alpha = 1 },
        checked = { file = 'BorderFillHover', alpha = 0.8 },
    },
}

-- The hover, pushed and checked looks go in the button's own state slots
-- The engine shows those for every input, no hooks needed
---@param button Button
---@param style NorskenCore.ButtonStyle
---@param noHover boolean?
---@param noPushed boolean?
---@param noChecked boolean?
local function StyleButton(button, style, noHover, noPushed, noChecked)
    if not button.CreateTexture then return end

    local looks = BUTTON_LOOKS[style]
    local skip = { hover = noHover, pushed = noPushed, checked = noChecked }
    for _, state in ipairs(BUTTON_STATES) do
        if button[state.set] and not skip[state.field] then
            local look = looks[state.field]
            button[state.set](button, look.file and Core.Media.Buttons .. look.file or Core.WhiteTexture)

            local texture = button[state.get](button)
            texture:NCSetInside()
            -- A slot Blizzard atlased keeps the atlas crop through SetTexture
            texture:SetTexCoord(0, 1, 0, 1)
            -- Keeps the border 1px at any button size
            if look.file then
                texture:SetTextureSliceMargins(1, 1, 1, 1)
            else
                texture:ClearTextureSlice()
            end
            texture:SetBlendMode('ADD')
            texture:SetVertexColor(1, 1, 1, look.alpha)
            button[state.field] = texture
        end
    end
end

-- Font strings --

-- Style every FontString in a frame's child frames, at a size the caller picks per string
---@param frame Frame|string
---@param source table
---@param getSize fun(fontString: FontString, parent: Frame): number? nil uses `source.FontSize`
---@param outline string?
---@param shadow table?
---@param skip boolean?
---@param setOwner boolean?
local function StyleChildFontStrings(frame, source, getSize, outline, shadow, skip, setOwner)
    if type(frame) == 'string' then
        frame = _G[frame]
    end

    for i = 1, frame:GetNumChildren() do
        local child = select(i, frame:GetChildren())
        for j = 1, child:GetNumRegions() do
            local region = select(j, child:GetRegions())
            if region:IsObjectType('FontString') then
                local size = getSize and getSize(region, child) or source.FontSize
                region:SetFontStyle(source, size, outline, shadow, skip, setOwner)
            end
        end
    end
end

-- Exports --

methods.NCSetZoom = SetZoom
methods.NCStyleButton = StyleButton
methods.NCStyleChildFontStrings = StyleChildFontStrings

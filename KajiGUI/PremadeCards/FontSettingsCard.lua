---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
local L = Core.L

--[[
# FontSettingsCard

A font's face, size, outline and shadow bound to a db table. Outlines that draw their own edge turn
the shadow off and Use Global Font grays out the face

## Example

page:PremadeCard('FontSettingsCard', {
    title = L['Font'],
    db = db, -- Reads UseGlobalFont, FontFace, FontOutline, FontSize and FontShadow
    onChangeCallback = Apply,
    includeSoftOutline = false,
    fontSizeRange = { 8, 72 },
    fontSizes = { -- In place of the one FontSize slider, two to a row
        { label = L['Name'], dbKey = 'NameTextSize' },
        { label = L['Target'], dbKey = 'TargetNames.FontSize' },
    },
})
]]

local tinsert = table.insert
local strsplit = strsplit
local ipairs = ipairs
local unpack = unpack
local min = math.min

-- Outlines that draw their own edge and so can't show a separate drop shadow
local NO_SHADOW_OUTLINES = {
    SOFTOUTLINE = true,
    SLUG = true,
    ['SLUG,OUTLINE'] = true,
}

---Font face / size / outline / shadow settings bound to a db table
Kaji.premadeCards.FontSettingsCard = {
    title = 'Font Settings',

    ---@param card KajiGUIFluentCard
    ---@param config table
    ---@param gui KajiGUIInstance
    build = function(card, config, gui)
        local theme = gui.theme
        local db = config.db
        local onChange = config.onChangeCallback
        local fontSizeRange = config.fontSizeRange or { 8, 72 }
        local fontSizes = config.fontSizes
        local shadowDb = db.FontShadow

        -- A dotted key like TargetNames.FontSize reads into a sub table
        local function getValue(key, default)
            local current = db
            for _, part in ipairs({ strsplit('.', key) }) do
                if current[part] == nil then
                    return default
                end
                current = current[part]
            end
            return current
        end

        local function setValue(key, val)
            local parts = { strsplit('.', key) }
            local current = db
            for i = 1, #parts - 1 do
                current = current[parts[i]]
            end
            current[parts[#parts]] = val
            onChange()
        end

        local shadowSubWidgets = {}
        local shadowEnableCheck
        local fontDropdown

        local function UpdateShadowState()
            local noShadowOutline = NO_SHADOW_OUTLINES[getValue('FontOutline', 'OUTLINE')] == true
            shadowEnableCheck:SetEnabled(not noShadowOutline)
            for _, widget in ipairs(shadowSubWidgets) do
                widget:SetEnabled(not noShadowOutline and shadowDb.Enabled == true)
            end
        end

        local function UpdateGlobalOverrideState()
            fontDropdown:SetEnabled(db.UseGlobalFont == false)
        end

        card:Row(theme.rowHeight):Checkbox(L['Use Global Font'], {
            width = 1,
            value = db.UseGlobalFont ~= false,
            callback = function(checked)
                setValue('UseGlobalFont', checked)
                UpdateGlobalOverrideState()
            end,
        })
        card:Separator(nil, { inSection = true })

        -- Face and outline
        local faceRow = card:Row(theme.rowHeight)

        fontDropdown = faceRow:Dropdown(L['Font'], {
            width = 0.5,
            media = 'font',
            value = getValue('FontFace', Core:GetGlobalFontName()),
            searchable = true,
            callback = function(key) setValue('FontFace', key) end,
        })

        local outlineOptions = Core:GetOutlineOptions(true)
        if config.includeSoftOutline then
            outlineOptions = { unpack(outlineOptions) }
            tinsert(outlineOptions, { value = 'SOFTOUTLINE', text = L['Soft'] })
        end

        faceRow:Dropdown(L['Outline'], {
            width = 0.5,
            options = outlineOptions,
            value = getValue('FontOutline', 'OUTLINE'),
            callback = function(key)
                setValue('FontOutline', key)
                UpdateShadowState()
            end,
        })

        -- Sizes, two to a row
        if fontSizes then
            for i = 1, #fontSizes, 2 do
                local row = card:Row(theme.rowHeight)
                local last = min(i + 1, #fontSizes)
                for j = i, last do
                    local size = fontSizes[j]
                    row:Slider(size.label or L['Size'], {
                        width = 1 / (last - i + 1),
                        min = fontSizeRange[1],
                        max = fontSizeRange[2],
                        step = 1,
                        value = getValue(size.dbKey, 18),
                        callback = function(val) setValue(size.dbKey, val) end,
                    })
                end
            end
        else
            card:Row(theme.rowHeight):Slider(L['Font Size'], {
                width = 1,
                min = fontSizeRange[1],
                max = fontSizeRange[2],
                step = 1,
                value = getValue('FontSize', 18),
                callback = function(val) setValue('FontSize', val) end,
            })
        end

        card:Separator(nil, { inSection = true })

        -- Shadow
        local shadowRow = card:Row(theme.rowHeight)
        shadowEnableCheck = shadowRow:Checkbox(L['Font Shadow'], {
            width = 0.5,
            value = shadowDb.Enabled == true,
            callback = function(checked)
                setValue('FontShadow.Enabled', checked)
                UpdateShadowState()
            end,
        })

        shadowSubWidgets[#shadowSubWidgets + 1] = shadowRow:ColorPicker(L['Shadow Color'], {
            width = 0.5,
            value = shadowDb.Color or { 0, 0, 0, 1 },
            callback = function(r, g, b, a) setValue('FontShadow.Color', { r, g, b, a }) end,
        })

        local offsetRow = card:Row(theme.rowHeightLast, 0)
        shadowSubWidgets[#shadowSubWidgets + 1] = offsetRow:Slider(L['Shadow X'], {
            width = 0.5,
            min = -5,
            max = 5,
            step = 1,
            value = shadowDb.OffsetX or 1,
            callback = function(val) setValue('FontShadow.OffsetX', val) end,
        })

        shadowSubWidgets[#shadowSubWidgets + 1] = offsetRow:Slider(L['Shadow Y'], {
            width = 0.5,
            min = -5,
            max = 5,
            step = 1,
            value = shadowDb.OffsetY or -1,
            callback = function(val) setValue('FontShadow.OffsetY', val) end,
        })

        -- The outline, the shadow toggle and the global font decide what the manager's pass
        -- would turn on, so set them again after it
        card:SetEnabledHandler(function(enabled)
            if not enabled then return end
            UpdateGlobalOverrideState()
            UpdateShadowState()
        end)

        UpdateShadowState()
        UpdateGlobalOverrideState()
    end,
}

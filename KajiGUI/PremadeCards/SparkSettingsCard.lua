---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
local L = Core.L

--[[
# SparkSettingsCard

A spark's texture, color, scale and width bound to a db table, under a Use Global Spark toggle. The
texture list is the spark media, so register one before building the card

## Example

page:PremadeCard('SparkSettingsCard', {
    title = L['Spark'],
    db = db, -- Reads UseGlobalSpark, SparkTexture, SparkColor, SparkScale and SparkWidth
    onChangeCallback = Apply,
    scaleTooltip = L['Scales the spark against the bar height'],
})
]]

local ipairs = ipairs

local SOLID = 'Solid' -- The one spark a width stretches, the rest take it from the art

---Spark texture / scale / color settings bound to a db table
Kaji.premadeCards.SparkSettingsCard = {
    title = 'Spark Settings',

    ---@param card KajiGUIFluentCard
    ---@param config table
    ---@param gui KajiGUIInstance
    build = function(card, config, gui)
        local theme = gui.theme
        local db = config.db
        local onChange = config.onChangeCallback

        local function setValue(key, val)
            db[key] = val
            onChange()
        end

        local localWidgets = {} -- Everything a global spark supersedes
        local widthSlider

        -- A global spark supersedes every local control and width only applies to the plain fill
        local function RefreshEnabledState()
            local localOn = db.UseGlobalSpark == false
            for _, widget in ipairs(localWidgets) do
                widget:SetEnabled(localOn)
            end
            widthSlider:SetEnabled(localOn and (db.SparkTexture or SOLID) == SOLID)
        end

        -- Left out of localWidgets so it stays live
        card:Row(theme.rowHeight):Checkbox(L['Use Global Spark'], {
            width = 1,
            value = db.UseGlobalSpark ~= false,
            callback = function(checked)
                setValue('UseGlobalSpark', checked)
                RefreshEnabledState()
            end,
        })
        card:Separator()

        -- Texture and color, then scale and width, as the global spark card has them
        local textureRow = card:Row(theme.rowHeight)

        localWidgets[#localWidgets + 1] = textureRow:Dropdown(L['Spark Texture'], {
            width = 0.5,
            media = 'spark',
            value = db.SparkTexture or SOLID,
            searchable = true,
            callback = function(key)
                setValue('SparkTexture', key)
                RefreshEnabledState() -- Width only applies while the plain fill is selected
            end,
        })

        localWidgets[#localWidgets + 1] = textureRow:ColorPicker(L['Spark Color'], {
            width = 0.5,
            value = db.SparkColor or { 1, 1, 1, 1 },
            callback = function(r, g, b, a) setValue('SparkColor', { r, g, b, a }) end,
        })

        -- Scale + width
        local styleRow = card:Row(theme.rowHeightLast, 0)

        localWidgets[#localWidgets + 1] = styleRow:Slider(L['Spark Scale'], {
            width = 0.5,
            min = 0.5,
            max = 4,
            step = 0.05,
            value = db.SparkScale or 1,
            tooltip = config.scaleTooltip,
            callback = function(val) setValue('SparkScale', val) end,
            callbackOnRelease = true,
        })

        -- Left out of localWidgets for RefreshEnabledState to own
        -- Or the global override sweep turns it on while an art spark is picked
        widthSlider = styleRow:Slider(L['Spark Width'], {
            width = 0.5,
            min = 1,
            max = 16,
            step = 1,
            value = db.SparkWidth or 2,
            callback = function(val) setValue('SparkWidth', val) end,
        })

        -- While the card is on, the override and texture decide the local controls, not the
        -- manager's blanket pass, so re-derive once it has run
        card:SetEnabledHandler(function(enabled)
            if enabled then
                RefreshEnabledState()
            end
        end)

        RefreshEnabledState()
    end,
}

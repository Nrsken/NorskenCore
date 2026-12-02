---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
local L = Core.L

--[[
# BackdropColorsCard

A module's backdrop and border colors, each picker live while its Use Global toggle is off

## Example

page:PremadeCard('BackdropColorsCard', {
    title = L['Colors'],
    db = db, -- Reads UseGlobalBackdrop and UseGlobalBorder beside the colors
    onChangeCallback = Apply,
    backdropKey = 'BackdropColor',
    borderKey = 'BorderColor',
    showBackdrop = true, -- false leaves the border alone
    enable = { dbKey = 'Enabled', label = L['Enable Backdrop'] }, -- A toggle over the rest
}, 'backdrop')
]]

local ipairs = ipairs

---Backdrop and border colors with global override toggles, bound to a db table
Kaji.premadeCards.BackdropColorsCard = {
    title = 'Colors',

    ---@param card KajiGUIFluentCard
    ---@param config table
    ---@param gui KajiGUIInstance
    build = function(card, config, gui)
        local theme = gui.theme
        local db = config.db
        local onChange = config.onChangeCallback

        local rows = {}
        if config.showBackdrop ~= false then
            rows[#rows + 1] = {
                overrideKey = 'UseGlobalBackdrop',
                colorKey = config.backdropKey or 'BackdropColor',
                overrideLabel = L['Use Global Backdrop'],
                colorLabel = L['Backdrop Color'],
            }
        end
        rows[#rows + 1] = {
            overrideKey = 'UseGlobalBorder',
            colorKey = config.borderKey or 'BorderColor',
            overrideLabel = L['Use Global Border'],
            colorLabel = L['Border Color'],
        }

        local enable = config.enable
        local toggles, pickers = {}, {}

        -- Settled here, as the manager's blanket pass only knows whether the card is on
        local function RefreshEnabledState()
            local on = not enable or db[enable.dbKey] and true or false
            for _, toggle in ipairs(toggles) do
                toggle:SetEnabled(on)
            end
            for _, entry in ipairs(pickers) do
                entry.picker:SetEnabled(on and db[entry.row.overrideKey] == false)
            end
        end

        if enable then
            card:Row(theme.rowHeight):Checkbox(enable.label or L['Enable Backdrop'], {
                width = 1,
                value = db[enable.dbKey],
                callback = function(checked)
                    db[enable.dbKey] = checked
                    if onChange then
                        onChange()
                    end
                    card.page:Refresh()
                    RefreshEnabledState()
                end,
            })
            card:Separator()
        end

        for i, info in ipairs(rows) do
            local isLast = i == #rows
            local row = card:Row(isLast and theme.rowHeightLast or theme.rowHeight, isLast and 0 or nil)

            toggles[#toggles + 1] = row:Checkbox(info.overrideLabel, {
                width = 0.5,
                value = db[info.overrideKey] ~= false,
                callback = function(checked)
                    db[info.overrideKey] = checked
                    if onChange then
                        onChange()
                    end
                    RefreshEnabledState()
                end,
            })

            pickers[#pickers + 1] = {
                row = info,
                picker = row:ColorPicker(info.colorLabel, {
                    width = 0.5,
                    value = db[info.colorKey],
                    callback = function(r, g, b, a)
                        db[info.colorKey] = { r, g, b, a }
                        if onChange then
                            onChange()
                        end
                    end,
                }),
            }
        end

        card:SetEnabledHandler(function(enabled)
            if enabled then
                RefreshEnabledState()
            end
        end)

        RefreshEnabledState()
    end,
}

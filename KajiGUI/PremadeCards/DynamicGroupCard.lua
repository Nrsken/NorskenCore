---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
local L = Core.L

--[[
# DynamicGroupCard

A dynamic group's grow direction, alignment, spacing, grid options and visible count limit

## Example

page:PremadeCard('DynamicGroupCard', {
    title = L['Layout'],
    db = db, -- Reads Grow, Align, Spacing, RowSpacing, GridType, GridWidth, UseLimit and Limit
    onChangeCallback = Apply,
    showLimit = true,
    limitNotice = function() return L['Grid groups show every icon'] end, -- Keeps the limit off, saying why
    extraRows = function(card) end, -- The caller's rows in the limit's place, the last with spacing 0
})
]]

local ipairs = ipairs

-- Grow directions whose cross-axis is horizontal (align uses LEFT/CENTER/RIGHT)
local VERTICAL_GROW = { DOWN = true, UP = true, VERTICAL = true }

-- The align options and a validity lookup for a grow direction
---@param grow string
---@return { key: string, text: string }[] options, table<string, boolean> valid
local function AlignOptionsFor(grow)
    local options
    if VERTICAL_GROW[grow] then
        options = {
            { key = 'LEFT',   text = L['Left'] },
            { key = 'CENTER', text = L['Center'] },
            { key = 'RIGHT',  text = L['Right'] },
        }
    else
        options = {
            { key = 'TOP',    text = L['Top'] },
            { key = 'CENTER', text = L['Center'] },
            { key = 'BOTTOM', text = L['Bottom'] },
        }
    end

    local valid = {}
    for _, opt in ipairs(options) do
        valid[opt.key] = true
    end
    return options, valid
end

---Grow, align, spacing, grid and limit controls bound to a db table
Kaji.premadeCards.DynamicGroupCard = {
    title = 'Dynamic Group',

    ---@param card KajiGUIFluentCard
    ---@param config table
    ---@param gui KajiGUIInstance
    build = function(card, config, gui)
        local theme = gui.theme
        local db = config.db
        local onChange = config.onChangeCallback
        local showLimit = config.showLimit ~= false
        local extraRows = config.extraRows
        -- Something follows the spacing and grid rows
        local lastRows = showLimit or extraRows
        -- Why the limit can't apply here, asked again on every rebuild as Grow may change it
        local limitNotice = config.limitNotice
        if type(limitNotice) == 'function' then
            limitNotice = limitNotice()
        end
        local growLabels = {
            DOWN = L['Down'],
            UP = L['Up'],
            RIGHT = L['Right'],
            LEFT = L['Left'],
            HORIZONTAL = L['Horizontal (centered)'],
            VERTICAL = L['Vertical (centered)'],
            GRID = L['Grid'],
        }
        local growOptions = {}
        for _, grow in ipairs(Core.GROW_TYPES) do
            growOptions[#growOptions + 1] = { key = grow, text = growLabels[grow] }
        end

        local function getValue(key, default)
            local v = db[key]
            if v ~= nil then
                return v
            end
            return default
        end

        local function setValue(key, val)
            db[key] = val
            if onChange then
                onChange()
            end
        end

        local limitCheck, limitSlider

        local function UpdateLimitState()
            if limitCheck and limitCheck.SetEnabled then
                limitCheck:SetEnabled(not limitNotice)
            end
            if limitSlider and limitSlider.SetEnabled then
                limitSlider:SetEnabled(not limitNotice and getValue('UseLimit', false) == true)
            end
        end

        local grow = getValue('Grow', 'DOWN')
        local isGrid = grow == 'GRID'

        -- Row 1, grow direction and alignment or grid fill
        local row1 = card:Row(theme.rowHeight)
        row1:Dropdown(L['Grow Direction'], {
            width = 0.5,
            options = growOptions,
            value = grow,
            callback = function(val)
                setValue('Grow', val)
                -- Alignment options and the GRID rows depend on this, so rebuild the card
                card:Rebuild()
            end,
        })

        if isGrid then
            row1:Dropdown(L['Grid Fill'], {
                width = 0.5,
                options = {
                    { key = 'RD', text = L['Right then Down'] },
                    { key = 'RU', text = L['Right then Up'] },
                    { key = 'LD', text = L['Left then Down'] },
                    { key = 'LU', text = L['Left then Up'] },
                    { key = 'DR', text = L['Down then Right'] },
                    { key = 'DL', text = L['Down then Left'] },
                    { key = 'UR', text = L['Up then Right'] },
                    { key = 'UL', text = L['Up then Left'] },
                },
                value = getValue('GridType', 'RD'),
                callback = function(val) setValue('GridType', val) end,
            })
        else
            local alignOptions, validAlign = AlignOptionsFor(grow)
            local alignValue = getValue('Align', 'CENTER')
            if not validAlign[alignValue] then
                alignValue = 'CENTER'
            end
            row1:Dropdown(L['Alignment'], {
                width = 0.5,
                options = alignOptions,
                value = alignValue,
                callback = function(val) setValue('Align', val) end,
            })
        end

        -- Row 2, spacing and row spacing for GRID
        local spacingLast = not isGrid and not lastRows
        local spacingHeight = spacingLast and theme.rowHeightLast or theme.rowHeight
        local row2 = card:Row(spacingHeight, spacingLast and 0 or nil)
        row2:Slider(L['Spacing'], {
            width = isGrid and 0.5 or 1,
            min = 0,
            max = 20,
            step = 1,
            value = getValue('Spacing', 1),
            callback = function(val) setValue('Spacing', val) end,
        })

        if isGrid then
            row2:Slider(L['Row Spacing'], {
                width = 0.5,
                min = 0,
                max = 20,
                step = 1,
                value = getValue('RowSpacing', getValue('Spacing', 1)),
                callback = function(val) setValue('RowSpacing', val) end,
            })
        end

        -- Row 3, grid width for GRID only
        if isGrid then
            local gridLast = not lastRows
            local gridHeight = gridLast and theme.rowHeightLast or theme.rowHeight
            card:Row(gridHeight, gridLast and 0 or nil):Slider(L['Grid Width'], {
                width = 1,
                min = 1,
                max = 20,
                step = 1,
                value = getValue('GridWidth', 5),
                callback = function(val) setValue('GridWidth', val) end,
            })
        end

        -- Limit section, capping the number of visible children
        if showLimit then
            card:Separator(nil, { inSection = true })

            local rowLimit = card:Row(theme.rowHeightLast, 0)
            limitCheck = rowLimit:Checkbox(L['Use Limit'], {
                width = 0.5,
                notice = limitNotice,
                value = getValue('UseLimit', false),
                callback = function(checked)
                    setValue('UseLimit', checked)
                    UpdateLimitState()
                end,
            })

            limitSlider = rowLimit:Slider(L['Limit'], {
                width = 0.5,
                min = 1,
                max = 40,
                step = 1,
                value = getValue('Limit', 5),
                callback = function(val) setValue('Limit', val) end,
            })
        end

        if extraRows then
            card:Separator(nil, { inSection = true })
            extraRows(card)
        end

        -- The limit row only follows the master enable when Use Limit is on and a limit can
        -- apply, so it is re-derived after the manager's blanket pass
        card:SetEnabledHandler(function(enabled)
            if enabled then
                UpdateLimitState()
            end
        end)

        UpdateLimitState()
    end,
}

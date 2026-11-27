--[[
# GlowSettingsCard

A glow's settings (Core/Glow), the rows NorskenAuras' glow sub elements build with too

## Example

page:GlowSettingsCard({
    db = db.Glow,
    onChangeCallback = function(part) Module:ApplySettings(part) end,
})
]]

---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
local Apply = Core.Enum.Apply
local L = Core.L

local ipairs = ipairs

local TYPE_LABELS = {
    modern = L['Modern WoW Glow'],
    pixel = L['Pixel Glow'],
    button = L['Action Button Glow'],
    autocast = L['Auto-Cast Shine'],
    gcd = L['GCD Glow'],
    classic = L['Classic WoW Glow'],
}

local COLOR_MODE_LABELS = {
    default = L['Default'],
    class = L['Class Color'],
    custom = L['Custom'],
}

-- Glow rows --

---@class KajiGlowRowsOptions
---@field mixed (fun(key: NorskenCore.GlowKey): KajiGUIMixedEntry[]?)? where the glows edited together disagree
---@field types NorskenCore.GlowType[]? the types offered, every one when nil
---@field gate (fun(widget: table): table)? each widget passes through it, for a card's own enable
---@field lastRow boolean? the offsets row closes the card

---Every glow setting but its Enable, which each caller words itself
---@param card KajiGUIFluentCard
---@param glow NorskenCore.GlowSettings|NorskenCore.SubElement
---@param set fun(key: NorskenCore.GlowKey, value: any, part: NorskenCore.Apply)
---@param opts KajiGlowRowsOptions?
function Kaji.GlowRows(card, glow, set, opts)
    opts = opts or {}
    local theme = card.page.gui.theme
    local rowH = theme.rowHeight
    ---@type fun(key: NorskenCore.GlowKey): KajiGUIMixedEntry[]?
    local mixed = opts.mixed or function() end
    local gate = opts.gate or function(widget) return widget end
    -- A type shows its own rows, every type's when several glows disagree
    local function Is(glowType) return glow.Type == glowType or mixed('Type') ~= nil end

    local types = {}
    for _, glowType in ipairs(opts.types or Core.GLOW_TYPES) do
        types[#types + 1] = { value = glowType, text = TYPE_LABELS[glowType] }
    end
    local colorModes = {}
    for _, mode in ipairs(Core.GLOW_COLOR_MODES) do
        colorModes[#colorModes + 1] = { value = mode, text = COLOR_MODE_LABELS[mode] }
    end

    local typeRow = card:Row(rowH)
    gate(typeRow:Dropdown(L['Glow Type'], {
        width = 0.5,
        options = types,
        value = glow.Type,
        mixed = mixed('Type'),
        callback = function(value)
            set('Type', value, Apply.Look)
            card:Rebuild()
        end,
    }))
    gate(typeRow:Dropdown(L['Glow Color'], {
        width = 0.5,
        options = colorModes,
        value = glow.ColorMode,
        mixed = mixed('ColorMode'),
        callback = function(value)
            set('ColorMode', value, Apply.Color)
            card:Rebuild()
        end,
    }))
    if glow.ColorMode == 'custom' or mixed('ColorMode') then
        gate(card:Row(rowH):ColorPicker(L['Color'], {
            width = 0.5,
            value = glow.Color,
            mixed = mixed('Color'),
            callback = function(r, g, b, a) set('Color', { r, g, b, a }, Apply.Color) end,
        }))
    end

    -- The modern glow's speed is its Duration
    if not Is('modern') or mixed('Type') then
        local speedRow = card:Row(rowH)
        gate(speedRow:Slider(L['Speed'], {
            width = 0.5,
            min = 0.05,
            max = 1,
            step = 0.05,
            value = glow.Frequency,
            mixed = mixed('Frequency'),
            callback = function(value) set('Frequency', value, Apply.Look) end,
        }))
        if Is('pixel') or Is('autocast') then
            gate(speedRow:Checkbox(L['Reverse'], {
                width = 0.5,
                tooltip = L['Runs the other way around.'],
                value = glow.Reverse,
                mixed = mixed('Reverse'),
                callback = function(checked) set('Reverse', checked, Apply.Look) end,
            }))
        end
    end

    if Is('pixel') then
        local linesRow = card:Row(rowH)
        gate(linesRow:Slider(L['Lines'], {
            width = 0.5,
            min = 1,
            max = 16,
            step = 1,
            value = glow.Lines,
            mixed = mixed('Lines'),
            callback = function(value) set('Lines', value, Apply.Look) end,
        }))
        gate(linesRow:Slider(L['Length'], {
            width = 0.5,
            min = 1,
            max = 20,
            step = 1,
            value = glow.Length,
            mixed = mixed('Length'),
            callback = function(value) set('Length', value, Apply.Look) end,
        }))
        local sizeRow = card:Row(rowH)
        gate(sizeRow:Slider(L['Thickness'], {
            width = 0.5,
            min = 1,
            max = 8,
            step = 1,
            value = glow.Thickness,
            mixed = mixed('Thickness'),
            callback = function(value) set('Thickness', value, Apply.Look) end,
        }))
        gate(sizeRow:Checkbox(L['Border'], {
            width = 0.5,
            tooltip = L['A dark band behind the lines.'],
            value = glow.Border,
            mixed = mixed('Border'),
            callback = function(checked) set('Border', checked, Apply.Look) end,
        }))
    end

    if Is('autocast') then
        local sparkRow = card:Row(rowH)
        gate(sparkRow:Slider(L['Particles'], {
            width = 0.5,
            min = 1,
            max = 16,
            step = 1,
            value = glow.Particles,
            mixed = mixed('Particles'),
            callback = function(value) set('Particles', value, Apply.Look) end,
        }))
        gate(sparkRow:Slider(L['Scale'], {
            width = 0.5,
            min = 0.5,
            max = 3,
            step = 0.1,
            value = glow.Scale,
            mixed = mixed('Scale'),
            callback = function(value) set('Scale', value, Apply.Look) end,
        }))
    end

    if Is('modern') then
        local procRow = card:Row(rowH)
        gate(procRow:Checkbox(L['Start Animation'], {
            width = 0.5,
            tooltip = L["Plays Blizzard's proc burst when the glow starts."],
            value = glow.StartAnim,
            mixed = mixed('StartAnim'),
            callback = function(checked) set('StartAnim', checked, Apply.Look) end,
        }))
        gate(procRow:Slider(L['Duration'], {
            width = 0.5,
            min = 0.5,
            max = 5,
            step = 0.1,
            value = glow.Duration,
            mixed = mixed('Duration'),
            callback = function(value) set('Duration', value, Apply.Look) end,
        }))
    end

    local offsetRow = opts.lastRow and card:Row(theme.rowHeightLast, 0) or card:Row(rowH)
    gate(offsetRow:Slider(L['X Offset'], {
        width = 0.5,
        min = -20,
        max = 20,
        step = 1,
        value = glow.XOffset,
        mixed = mixed('XOffset'),
        callback = function(value) set('XOffset', value, Apply.Look) end,
    }))
    gate(offsetRow:Slider(L['Y Offset'], {
        width = 0.5,
        min = -20,
        max = 20,
        step = 1,
        value = glow.YOffset,
        mixed = mixed('YOffset'),
        callback = function(value) set('YOffset', value, Apply.Look) end,
    }))
end

-- Card --

---@class KajiGlowSettingsCardConfig
---@field db NorskenCore.GlowSettings
---@field onChangeCallback fun(part: NorskenCore.Apply)?
---@field glowTypes NorskenCore.GlowType[]? the types offered, every one when nil
---@field modeDb table? holds GlowMode, which adds When to Glow beside Enable
---@field title string?

Kaji.premadeCards.GlowSettingsCard = {
    title = 'Glow Settings',

    ---@param card KajiGUIFluentCard
    ---@param config KajiGlowSettingsCardConfig
    ---@param gui KajiGUIInstance
    build = function(card, config, gui)
        local db = config.db
        local modeDb = config.modeDb
        local onChange = config.onChangeCallback

        -- Everything the Enable checkbox greys out
        local gated = {}
        local function UpdateGlowState()
            for _, widget in ipairs(gated) do
                widget:SetEnabled(db.Enabled)
            end
        end

        local enableRow = card:Row(gui.theme.rowHeight)
        enableRow:Checkbox(L['Enable Glow'], {
            width = 0.5,
            value = db.Enabled,
            callback = function(checked)
                db.Enabled = checked
                UpdateGlowState()
                if onChange then
                    onChange(Apply.Visibility)
                end
            end,
        })
        if modeDb then
            gated[#gated + 1] = enableRow:Dropdown(L['When to Glow'], {
                width = 0.5,
                options = {
                    { value = 'always', text = L['Always Glow'] },
                    { value = 'expiration', text = L['Expiration Glow'] },
                },
                value = modeDb.GlowMode,
                callback = function(value)
                    modeDb.GlowMode = value
                    if onChange then
                        onChange(Apply.Visibility)
                    end
                end,
            })
        end
        card:Separator()

        Kaji.GlowRows(card, db, function(key, value, part)
            db[key] = value
            if onChange then
                onChange(part)
            end
        end, {
            types = config.glowTypes,
            lastRow = true,
            gate = function(widget)
                gated[#gated + 1] = widget
                return widget
            end,
        })

        -- The Enable checkbox decides the rest once the card itself is on
        card:SetEnabledHandler(function(enabled)
            if enabled then
                UpdateGlowState()
            end
        end)
        UpdateGlowState()
    end,
}

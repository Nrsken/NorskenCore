---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local PixelStepper = Core.Pixel.PixelStepper
local ToTenths = Core.Pixel.ToTenths
local L = Core.L

--[[
# PositionCard

A frame's anchor points and offsets bound to a db table, the anchors picked on an AnchorPicker.
Points and offsets go in db.Position when it has one

## Example

page:PremadeCard('PositionCard', {
    title = L['Position'],
    db = db, -- Reads the anchor keys, AnchorUnit, the points, offsets and Strata
    onChangeCallback = Apply,
    showAnchorFrameType = true,
    showParentToAnchor = true, -- False for a secure frame, which mustn't change parent
    showNameplate = false, -- Offer the target's or focus' nameplate, db needs an AnchorUnit
    frameNames = names, -- A KajiGUIFrameNames for frames Select Frame can't find by a global name
    showStrata = false,
    disableAnchorFrom = false,
    sliderRange = { -2000, 2000 },
    frame = frame, -- One with its own scale, so the offset arrows step its pixel
    dbKeys = { selfPoint = 'SelfPoint', xOffset = 'X', yOffset = 'Y' }, -- Other names for those keys
    defaults = { selfPoint = 'TOP' }, -- Anchor From when db has none
})
]]

local pairs = pairs

---9-point anchor selector + offset sliders bound to a db table
Kaji.premadeCards.PositionCard = {
    title = 'Position Settings',

    ---@param card KajiGUIFluentCard
    ---@param config table
    ---@param gui KajiGUIInstance
    build = function(card, config, gui)
        local theme = gui.theme
        local db = config.db
        local dbKeys = config.dbKeys or {}
        local defaults = config.defaults or {}
        local onChange = config.onChangeCallback
        local showAnchorFrameType = config.showAnchorFrameType ~= false
        local showParentToAnchor = config.showParentToAnchor ~= false
        local showStrata = config.showStrata == true
        local sliderRange = config.sliderRange or { -2000, 2000 }
        local disableAnchorFrom = config.disableAnchorFrom == true
        -- The arrows move one physical pixel of the frame, as a nudge does
        local stepper = PixelStepper(config.frame)

        local selfPointKey = dbKeys.selfPoint or 'AnchorFrom'
        local xOffsetKey = dbKeys.xOffset or 'XOffset'
        local yOffsetKey = dbKeys.yOffset or 'YOffset'
        -- These stay on db itself when the points and offsets live in db.Position
        local rootKeys = {
            anchorFrameType = true, ParentFrame = true, anchorFrameParent = true, AnchorUnit = true, Strata = true,
        }

        local function getValue(key, default)
            local position = db.Position
            if not rootKeys[key] and position and position[key] ~= nil then
                return position[key]
            end
            if db[key] ~= nil then
                return db[key]
            end
            return default
        end

        local function setValue(key, val)
            if not rootKeys[key] and db.Position then
                db.Position[key] = val
            else
                db[key] = val
            end
            onChange()

            -- The anchor boxes follow the sliders, they only re-read and push nothing back
            Core.Anchors:OnExternalPositionChange()
        end

        local selfPointWidget, anchorPointWidget, xSlider, ySlider

        -- Sliders are set silently, as their callback writes the db and notifies the overlay
        -- And the overlay sets them again, a loop
        local function refreshPositionWidgets()
            selfPointWidget:SetValue(getValue(selfPointKey, defaults.selfPoint or 'CENTER'))
            anchorPointWidget:SetValue(getValue('AnchorTo', 'CENTER'))
            xSlider:SetValue(getValue(xOffsetKey, 0))
            ySlider:SetValue(getValue(yOffsetKey, 0))
        end

        local currentType = getValue('anchorFrameType', 'SCREEN')

        if showAnchorFrameType then
            local anchorTypeList = {
                SCREEN = L['Screen Center'],
                UIPARENT = L['Screen (UIParent)'],
                SELECTFRAME = L['Select Frame'],
                NAMEPLATE = config.showNameplate and L['Nameplate'] or nil,
            }

            card:Row(theme.rowHeight):Dropdown(L['Anchored To'], {
                width = 1,
                options = anchorTypeList,
                value = currentType,
                callback = function(key)
                    setValue('anchorFrameType', key)
                    -- SELECTFRAME adds a row and the anchor label changes with the type
                    card:Rebuild()
                end,
            })

            if currentType == 'NAMEPLATE' then
                card:Row(theme.rowHeight):Dropdown(L['Unit'], {
                    width = 1,
                    options = { target = L['Target'], focus = L['Focus'] },
                    value = db.AnchorUnit,
                    callback = function(key) setValue('AnchorUnit', key) end,
                })
            elseif currentType == 'SELECTFRAME' then
                local row2 = card:Row(theme.rowHeight)
                local names = config.frameNames
                local function describe(frameName)
                    return names and names.describe(frameName) or frameName
                end

                local frameInput
                frameInput = row2:EditBox(L['Frame'], {
                    width = 0.5,
                    tooltip = names and names.tooltip,
                    value = describe(getValue('ParentFrame', '')),
                    callback = function(val)
                        if names then
                            val = names.read(val) or getValue('ParentFrame', '')
                            frameInput:SetValue(describe(val))
                        end
                        setValue('ParentFrame', val ~= '' and val or nil)
                    end,
                })

                local frameChooser = gui:GetFrameChooser()
                row2:Button(L['Select Frame'], {
                    width = 0.5,
                    height = 24,
                    yOffset = -14,
                    callback = function()
                        frameChooser:Start(function(frameName, isPreview)
                            if frameName then
                                frameInput:SetValue(describe(frameName))
                                if not isPreview then
                                    setValue('ParentFrame', frameName)
                                end
                            end
                        end, getValue('ParentFrame', ''), names and names.find)
                    end,
                })

                if showParentToAnchor then
                    card:Row(theme.rowHeight):Checkbox(L['Set Parent to Anchor'], {
                        value = getValue('anchorFrameParent', false),
                        tooltip = L['Hides and fades along with the frame it is anchored to'],
                        callback = function(checked) setValue('anchorFrameParent', checked) end,
                    })
                end
            end
        end

        local row3 = card:Row(theme.rowHeightTall)
        selfPointWidget = row3:AnchorPicker(L['Anchor From'], {
            width = 0.5,
            value = getValue(selfPointKey, defaults.selfPoint or 'CENTER'),
            callback = function(val) setValue(selfPointKey, val) end,
        })
        if disableAnchorFrom then
            selfPointWidget:SetEnabled(false)
        end

        local anchorPointLabel = showAnchorFrameType and ((currentType == 'SELECTFRAME' or currentType == 'NAMEPLATE') and L["To Frame's"] or L["To Screen's"]) or
            L["To Frame's"]
        anchorPointWidget = row3:AnchorPicker(anchorPointLabel, {
            width = 0.5,
            value = getValue('AnchorTo', 'CENTER'),
            callback = function(val) setValue('AnchorTo', val) end,
        })

        local row4 = card:Row(showStrata and theme.rowHeight or theme.rowHeightLast, not showStrata and 0 or nil)
        xSlider = row4:Slider(L['X Offset'], {
            width = 0.5,
            min = sliderRange[1],
            max = sliderRange[2],
            step = 0.1,
            stepper = stepper,
            value = getValue(xOffsetKey, 0),
            callback = function(val) setValue(xOffsetKey, ToTenths(val)) end,
        })

        ySlider = row4:Slider(L['Y Offset'], {
            width = 0.5,
            min = sliderRange[1],
            max = sliderRange[2],
            step = 0.1,
            stepper = stepper,
            value = getValue(yOffsetKey, 0),
            callback = function(val) setValue(yOffsetKey, ToTenths(val)) end,
        })

        if showStrata then
            card:Row(theme.rowHeightLast, 0):Dropdown(L['Strata'], {
                width = 1,
                options = {
                    { key = 'TOOLTIP',           text = L['Tooltip'] },
                    { key = 'FULLSCREEN_DIALOG', text = L['Fullscreen Dialog'] },
                    { key = 'FULLSCREEN',        text = L['Fullscreen'] },
                    { key = 'DIALOG',            text = L['Dialog'] },
                    { key = 'HIGH',              text = L['High'] },
                    { key = 'MEDIUM',            text = L['Medium'] },
                    { key = 'LOW',               text = L['Low'] },
                    { key = 'BACKGROUND',        text = L['Background'] },
                },
                value = getValue('Strata', 'HIGH'),
                callback = function(key) setValue('Strata', key) end,
            })
        end

        -- Anchor From stays off after the manager's pass turns the card on
        -- Only set when asked for, as a card holds one handler
        if disableAnchorFrom then
            card:SetEnabledHandler(function(enabled)
                if enabled then
                    selfPointWidget:SetEnabled(false)
                end
            end)
        end

        -- Lets the anchors push dragged values back into the sliders
        card:OnExternalRefresh(refreshPositionWidgets)
    end,
}

---Re-syncs every live position card from the db, after a mover drag say
---The acquired set is exactly the live widgets, so no card list needs pruning
function InstanceMixin:RefreshPositionCards()
    for widget in pairs(self._acquired) do
        if widget._refreshPositions then
            widget._refreshPositions()
        end
    end
end

---@class NorskenCore
local Core = _G.NorskenCore
local ROW_HEIGHT_LAST = Core.Kaji.ROW_HEIGHT_LAST
local Shared = Core.GUISharedPages
local L = Core.L

local format = string.format
local strfind = string.find
local sort = table.sort
local ipairs = ipairs
local pairs = pairs

local IsAddOnLoaded = C_AddOns.IsAddOnLoaded

---@param one { text: string }
---@param other { text: string }
---@return boolean
local function ByText(one, other)
    return one.text < other.text
end

-- The window stays open in combat, where the movers are locked with their unit frames
local function ApplyOutOfCombat()
    Core:RunWhenSafe(Core.ApplyElvUIAnchors)
end

---@param page table
---@param reopen fun() shows the page again, once a mover is added or removed
function Shared:BuildCDMAnchor(page, reopen)
    -- Card 1 EllesmereUI
    if IsAddOnLoaded('EllesmereUI') then
        local infoHeight = 50
        page:Card(L['EllesmereUI']):Row(infoHeight, 0):Text(nil, {
            width = 1,
            height = infoHeight,
            autoHeight = true,
            bgMode = 'hide',
            text = format(L["Link frames to %s in EllesmereUI's unlock mode."], Core.CDM_ANCHOR),
        })
    end

    if not IsAddOnLoaded('ElvUI') then return end

    local E = _G.ElvUI[1]
    local entries = Core:GetCDMAnchorSettings().ElvUI

    -- A unit frame switched off in ElvUI keeps its mover in DisabledMovers
    local labels = {}
    for _, movers in ipairs({ E.CreatedMovers, E.DisabledMovers }) do
        for name, holder in pairs(movers) do
            local config = holder.mover.configString
            -- The frames, not their cast bars, power bars or aura bars
            if holder.types.SOLO and config and strfind(config, ',generalGroup', 1, true) then
                labels[name] = holder.mover.textString
            end
        end
    end

    local addOptions, hung = {}, {}
    for name, text in pairs(labels) do
        if not entries[name] then
            addOptions[#addOptions + 1] = { key = name, text = text }
        end
    end
    -- One whose module is off in ElvUI has no mover at all, so it keeps its key as a name
    for name in pairs(entries) do
        hung[#hung + 1] = { key = name, text = labels[name] or name }
    end
    sort(addOptions, ByText)
    sort(hung, ByText)

    -- Card 2 ElvUI
    page:Card(L['ElvUI']):Row(ROW_HEIGHT_LAST, 0):Dropdown(L['Add Mover'], {
        width = 1,
        options = addOptions,
        tooltip = format(L['Hangs an ElvUI mover off %s.'], Core.CDM_ANCHOR),
        callback = function(name)
            Core:AddElvUIAnchor(name)
            reopen()
        end,
    })

    -- Cards 3 and on, a position per mover
    local crossTexture = page.gui.theme.crossCustomTexture
    for _, mover in ipairs(hung) do
        page:PremadeCard('PositionCard', {
            title = mover.text,
            db = entries[mover.key],
            onChangeCallback = ApplyOutOfCombat,
            showAnchorFrameType = false,
            showParentToAnchor = false,
        }):HeaderButton({
            texture = crossTexture,
            size = 14,
            color = 'error',
            tooltip = format(L['Remove %s, it goes back where it was before.'], mover.text),
            onClick = function()
                Core:RemoveElvUIAnchor(mover.key)
                reopen()
            end,
        })
    end
end

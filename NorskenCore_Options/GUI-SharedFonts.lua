---@class NorskenCore
local Core = _G.NorskenCore
local Shared = Core.GUISharedPages
local L = Core.L
local ROW_HEIGHT_LAST = Core.Kaji.ROW_HEIGHT_LAST

---@param page table
function Shared:BuildFonts(page)
    local fontDB = Core:GetSharedSettings().globalMedia.profileFont

    local function Apply()
        Core:SharedSettingsChanged(Core.Enum.Apply.Text)
        Core:RefreshFontStyles()
    end

    local globalCard = page:Card(L['Global Font'])
    local globalRow = globalCard:Row(ROW_HEIGHT_LAST, 0)
    globalRow:Dropdown(L['Font'], {
        width = 0.5,
        media = 'font',
        value = fontDB.FontFace,
        searchable = true,
        callback = function(key)
            fontDB.FontFace = key
            Apply()
        end,
    })
    globalRow:Dropdown(L['Outline'], {
        width = 0.5,
        options = Core:GetOutlineOptions(),
        value = fontDB.Outline,
        callback = function(key)
            fontDB.Outline = key
            Apply()
        end,
    })

    globalCard:Separator()

    local infoHeight = 50
    globalCard:Row(infoHeight, 0):Text(page.gui:AccentText(L['Global Font Info']), {
        width = 1,
        height = infoHeight,
        autoHeight = true,
        bgMode = 'hide',
        text = {
            L['Font selected above is applied to all modules and blizzard texts that support it.'],
            L['Each module can override the global font with its own font face.'],
        },
    })
end

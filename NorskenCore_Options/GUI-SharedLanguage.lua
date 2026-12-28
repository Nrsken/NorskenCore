---@class NorskenCore
local Core = _G.NorskenCore
local ROW_HEIGHT_LAST = Core.Kaji.ROW_HEIGHT_LAST
local Shared = Core.GUISharedPages
local L = Core.L

local format = string.format

---@return table options for a dropdown, Auto first
local function LanguageOptions()
    -- Languages keep their own names so a reader can always find theirs
    local byKey, options = {}, {}
    for _, language in ipairs(Core.LANGUAGES) do
        byKey[language.key] = language
    end
    local client = byKey[Core:GetClientLanguage()]
    options[1] = { key = 'auto', text = format(L['Auto (%s)'], client and client.text or Core:GetClientLanguage()), font = client and client.font }
    for _, language in ipairs(Core.LANGUAGES) do
        options[#options + 1] = { key = language.key, text = language.text, font = language.font }
    end
    return options
end

---@param addon table
local function AskReload(addon)
    addon.GUI:ReloadPrompt(L['The new language shows after a reload.'])
end

---The language as a row of an addon's settings card
---@param card table
---@param addon table the addon whose window this is, it asks for the reload
function Shared:LanguageSetting(card, addon)
    card:SettingRows(Core:GetSharedSettings(), {
        {
            key = 'Language',
            label = L['Language'],
            tooltip = L['Auto follows the game client. Used on every character.'],
            options = LanguageOptions(),
        },
    }, function() AskReload(addon) end)
end

---@param page table
---@param addon table the addon whose window this is, it asks for the reload
function Shared:BuildLanguage(page, addon)
    local db = Core:GetSharedSettings()
    local card = page:Card(L['Language'])
    card:Row(ROW_HEIGHT_LAST, 0):Dropdown(L['Language'], {
        width = 0.5,
        options = LanguageOptions(),
        value = db.Language,
        tooltip = L['Auto follows the game client. Used on every character.'],
        callback = function(key)
            db.Language = key
            AskReload(addon)
        end,
    })

    card:Separator()

    local infoHeight = 50
    card:Row(infoHeight, 0):Text(page.gui:AccentText(L['Language Info']), {
        width = 1,
        height = infoHeight,
        autoHeight = true,
        bgMode = 'hide',
        text = {
            L['Text without a translation in the picked language shows in English.'],
            L['Fonts must include the characters of the picked language, or those letters show as boxes.'],
        },
    })
end

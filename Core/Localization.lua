---@class NorskenCore
local Core = select(2, ...)

-- Our own registry, as AceLocale drops every locale but the client's while the files load
-- so it can't follow a language picked in the options

local setmetatable = setmetatable
local GetLocale = GetLocale
local ipairs = ipairs
local pairs = pairs

-- The locales we ship, in the picker's order, with their own names
Core.LANGUAGES = {
    { key = 'enUS', text = 'English' },
    { key = 'deDE', text = 'Deutsch' },
    { key = 'esES', text = 'Español' },
    { key = 'frFR', text = 'Français' },
    { key = 'itIT', text = 'Italiano' },
    { key = 'ptBR', text = 'Português' },
    { key = 'ruRU', text = 'Русский' },
    -- Every client ships these fonts, so a Latin theme font can still show the names
    -- Listed in Blizzard_Fonts_Shared/Shared/Fonts.xml
    { key = 'koKR', text = '한국어', font = 'Fonts\\2002.TTF' },
    { key = 'zhCN', text = '简体中文', font = 'Fonts\\ARKai_T.ttf' },
    { key = 'zhTW', text = '繁體中文', font = 'Fonts\\blei00d.TTF' },
}

-- Client locales without a file of their own read the closest one
local CLIENT_FALLBACK = { enGB = 'enUS', esMX = 'esES' }
local clientLocale = GetLocale()
clientLocale = CLIENT_FALLBACK[clientLocale] or clientLocale

-- Keyed by the English text, a true value means the key itself
local english = {}
local translations = { [clientLocale] = {} }
local active = clientLocale ~= 'enUS' and translations[clientLocale] or nil
local language = clientLocale
local chosen = false
local pending = {}

local englishWriter = setmetatable({}, {
    __newindex = function(_, key, value)
        if english[key] == nil then
            english[key] = value == true and key or value
        end
    end,
})

-- Lookups ask the chosen language, then English, then show the key itself
Core.L = setmetatable({}, {
    __index = function(_, key)
        local value = active and active[key]
        if value == nil then
            value = english[key]
        end
        if value == nil then
            return key
        end
        return value
    end,
})

---The table a locale file writes its strings into, as L['Enable'] = 'Aktivieren'
---@param locale string
---@return table
function Core:NewLocale(locale)
    if locale == 'enUS' then
        return englishWriter
    end

    -- Core's locale files load before the saved choice, so until then every language is kept
    if not chosen then
        translations[locale] = translations[locale] or {}
    end

    return setmetatable({}, {
        __newindex = function(_, key, value)
            local strings = translations[locale]
            if strings then
                strings[key] = value
            end
        end,
    })
end

---Pick the language for this session, strings already shown keep theirs until a reload
---@param choice string 'auto' or a locale from LANGUAGES
function Core:SetLanguage(choice)
    language = choice ~= 'auto' and choice or clientLocale
    chosen = true

    for locale in pairs(translations) do
        if locale ~= language then
            translations[locale] = nil
        end
    end
    translations[language] = translations[language] or {}
    active = language ~= 'enUS' and translations[language] or nil

    -- The picker only changes the saved choice, so this runs once per session
    if pending then
        for _, build in ipairs(pending) do
            build()
        end
        pending = nil
    end
end

---Run build once the saved language is applied or right away when it already is
---Text a Core file translates at load would otherwise stay in the client's language
---@param build fun()
function Core:OnLanguageSet(build)
    if chosen then
        return build()
    end
    pending[#pending + 1] = build
end

---@return string locale the language strings are shown in
function Core:GetLanguage()
    return language
end

---@return string locale the client's own language, as Auto would pick it
function Core:GetClientLanguage()
    return clientLocale
end

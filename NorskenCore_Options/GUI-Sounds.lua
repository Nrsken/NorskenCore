---@class NorskenCore
local Core = _G.NorskenCore
---@class NorskenCore.GUISounds
local Sounds = {}
Core.GUISounds = Sounds
local L = Core.L
local ROW_HEIGHT_LAST = Core.Kaji.ROW_HEIGHT_LAST
local ROW_HEIGHT = Core.Kaji.ROW_HEIGHT

local CHANNEL_LABELS = {
    Master = L['Master'],
    SFX = L['Sound Effects'],
    Music = L['Music'],
    Ambience = L['Ambience'],
    Dialog = L['Dialog'],
}

local CHANNEL_OPTIONS = Core.ChoiceOptions(Core.SOUND_CHANNELS, CHANNEL_LABELS)

-- Sound names run long and channel names are short, so the sound takes most of the row
local SOUND_WIDTH = 0.65

---@class NorskenCore.GUISoundRow
---@field label string
---@field db table where the sound is saved
---@field soundKey string
---@field channelKey string? leaves the channel out without one
---@field set fun(key: string, value: string)
---@field mixed (fun(key: string): table?)? the values a multi edit holds, when they differ
---@field notice table? shown on the sound
---@field last boolean? the card's last row

---A sound with its channel, 'None' playing nothing
---The sound list plays each option without picking it, so there's no Test button
---@param card table
---@param config NorskenCore.GUISoundRow
function Sounds.SoundRow(card, config)
    local db, soundKey, channelKey = config.db, config.soundKey, config.channelKey
    local mixed = config.mixed
    local row = card:Row(config.last and ROW_HEIGHT_LAST or ROW_HEIGHT, config.last and 0 or nil)

    row:Dropdown(config.label, {
        width = channelKey and SOUND_WIDTH or 1,
        media = 'sound',
        searchable = true,
        value = db[soundKey],
        mixed = mixed and mixed(soundKey),
        notice = config.notice,
        callback = function(value) config.set(soundKey, value) end,
    })
    if channelKey then
        row:Dropdown(L['Channel'], {
            width = 1 - SOUND_WIDTH,
            options = CHANNEL_OPTIONS,
            value = db[channelKey],
            mixed = mixed and mixed(channelKey),
            callback = function(value) config.set(channelKey, value) end,
        })
    end
end

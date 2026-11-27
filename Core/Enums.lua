---@class NorskenCore
local Core = select(2, ...)

Core.Enum = {}

---@enum NorskenCore.DispelType
local DispelType = {
    -- Source: https://wago.tools/db2/SpellDispelType
    None = 0,
    Magic = 1,
    Curse = 2,
    Disease = 3,
    Poison = 4,
    Enrage = 9,
    Bleed = 11,
}
Core.Enum.DispelType = DispelType

---@enum NorskenCore.Apply
local Apply = {
    All = 0,
    Position = 1,   -- Anchor, offsets, strata
    Layout = 2,     -- Size, spacing, growth, counts
    Look = 3,       -- Textures, borders, backdrops
    Text = 4,       -- Fonts, sizes, outlines, text formats
    Color = 5,      -- Colors only, no texture or size changes
    Visibility = 6, -- What shows and when
    Animation = 7,  -- Start, loop and finish animations
}
Core.Enum.Apply = Apply

---@enum NorskenCore.ButtonStyle
local ButtonStyle = {
    Overlay = 1,
    Border = 2,
    BorderOverlay = 3,
}
Core.Enum.ButtonStyle = ButtonStyle

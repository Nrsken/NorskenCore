---@class NorskenCore
local Core = select(2, ...)
_G.NorskenCore = Core

local LibStub = LibStub

-- Kept off the addon table so addons don't inherit Core's OnInitialize and OnEnable
Core.Ace = LibStub('AceAddon-3.0'):NewAddon('NorskenCore', 'AceEvent-3.0')

---@type NorskenCore.Libraries
Core.Libs = {
    LSM = LibStub('LibSharedMedia-3.0'),
    LS = LibStub('LibSpecialization'),
}

-- KajiGUI's shared state, Core files fill it before KajiGUI loads
---@type Kaji
Core.Kaji = {}

Core.FrameMethods = {}
Core.ClearTexture = 0
Core.WhiteTexture = 'Interface\\Buttons\\WHITE8X8'
Core.QuestionMarkTexture = 134400
Core.RaidMarkerTexture = 'Interface\\TargetingFrame\\UI-RaidTargetingIcon_' -- Followed by the marker, 1 to 8
Core.GlobalZoom = 0.3
Core.GCD_SPELL = 61304
Core.FlatBackdrop = { bgFile = Core.WhiteTexture, edgeFile = Core.WhiteTexture, edgeSize = 1 }
Core.EdgeBackdrop = { edgeFile = Core.WhiteTexture, edgeSize = 1 }

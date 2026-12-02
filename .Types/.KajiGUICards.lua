---@meta

-- GlowSettingsCard --

---@class KajiGlowRowsOptions
---@field mixed (fun(key: NorskenCore.GlowKey): KajiGUIMixedEntry[]?)? where the glows edited together disagree
---@field types NorskenCore.GlowType[]? the types offered, every one when nil
---@field gate (fun(widget: table): table)? each widget passes through it, for a card's own enable
---@field lastRow boolean? the offsets row closes the card

---@class KajiGlowSettingsCardConfig
---@field db NorskenCore.GlowSettings
---@field onChangeCallback fun(part: NorskenCore.Apply)?
---@field glowTypes NorskenCore.GlowType[]? the types offered, every one when nil
---@field modeDb table? holds GlowMode, which adds When to Glow beside Enable
---@field title string?

-- LoadConditionsCard --

---@class KajiGUIClassSpecs
---@field name string
---@field color string
---@field mine boolean
---@field specs { id: number, name: string, icon: number }[]

---@meta

-- The saved glow Core/Glow draws, shaped by GLOW_TEMPLATE

---@alias NorskenCore.GlowKey 'Enabled'|'Type'|'ColorMode'|'Color'|'Lines'|'Particles'|'Frequency'|'Reverse'|'Length'|'Thickness'|'Border'|'Scale'|'StartAnim'|'Duration'|'XOffset'|'YOffset'

---@alias NorskenCore.GlowType 'modern'|'pixel'|'button'|'autocast'|'gcd'|'classic'

---@class NorskenCore.GlowSettings
---@field Enabled boolean
---@field Type NorskenCore.GlowType
---@field ColorMode string 'default', 'class' or 'custom' on a glow, a tint sub element has its own
---@field Color number[]
---@field Lines number pixel
---@field Particles number autocast sparkles per ring
---@field Frequency number how fast each type runs, see its builder
---@field Reverse boolean pixel and autocast run the other way
---@field Length number pixel
---@field Thickness number pixel
---@field Border boolean pixel
---@field Scale number autocast
---@field StartAnim boolean modern
---@field Duration number modern, seconds a loop
---@field XOffset number
---@field YOffset number

---@alias NorskenCore.GlowBuilder fun(glow: NorskenCore.Glow, settings: NorskenCore.GlowSettings, width: number, height: number, starting: boolean?)

-- The files in Core/Glow share it through the _ fields
---@class NorskenCore.GlowShared
---@field Builders table<string, NorskenCore.GlowBuilder> one per type, each type's file adds its own
---@field _ResolveColor fun(settings: NorskenCore.GlowSettings, tintable: boolean): number[]?
---@field _Tint fun(texture: Texture, color: number[]?)
---@field _Centre fun(texture: Texture, host: Frame, width: number, height: number, scale: number)
---@field _FlipBook fun(group: AnimationGroup, rows: number, columns: number, frames: number, duration: number, frameWidth: number?, frameHeight: number?): FlipBook
---@field _SetFlipBookDuration fun(group: NorskenCore.GlowAnimationGroup, duration: number)

-- Each type's group only has its own of these
---@class NorskenCore.GlowAnimationGroup : AnimationGroup
---@field loop FlipBook a flipbook type's loop, retimed by its speed
---@field slide Translation a pixel line's move
---@field dx number a pixel line's move this shape
---@field dy number
---@field duration number a flipbook loop's duration as asked for
---@field moves Translation[] an autocast sparkle's four moves

---@class NorskenCore.Glow : NorskenCore.AuraLevelHost
---@field parts table<string, Texture>
---@field groups table<string, NorskenCore.GlowAnimationGroup>
---@field onTexture fun(texture: Texture)?
---@field active table<string, true>
---@field masks MaskTexture[]
---@field frames table<string, Frame>
---@field pixelShape string? what the pixel glow's running lines were laid out for
---@field x number the offsets of the last Start
---@field y number
---@field released string? the file and line that released it, nil while subscribed

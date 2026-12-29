---@meta

-- What Core's aura look and triggers read, for NorskenAuras and NorskenUI's aura groups
-- Each shape follows its template in Core/Auras (Templates.lua, Triggers.lua)

-- Placing --

---@class NorskenCore.Position
---@field AnchorFrom string 'AUTO' on a text picks the side from AnchorTo
---@field AnchorTo string
---@field XOffset number in tenths of a unit, see Pixel.ToTenths
---@field YOffset number
---@field SelfPoint string? a dynamic group's own anchor, over its grow anchor

-- What NCApplyPosition places a frame from, a module's or display's settings
---@class NorskenCore.PositionedSettings
---@field Position NorskenCore.Position
---@field anchorFrameType string? 'SELECTFRAME' anchors to ParentFrame, 'NAMEPLATE' to AnchorUnit's, anything else to UIParent
---@field AnchorUnit string? one of Core.NAMEPLATE_UNITS, set wherever anchorFrameType can be 'NAMEPLATE'
---@field ParentFrame string? a frame's global name, set wherever anchorFrameType can be 'SELECTFRAME'
---@field anchorFrameParent boolean? on 'SELECTFRAME' it also takes ParentFrame as its parent
---@field Strata string? nil places at MEDIUM

-- What CreateAuraContainer and a display's SetLayout take
---@class NorskenCore.AuraContainerConfig
---@field width number?
---@field height number?
---@field elementWidth number?
---@field elementHeight number?
---@field layoutAxis number?
---@field anchorPoint string?
---@field containerPoint string? the host's own point, as the container sizes itself
---@field horizontalGrowthDirection number?
---@field verticalGrowthDirection number?
---@field elementSpacing number?
---@field lineSpacing number?
---@field groupSpacing number?
---@field groupLineSpacing number?
---@field maximumLineSize number? nil never wraps
---@field padding number?
---@field paddingLeft number?
---@field paddingRight number?
---@field paddingTop number?
---@field paddingBottom number?
---@field maxFrameCount number?
---@field sortMethod number?
---@field sortDirection number?
---@field hidePermanent boolean?
---@field forceNewLine boolean?
---@field disableMouse boolean?
---@field auraProcessingPolicy number?
---@field processAuraPolicyOptions NorskenCore.AuraProcessPolicyOptions?
---@field itemEnchantmentSortMethod number?
---@field itemEnchantmentSortDirection number?
---@field skin fun(button: NorskenCore.AuraDummyButton, branch: number)? set by SetLayout for the previews
---@field fill boolean? a slot's preview, which covers its host

-- ValidateProcessAuraPolicyOptions in Blizzard_CustomAuraContainer.lua (live 12.1.5)
---@class NorskenCore.AuraProcessPolicyOptions
---@field displayOnlyDispellableDebuffs boolean?
---@field ignoreBuffs boolean?
---@field ignoreDebuffs boolean?
---@field ignoreDispelDebuffs boolean?

-- A group's flow layout, ValidateAuraGroupLayoutOptions in Blizzard_CustomAuraContainer.lua
---@class NorskenCore.AuraGroupLayout
---@field elementSpacing number?
---@field lineSpacing number?
---@field groupSpacing number?
---@field groupLineSpacing number?
---@field forceNewLine boolean?
---@field elementWidth number?
---@field elementHeight number?
---@field layoutIndex number?

-- ValidateItemEnchantmentLayoutOptions
---@class NorskenCore.AuraEnchantLayout : NorskenCore.AuraGroupLayout
---@field placement number? a CustomAuraContainerItemEnchantmentPlacement

-- ValidateAuraDisplayOptions, what a group and a slot both take
---@class NorskenCore.AuraNativeOptions
---@field templateNames string[]?
---@field initializeFrame fun(button: NorskenCore.AuraButton)? the only time a button may be styled outside a restyle
---@field candidateFilters NorskenCore.AuraCandidateFilters?
---@field sortMethod number? the container's when nil
---@field sortDirection number?

-- ValidateAddAuraGroupOptions
---@class NorskenCore.AuraGroupOptions : NorskenCore.AuraNativeOptions
---@field layout NorskenCore.AuraGroupLayout? padded with the container's
---@field maxFrameCount number? the container's when nil

-- What AddFilteredGroup copies for each branch's group
---@class NorskenCore.AuraFilteredGroupOptions : NorskenCore.AuraGroupOptions
---@field initializeBranchFrame (fun(button: NorskenCore.AuraButton, branch: number))? initializeFrame told the branch

-- ValidateAddAuraSlotOptions
---@class NorskenCore.AuraSlotOptions : NorskenCore.AuraNativeOptions
---@field assistOnly boolean? ours, kept to units the player can help

-- ValidateAddItemEnchantmentOptions
---@class NorskenCore.AuraEnchantOptions
---@field templateNames string[]?
---@field initializeFrame fun(button: NorskenCore.AuraButton)?
---@field hidePermanent boolean? the container's when nil

-- Buttons --

-- What initializeFrame is handed, Blizzard_CustomAuraButton.lua and Blizzard_AuraButton.lua
---@class NorskenCore.AuraButton : Button
---@field SetIcon fun(self: NorskenCore.AuraButton, texture: Texture)
---@field ClearIcon fun(self: NorskenCore.AuraButton)
---@field SetDurationCooldown fun(self: NorskenCore.AuraButton, cooldown: Cooldown)
---@field SetDurationText fun(self: NorskenCore.AuraButton, fontString: FontString, options: NorskenCore.AuraDurationTextOptions?)
---@field ClearDurationText fun(self: NorskenCore.AuraButton)
---@field SetApplicationCount fun(self: NorskenCore.AuraButton, fontString: FontString, options: NorskenCore.AuraCountOptions?)
---@field ClearApplicationCount fun(self: NorskenCore.AuraButton)
---@field SetSpellName fun(self: NorskenCore.AuraButton, fontString: FontString)
---@field ClearSpellName fun(self: NorskenCore.AuraButton)
---@field SetCasterName fun(self: NorskenCore.AuraButton, fontString: FontString, options: NorskenCore.AuraCasterNameOptions?)
---@field ClearCasterName fun(self: NorskenCore.AuraButton)
---@field AddDispelTypeTexture fun(self: NorskenCore.AuraButton, texture: Texture, options: NorskenCore.AuraDispelTextureOptions?)
---@field ClearDispelTypeTextures fun(self: NorskenCore.AuraButton)
---@field AddPandemicRegion fun(self: NorskenCore.AuraButton, region: Region)
---@field SetApplicationBar fun(self: NorskenCore.AuraButton, statusBar: StatusBar, options: NorskenCore.AuraApplicationBarOptions)
---@field ClearApplicationBar fun(self: NorskenCore.AuraButton)
---@field SetDurationBar fun(self: NorskenCore.AuraButton, statusBar: StatusBar, options: NorskenCore.AuraDurationBarOptions?)
---@field ClearDurationBar fun(self: NorskenCore.AuraButton)
---@field AddAuraShownAnimation fun(self: NorskenCore.AuraButton, animationGroup: AnimationGroup)
---@field ClearAuraShownAnimations fun(self: NorskenCore.AuraButton)
---@field _animationStamp string? what ApplyAuraButtonAnimations last applied
---@field _animations table<string, NorskenCore.AnimationEntry>?
---@field SetHideTooltipInCombat fun(self: NorskenCore.AuraButton, hideInCombat: boolean)
---@field SetTooltipAnchorPoint fun(self: NorskenCore.AuraButton, point: string, offsetX: number?, offsetY: number?)
---@field SetCancelAuraButtons fun(self: NorskenCore.AuraButton, cancelAuraButtons: string?) click tokens, nil takes none

-- What AddSlot and AddItemEnchant hand back, which errors when indexed
---@alias NorskenCore.SecretAuraButton secret<NorskenCore.AuraButton>

-- The setters' options, all optional as the game fills its defaults
---@class NorskenCore.AuraDurationTextOptions
---@field binding DurationTextBinding?
---@field textFormatter NumericFormatter? ignored with a textFormat
---@field textFormat DurationTextBindingFormatOptions?
---@field textColor DurationTextBindingColorOptions?

---@class NorskenCore.AuraCountOptions
---@field formatter NumericFormatter?

---@class NorskenCore.AuraCasterNameOptions
---@field showRealmName boolean?
---@field useClassColors boolean?

---@class NorskenCore.AuraDispelTextureOptions
---@field showAlways boolean?
---@field showWhenHarmful boolean?
---@field showWhenHelpful boolean?
---@field showWithoutDispelType boolean?
---@field stealableFilter number? an Enum.CustomAuraButtonDispelTypeStealableFilter
---@field style number? an Enum.CustomAuraButtonDispelTypeTextureStyle
---@field customDispelAssetMap table<string, CustomAuraButtonDispelTypeTextureAsset>?
---@field customDispelColorMap table<string, colorRGB>?
---@field customDispelColorCurve ColorCurveObject?

---@class NorskenCore.AuraApplicationBarOptions
---@field maxApplications number
---@field minApplications number?
---@field interpolation number? an Enum.StatusBarInterpolation

---@class NorskenCore.AuraDurationBarOptions
---@field interpolation number?
---@field direction number? an Enum.StatusBarTimerDirection

-- C_DurationUtil.CreateDurationTextBinding's, which the stubs leave untyped (live 12.1.5)
---@class DurationTextBinding
---@field SetToDefaults fun(self: DurationTextBinding)
---@field SetTextFormat fun(self: DurationTextBinding, formatString: string, components: DurationTextBindingFormatComponent[])
---@field SetFormatter fun(self: DurationTextBinding, formatter: NumericFormatter)
---@field SetFontString fun(self: DurationTextBinding, fontString: FontString)
---@field SetEnabled fun(self: DurationTextBinding, enabled: boolean)
---@field SetDuration fun(self: DurationTextBinding, duration: DurationObject)

-- A preview stand-in answering the button's methods (Preview.lua), what each one was handed
---@class NorskenCore.AuraDummyButton : NorskenCore.AuraButton
---@field _icon Texture?
---@field _cooldown Cooldown?
---@field _count FontString?
---@field _countFormatter NumericFormatter?
---@field _time FontString?
---@field _timeOptions NorskenCore.AuraDurationTextOptions?
---@field _name FontString?
---@field _caster FontString?
---@field _casterOptions NorskenCore.AuraCasterNameOptions?
---@field _dispel AuraPreviewDispel[] reused, _dispelCount of them in use
---@field _dispelCount number
---@field _pools AuraPreviewPool[] textures, then font strings
---@field _auraEntry AuraDisplayEntry? built once by its display's skin
---@field _skinned true?
---@field _binding DurationTextBinding? made on its first duration text
---@field _duration DurationObject?
---@field _start number? when its fake aura started
---@field _length number?
---@field _expiration number

-- Dummies a preview flows in front of the auras, the weapon enchants
---@class NorskenCore.AuraPreviewLead
---@field count number
---@field config NorskenCore.AuraContainerConfig
---@field spells number[]

-- Triggers --

---@class NorskenCore.AuraTriggerBranch
---@field type string? this branch's base, 'HELPFUL' or 'HARMFUL'
---@field tokens table<string, boolean>? filter string tokens, false negates
---@field candidates NorskenCore.AuraCandidateFilters?
---@field shipped NorskenCore.AuraShippedList? the preset list a spell condition follows

-- What a branch stores and Compile hands the game, see ValidateCandidateFilters
---@class NorskenCore.AuraCandidateFilters
---@field includeSpellIDs table<number, string|true>? a stored list keeps each spell's group, a compiled one true
---@field excludeSpellIDs table<number, string|true>?
---@field includeDispelTypes table<string, true>?
---@field excludeDispelTypes table<string, true>?
---@field maxDuration number? the aura's full duration, not what's left
---@field processedAuraType number? an AuraUtil.AuraUpdateChangedType, needs the ProcessAura policy
---@field isFromPlayerOrPlayerPet boolean?
---@field isRoleAura boolean?
---@field isPriorityAura boolean?
---@field isStealable boolean?
---@field nameplateShowAll boolean?
---@field nameplateShowPersonal boolean?
---@field canApplyAura boolean?
---@field isBossAura boolean?
---@field isBossOrRoleAura boolean?

-- What Compile makes of a branch, one aura group or slot
---@class NorskenCore.AuraCompiledBranch
---@field filterString string
---@field candidateFilters NorskenCore.AuraCandidateFilters?
---@field type string 'HELPFUL' or 'HARMFUL'

---@class NorskenCore.AuraShippedList
---@field list string the preset's key
---@field field string the candidate field the list fills
---@field Added table<number, string>? spells added to the list, by group
---@field Removed table<number, true|'hidden'>? shipped spells switched off

-- Every field a trigger has, as AuraTriggers:New takes them
---@class NorskenCore.AuraTriggerOverrides
---@field Type string?
---@field Unit string?
---@field Base string?
---@field Preset string?
---@field Added table<number, string>?
---@field Removed table<number, true|'hidden'>?
---@field SpellIDs number[]?
---@field OnlyMine boolean?
---@field branches NorskenCore.AuraTriggerBranch[]?

---@class NorskenCore.AuraTrigger : NorskenCore.AuraTriggerOverrides
---@field Type string 'AuraFilter' or 'Preset', 'SpellIDs' on old saves
---@field Unit string? an AuraTriggers.UnitOptions value, standalone displays only
---@field Base string? 'HELPFUL' or 'HARMFUL', for every branch
---@field Preset string? a preset key, Type 'Preset'
---@field Added table<number, string>? spells added to the preset's list, by group
---@field Removed table<number, true|'hidden'>? shipped spells switched off
---@field SpellIDs number[]? old saves only
---@field OnlyMine boolean?
---@field branches NorskenCore.AuraTriggerBranch[]?

---@class NorskenCore.AuraPresetSpells
---@field group string a Premade.Groups key
---@field ids number[]

---@class NorskenCore.AuraPreset
---@field key string
---@field name string
---@field spellField string? the candidate field its spells fill, editable presets only
---@field spells NorskenCore.AuraPresetSpells[]? editable presets only
---@field branches NorskenCore.AuraTriggerBranch[]

---@class NorskenCore.AuraPresetEntry
---@field key string
---@field text string
---@field isPreset true

-- Look --

-- An aura group's container settings, optional as NorskenAuras types every display as one
---@class NorskenCore.AuraGroupSettings
---@field Layout NorskenCore.DynamicGroupConfig?
---@field Trigger (NorskenCore.AuraTrigger|string)?
---@field maxFrameCount number? auras per trigger
---@field previewLimit number?
---@field sortMethod string? an AuraContainerSortMethod key
---@field sortDirection string? an AuraContainerSortDirection key

-- What InitAuraButton builds on a button and ApplyAuraLook keeps up to date
---@class NorskenCore.AuraButtonRefs
---@field button NorskenCore.AuraButton the real button, not AddSlot's secret-wrapped one
---@field inner Frame the icon's own area
---@field icon Texture
---@field cooldown Cooldown
---@field borderHost Frame
---@field borders NorskenCore.AuraBorder[]
---@field tints NorskenCore.AuraTextureHost[]
---@field auraTypes NorskenCore.AuraTextureHost[] each aura type texture's frame
---@field textHost Frame
---@field textHosts NorskenCore.AuraTextHost[]
---@field pandemic Texture
---@field levelOf fun(n: number): number the level sub element n gets
---@field levelBase number
---@field listLevel (fun(n: number): number)|false|nil the look's levelOf
---@field dispelBound (string|table<string, colorRGB>)[]? what was last handed to AddDispelTypeTexture
---@field dispelIcon Texture?

-- A border sub element's frame, see StyleBorder
---@class NorskenCore.AuraBorder : Frame
---@field edges Texture[] top, bottom, left, right

-- A tint or an aura type texture, on a frame of its own
---@class NorskenCore.AuraTextureHost : Frame
---@field texture Texture

-- Anything LevelElements levels by its frame
---@class NorskenCore.AuraLevelHost
---@field host Frame

-- A text's frame on an aura button and its font string per role
---@class NorskenCore.AuraTextHost : NorskenCore.AuraLevelHost
---@field strings table<string, FontString>

-- A bar layer's ticks for one tick sub element
---@class NorskenCore.AuraTickSet
---@field hosts Frame[]
---@field level number?

-- What ExpandText asks about the display's triggers, NorskenAuras passes CDM
---@class NorskenCore.AuraTextReader
---@field previewing boolean?
---@field GetTriggerName fun(self: NorskenCore.AuraTextReader, trigger: table): string?
---@field GetTriggerTexture fun(self: NorskenCore.AuraTextReader, trigger: table): (number|string)?

-- What PrepareAuraGroup seeds and reads
---@class NorskenCore.AuraGroupLook
---@field SubRegions NorskenCore.SubElement[]?
---@field Style table<string, any> read through ICON_STYLE_TEMPLATE

---@class NorskenCore.TimerText
---@field FontFace string
---@field FontSize number
---@field FontOutline string
---@field Color number[]
---@field AnchorTo string
---@field XOffset number
---@field YOffset number

---@class NorskenCore.IconStyle
---@field Width number
---@field Height number
---@field KeepAspectRatio boolean
---@field UseGlobalZoom boolean
---@field Zoom number its own, read with UseGlobalZoom off
---@field Color number[]
---@field Desaturate boolean
---@field IconSource string
---@field IconShow boolean
---@field Tooltip boolean
---@field TooltipHideInCombat boolean?
---@field Alpha number
---@field DrawSwipe boolean
---@field Reverse boolean
---@field DrawEdge boolean
---@field SwipeColor number[]
---@field ShowGCD boolean
---@field HideCountdown boolean
---@field DispelIcon boolean
---@field DispelIconSize number
---@field DispelIconPosition NorskenCore.Position? nil is the top right corner
---@field TimerText NorskenCore.TimerText
---@field Texture string? texture displays, a file ID, path or atlas name drawn in place of an icon
---@field BlendMode BlendMode? texture displays
---@field Mirror boolean? texture displays
---@field Rotation number? texture displays, degrees

---@class NorskenCore.FontShadow
---@field Enabled boolean
---@field Color number[]
---@field OffsetX number
---@field OffsetY number

-- One class for every kind, as an alias read through a library path turns into a plain table
---@class NorskenCore.SubElement
---@field type 'text'|'border'|'auratype'|'tick'|'tint'|'glow'
---@field Enabled boolean
---@field Color number[]
---@field EachPip boolean? text and border, copied onto every pip of a split bar
---@field Text string? text
---@field FontFace string? text
---@field FontOutline string? text
---@field FontShadow NorskenCore.FontShadow? text
---@field FontSize number? text
---@field GlobalTimeColor boolean? text, the shared Duration Text colors for %p and %t
---@field UseAllDottedColor boolean? text, only one with %dotted reads it
---@field AllDottedColor number[]? text
---@field TimeFormat string? text
---@field PrecisionBelow number? text
---@field Precision number? text
---@field NumberFormat string? text
---@field Decimals number? text
---@field HideZero boolean? text
---@field NameFormat string? text
---@field NameColor string? text
---@field CasterClassColor boolean? text
---@field CasterRealm boolean? text
---@field Rotation string? text
---@field Justify string? text
---@field WidthMode string? text
---@field FixedWidth number? text
---@field WordWrap boolean? text
---@field BoundTo string? text, 'none', 'frame' or another text's place in the list
---@field Position NorskenCore.Position? text
---@field Size number? border
---@field Offset number? border
---@field DispelColor boolean? border, the dispel highlight's
---@field DispelAlpha number? border
---@field ShowHelpful boolean? auratype
---@field ShowHarmful boolean? auratype
---@field DispelUntyped boolean? auratype and tint
---@field Alpha number? auratype
---@field Placement string? tick
---@field Placements string? tick
---@field Thickness number? tick and glow
---@field AutoLength boolean? tick
---@field Length number? tick and glow
---@field Texture string? tint, empty for a flat color
---@field Solid boolean? tint
---@field ColorMode string? tint and glow
---@field Type string? glow, the rest of the glow keys are NorskenCore.GlowSettings'
---@field Lines number? glow
---@field Particles number? glow
---@field Frequency number? glow
---@field Reverse boolean? glow
---@field Border boolean? glow
---@field Scale number? glow
---@field StartAnim boolean? glow
---@field Duration number? glow
---@field XOffset number? glow
---@field YOffset number? glow

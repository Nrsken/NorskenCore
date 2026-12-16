---@meta

-- Types for what NorskenCore injects onto Blizzard's widgets (Core/InjectAPI.lua, Core/Pixel.lua, Core/FontCore.lua)

-- Font styling API injected onto FontString / Font / EditBox metatables (see Core/FontCore.lua).
---@class Font ---@diagnostic disable-line: class-shadows-builtin
local Font

---@class EditBox ---@diagnostic disable-line: class-shadows-builtin
---@field NCSetTextInsets fun(self: EditBox, left: number, right: number, top: number, bottom: number) Pixel-snapped SetTextInsets, the text a quarter pixel right and up
local EditBox

---Font face, size, outline and shadow in one call, applied again on a profile or global font change
---
---[Documentation](https://github.com/Nrsken/NorskenUI/blob/PTR/Docs/API.md#setfontstyle)
---@param source? string|table settings block, LSM name or path, nil for the global font
---@param size? number overrides the block's
---@param outline? string overrides the block's
---@param shadow? table overrides the block's
---@param skip? boolean set by RefreshFontStyles so it doesn't register again
---@param setOwner? boolean point an owning Button/CheckButton's state font objects at ours
---@return boolean applied
function Font:SetFontStyle(source, size, outline, shadow, skip, setOwner) end

---Anchor a string to its config anchor and justify both axes from it, TOPRIGHT as RIGHT and TOP
---Runs after SetFontStyle, as SetFontObject resets the justify
---
---[Documentation](https://github.com/Nrsken/NorskenUI/blob/PTR/Docs/API.md#setfontjustify)
---@param source table|string settings block with a Position.AnchorFrom or an anchor point
---@param parent? Frame its parent by default
---@param offsetX? number
---@param offsetY? number
---@param skip? boolean set by RefreshFontStyles so it doesn't register again
---@param bound? table a second SetPoint argument list for a fixed width or a list of them
---@param flip? boolean flips the X offset for an anchor on the parent's right
---@return boolean applied
function Font:SetFontJustify(source, parent, offsetX, offsetY, skip, bound, flip) end

---Style a FontString / Font / EditBox in one call. See `Font:SetFontStyle`.
---
---[Documentation](https://github.com/Nrsken/NorskenUI/blob/PTR/Docs/API.md#setfontstyle)
---@param source? string|table settings block, LSM name or path, nil for the global font
---@param size? number overrides the block's
---@param outline? string overrides the block's
---@param shadow? table overrides the block's
---@param skip? boolean set by RefreshFontStyles so it doesn't register again
---@param setOwner? boolean point an owning Button/CheckButton's state font objects at ours
---@return boolean applied
function EditBox:SetFontStyle(source, size, outline, shadow, skip, setOwner) end

---Anchor a string to its config anchor and align both axes. See `Font:SetFontJustify`.
---
---[Documentation](https://github.com/Nrsken/NorskenUI/blob/PTR/Docs/API.md#setfontjustify)
---@param source table|string settings block with a Position.AnchorFrom or an anchor point
---@param parent? Frame its parent by default
---@param offsetX? number
---@param offsetY? number
---@param skip? boolean set by RefreshFontStyles so it doesn't register again
---@param bound? table a second SetPoint argument list for a fixed width or a list of them
---@param flip? boolean flips the X offset for an anchor on the parent's right
---@return boolean applied
function EditBox:SetFontJustify(source, parent, offsetX, offsetY, skip, bound, flip) end

---@class Frame ---@diagnostic disable-line: class-shadows-builtin
---@field SetBackgroundColor fun(self: Frame, r: number, g: number, b: number, a: number?)
---@field SetBackgroundTexture fun(self: Frame, path: string?)
---@field UpdateBackdropFromDB fun(self: Frame, db: table)
---@field SetBorderColor fun(self: Frame, r: number, g: number, b: number, a: number?)
---@field SetBackdropShown fun(self: Frame, shown: boolean) Show/hide the background and the edges together
---@field NCSetSize fun(self: Frame, width: number, height?: number, ...) Pixel-snapped SetSize (falls back to width for height)
---@field NCSetWidth fun(self: Frame, width: number, ...) Pixel-snapped SetWidth
---@field NCSetHeight fun(self: Frame, height: number, ...) Pixel-snapped SetHeight
---@field NCSetPoint fun(self: Frame, point: string, arg2?: any, arg3?: any, arg4?: any, arg5?: any, ...) SetPoint with numeric offsets snapped to the pixel grid
---@field NCSetInside fun(self: Frame, anchor?: table, xOffset?: number, yOffset?: number, anchor2?: table) Anchor inset to a frame's corners (defaults 1px)
---@field NCSetGridPoint fun(self: Frame, point: string, relativeTo?: Frame|string, relativePoint?: string, offsetX?: number, offsetY?: number) SetPoint but snaps the resulting edges onto the pixel grid (for anchoring to off-grid frames)
---@field NCRefreshGridPoint fun(self: Frame, relativeTo?: Frame) places it again where its last NCSetGridPoint put it, after a resize or onto relativeTo
---@field NCDisablePixelSnap fun(self: Frame) Disable Blizzard's grid snapping / texel bias on this object
---@field NCAddBorders fun(self: Frame, inset: number?, keepPixelSnap: boolean?) Four 1px OVERLAY edges, inset from the frame's edges (default 0); does nothing on a frame that has them
---@field NCSnapBackdrop fun(self: Frame) Draws the background inset and edges in the frame's own pixels, after its scale changes
---@field SetBorderLayer fun(self: Frame, layer: string, sublevel?: number) Set the draw layer of all 4 edges (e.g. 'ARTWORK', 'OVERLAY')
---@field SetBorderParent fun(self: Frame, parent: Frame) Draw the edges from another frame (one above a statusbar fill)
---@field SetBorderShown fun(self: Frame, shown: boolean) Show/hide all 4 edges
---@field NCApplyOnUpdate fun(self: Frame, throttle?: number, callback?: fun(self: Frame, elapsed: number)) Run callback at most once every throttle seconds; replaces the OnUpdate script, no arguments clears it
---@field NCSetScheduledUpdate fun(self: Frame, callback: fun(self: Frame), whenVisible?: boolean) Install a coalesced one-shot handler; arm it with ScheduleUpdate
---@field NCScheduleUpdate fun(self: Frame) Arm the SetScheduledUpdate handler to run once next frame; repeated calls coalesce
---@field SetOnUpdateMode fun(self: Frame, mode: number) Set the OnUpdateMode (Enum.OnUpdateMode) for this frame; see docs for details
---@field NCFitBackdropToText fun(self: Frame, fontString: FontString, text: string, padX: number, padY: number, force?: boolean): boolean Size the backdrop to the widest string sharing text's digit shape; returns true if it resized
---@field SetAlphaFromBoolean fun(self: Frame, value: boolean|number|nil, alphaIfTrue?: number, alphaIfFalse?: number)
---@field CreateAuraContainer fun(self: Frame, config: NorskenCore.AuraContainerConfig): NorskenCore.AuraContainer?
---@field container NorskenCore.AuraContainer?
local Frame

-- The config keys Container.lua copies onto a container for its groups and slots
---@class NorskenCore.AuraElementOptions
---@field maxFrameCount number?
---@field sortMethod number
---@field sortDirection number
---@field hidePermanent boolean?
---@field elementSpacing number?
---@field lineSpacing number?
---@field groupSpacing number?
---@field groupLineSpacing number?
---@field forceNewLine boolean?
---@field elementWidth number?
---@field elementHeight number?

-- Native methods from Blizzard_CustomAuraContainer.lua and its flow layout (live 12.1.5)
---@class NorskenCore.AuraContainer : Frame
---@field AddAuraGroup fun(self: NorskenCore.AuraContainer, groupKey: string, filterString: string, options: NorskenCore.AuraGroupOptions?)
---@field AddAuraSlot fun(self: NorskenCore.AuraContainer, slotKey: string, filterString: string, options: NorskenCore.AuraNativeOptions?): NorskenCore.SecretAuraButton?
---@field AddItemEnchantment fun(self: NorskenCore.AuraContainer, slot: number, options: NorskenCore.AuraEnchantOptions?): NorskenCore.SecretAuraButton?
---@field SetItemEnchantmentEnabled fun(self: NorskenCore.AuraContainer, slot: number, enabled: boolean)
---@field SetAuraGroupFilterString fun(self: NorskenCore.AuraContainer, groupKey: string, filterString: string)
---@field SetAuraGroupMaxFrameCount fun(self: NorskenCore.AuraContainer, groupKey: string, maxFrameCount: number)
---@field SetAuraGroupCandidateFilters fun(self: NorskenCore.AuraContainer, groupKey: string, candidateFilters: NorskenCore.AuraCandidateFilters?)
---@field SetAuraGroupSortMethod fun(self: NorskenCore.AuraContainer, groupKey: string, sortMethod: number, sortDirection: number)
---@field SetAuraGroupLayout fun(self: NorskenCore.AuraContainer, groupKey: string, layoutOptions: NorskenCore.AuraGroupLayout)
---@field SetAuraSlotFilterString fun(self: NorskenCore.AuraContainer, slotKey: string, filterString: string)
---@field SetAuraSlotCandidateFilters fun(self: NorskenCore.AuraContainer, slotKey: string, candidateFilters: NorskenCore.AuraCandidateFilters?)
---@field SetAuraSlotSortMethod fun(self: NorskenCore.AuraContainer, slotKey: string, sortMethod: number, sortDirection: number)
---@field SetAuraProcessingPolicy fun(self: NorskenCore.AuraContainer, policy: number, options: NorskenCore.AuraProcessPolicyOptions?)
---@field SetItemEnchantmentSortMethod fun(self: NorskenCore.AuraContainer, sortMethod: number, sortDirection: number)
---@field SetItemEnchantmentLayout fun(self: NorskenCore.AuraContainer, layoutOptions: NorskenCore.AuraEnchantLayout)
---@field SetFlowLayoutAxis fun(self: NorskenCore.AuraContainer, layoutAxis: number)
---@field SetFlowLayoutAnchorPoint fun(self: NorskenCore.AuraContainer, anchorPoint: string)
---@field SetFlowLayoutGrowthDirection fun(self: NorskenCore.AuraContainer, horizontalDirection: number, verticalDirection: number)
---@field SetFlowLayoutPadding fun(self: NorskenCore.AuraContainer, left: number, right: number, top: number, bottom: number)
---@field SetFlowLayoutMaximumLineSize fun(self: NorskenCore.AuraContainer, maximumLineSize: number?)
---@field GetUnit fun(self: NorskenCore.AuraContainer): string?
-- Container.lua's own state
---@field _options NorskenCore.AuraElementOptions
---@field _processAuraPolicy boolean?
---@field _processAuraPolicyOptions NorskenCore.AuraProcessPolicyOptions?
---@field _filterBindings NorskenCore.AuraBinding[]
---@field _groupCaps table<number, number>
---@field _groupKeys string[]
---@field _groupIdentity table<number, boolean>
---@field _groupNarrowing table<number, true>
---@field _parkedSlots table<number, true>
---@field _slotPushed table<number, NorskenCore.AuraCandidateFilters>
---@field _slotKeys string[]
---@field _slotFilters string[]
---@field _slotCandidates table<number, NorskenCore.AuraCandidateFilters>
---@field _slotShown table<number, boolean>
---@field _slotIdentity table<number, boolean>
---@field _slotNarrowing table<number, true>
---@field _slotAssistOnly table<number, true>
---@field _needsAssist true?
---@field _needsVisible true?
---@field _gateWatcher NorskenCore.AuraGateWatcher?
---@field _unitCanAssist boolean?
---@field _unitAlwaysHelpful boolean?
---@field _unitInvisible true?
---@field AddGroup fun(self: NorskenCore.AuraContainer, filter: string, options: NorskenCore.AuraGroupOptions): string, number
---@field AddSlot fun(self: NorskenCore.AuraContainer, filter: string, options: NorskenCore.AuraSlotOptions): NorskenCore.SecretAuraButton?, string, number
---@field SetSlotShown fun(self: NorskenCore.AuraContainer, index: number, shown: boolean)
---@field SetSlotCandidates fun(self: NorskenCore.AuraContainer, index: number, candidateFilters: NorskenCore.AuraCandidateFilters?)
---@field SetSlotFilterString fun(self: NorskenCore.AuraContainer, index: number, filter: string)
---@field StopUnitGate fun(self: NorskenCore.AuraContainer)
---@field AddFilteredGroup fun(self: NorskenCore.AuraContainer, trigger: (NorskenCore.AuraTrigger|string)?, options: NorskenCore.AuraFilteredGroupOptions): string[]
---@field ReapplyFilters fun(self: NorskenCore.AuraContainer)
---@field RebindFilteredGroups fun(self: NorskenCore.AuraContainer, trigger: (NorskenCore.AuraTrigger|string)?)
---@field EnsureProcessAuraPolicy fun(self: NorskenCore.AuraContainer, candidateFilters: NorskenCore.AuraCandidateFilters?)
---@field SetItemEnchantLayout fun(self: NorskenCore.AuraContainer, options: NorskenCore.AuraEnchantLayout?)
---@field AddItemEnchant fun(self: NorskenCore.AuraContainer, slot: number, options: NorskenCore.AuraEnchantOptions): NorskenCore.SecretAuraButton?
---@field SetUnit fun(self: NorskenCore.AuraContainer, unit: string)
---@field UpdateAllAuras fun(self: NorskenCore.AuraContainer)
---@field UpdateUnitGate fun(self: NorskenCore.AuraContainer): boolean
---@field ApplyLayout fun(self: NorskenCore.AuraContainer, config: NorskenCore.AuraContainerConfig)
---@field SetEnabled fun(self: NorskenCore.AuraContainer, enabled: boolean) Blizzard_AuraContainer.lua AuraContainerSharedMixin

---@class NorskenCore.AuraHostFrame : Frame
---@field container NorskenCore.AuraContainer?
---@field CreateAuraContainer fun(self: NorskenCore.AuraHostFrame, config: NorskenCore.AuraContainerConfig): NorskenCore.AuraContainer?

---Strip Blizzard art: the mode picks the textures, the action what happens to them.
---
---[Documentation](https://github.com/Nrsken/NorskenUI/blob/PTR/Docs/API.md#ncstriptextures)
---@param mode? string nil (clear) | 'Alpha' | 'ClearHide' | 'Kill' | 'Keyed' | 'Layer' | 'Atlas'
---@param arg? string|string[] 'Keyed': the action for every texture it reaches ('Alpha', 'ClearHide', 'Kill'), clear by default · 'Layer'/'Atlas': the draw layer(s) or atlas name(s) to hide
function Frame:NCStripTextures(mode, arg) end

---The background, 0.8 black until coloured; NCAddBorders adds edges. Once per frame.
---
---[Documentation](https://github.com/Nrsken/NorskenUI/blob/PTR/Docs/API.md#nccreatebackdrop)
---@param inset? number from the frame's edges, default 1 so edges at 0 sit around it
---@param insetY? number vertical inset, default `inset`; negatives sit outside the frame
function Frame:NCCreateBackdrop(inset, insetY) end

---Return true if a NorskenUI backdrop was already added.
---
---[Documentation](https://github.com/Nrsken/NorskenUI/blob/PTR/Docs/API.md#nchasbackdrop)
---@return boolean hasBackdrop
function Frame:NCHasBackdrop() end

---Hide safely and reparent to the shared hidden frame.
---
---[Documentation](https://github.com/Nrsken/NorskenUI/blob/PTR/Docs/API.md#ncbanish)
---@param ... string? optional child keys to traverse first, e.g. 'Inset'
function Frame:NCBanish(...) end

---Take the frame onto its picked frame as parent or back off it, as its settings ask
---@param Config NorskenCore.PositionedSettings
---@param home? Frame its parent while not on its picked frame, nil for the one it had before
---@return Frame? picked nil while not on a picked frame or before that frame exists
function Frame:NCParentToAnchor(Config, home) end

---Position the frame from a config table.
---
---[Documentation](https://github.com/Nrsken/NorskenUI/blob/PTR/Docs/API.md#ncapplyposition)
---@param Config NorskenCore.PositionedSettings
---@param extraX? number added to the saved offset, not stored
---@param extraY? number
function Frame:NCApplyPosition(Config, extraX, extraY) end

---Walk child FontStrings and apply a font style.
---
---[Documentation](https://github.com/Nrsken/NorskenUI/blob/PTR/Docs/API.md#ncstylechildfontstrings)
---@param source any
---@param getSize fun(fontString: FontString, parent: Frame): number?
---@param outline? string
---@param shadow? table
---@param skip? boolean
---@param setOwner? boolean
function Frame:NCStyleChildFontStrings(source, getSize, outline, shadow, skip, setOwner) end

---@class Button ---@diagnostic disable-line: class-shadows-builtin
---@field SetBackgroundColor fun(self: Button, r: number, g: number, b: number, a: number?)
---@field SetBackgroundTexture fun(self: Button, path: string?)
---@field UpdateBackdropFromDB fun(self: Button, db: table)
---@field SetBorderColor fun(self: Button, r: number, g: number, b: number, a: number?)
---@field SetBackdropShown fun(self: Button, shown: boolean) Show/hide the background and the edges together
---@field NCSetSize fun(self: Button, width: number, height?: number, ...) Pixel-snapped SetSize (falls back to width for height)
---@field NCSetWidth fun(self: Button, width: number, ...) Pixel-snapped SetWidth
---@field NCSetHeight fun(self: Button, height: number, ...) Pixel-snapped SetHeight
---@field NCSetPoint fun(self: Button, point: string, arg2?: any, arg3?: any, arg4?: any, arg5?: any, ...) SetPoint with numeric offsets snapped to the pixel grid
---@field NCSetInside fun(self: Button, anchor?: table, xOffset?: number, yOffset?: number, anchor2?: table) Anchor inset to a frame's corners (defaults 1px)
---@field NCSetGridPoint fun(self: Button, point: string, relativeTo?: Frame|string, relativePoint?: string, offsetX?: number, offsetY?: number) SetPoint but snaps the resulting edges onto the pixel grid (for anchoring to off-grid frames)
---@field NCRefreshGridPoint fun(self: Button, relativeTo?: Frame) places it again where its last NCSetGridPoint put it, after a resize or onto relativeTo
---@field NCDisablePixelSnap fun(self: Button) Disable Blizzard's grid snapping / texel bias on this object
---@field NCStyleButton fun(self: Button, style: NorskenCore.ButtonStyle, noHover?: boolean, noPushed?: boolean, noChecked?: boolean) Hover, pushed and checked looks in the button's own state slots
---@field NCAddBorders fun(self: Button, inset: number?, keepPixelSnap: boolean?) Four 1px OVERLAY edges, inset from the frame's edges (default 0); does nothing on a frame that has them
---@field NCSnapBackdrop fun(self: Button) Draws the background inset and edges in the frame's own pixels, after its scale changes
---@field SetBorderLayer fun(self: Button, layer: string, sublevel?: number) Set the draw layer of all 4 edges (e.g. 'ARTWORK', 'OVERLAY')
---@field SetBorderParent fun(self: Button, parent: Frame) Draw the edges from another frame (one above a statusbar fill)
---@field SetBorderShown fun(self: Button, shown: boolean) Show/hide all 4 edges
---@field NCApplyOnUpdate fun(self: Button, throttle?: number, callback?: fun(self: Button, elapsed: number)) Run callback at most once every throttle seconds; replaces the OnUpdate script, no arguments clears it
---@field NCSetScheduledUpdate fun(self: Button, callback: fun(self: Button), whenVisible?: boolean) Install a coalesced one-shot handler; arm it with ScheduleUpdate
---@field NCScheduleUpdate fun(self: Button) Arm the SetScheduledUpdate handler to run once next frame; repeated calls coalesce
---@field SetAlphaFromBoolean fun(self: Button, value: boolean|number|nil, alphaIfTrue?: number, alphaIfFalse?: number)
local Button

---Strip Blizzard art: the mode picks the textures, the action what happens to them.
---
---[Documentation](https://github.com/Nrsken/NorskenUI/blob/PTR/Docs/API.md#ncstriptextures)
---@param mode? string nil (clear) | 'Alpha' | 'ClearHide' | 'Kill' | 'Keyed' | 'Layer' | 'Atlas'
---@param arg? string|string[] 'Keyed': the action for every texture it reaches ('Alpha', 'ClearHide', 'Kill'), clear by default · 'Layer'/'Atlas': the draw layer(s) or atlas name(s) to hide
function Button:NCStripTextures(mode, arg) end

---The background, 0.8 black until coloured; NCAddBorders adds edges. Once per frame.
---
---[Documentation](https://github.com/Nrsken/NorskenUI/blob/PTR/Docs/API.md#nccreatebackdrop)
---@param inset? number from the frame's edges, default 1 so edges at 0 sit around it
---@param insetY? number vertical inset, default `inset`; negatives sit outside the frame
function Button:NCCreateBackdrop(inset, insetY) end

---Return true if a NorskenUI backdrop was already added.
---
---[Documentation](https://github.com/Nrsken/NorskenUI/blob/PTR/Docs/API.md#nchasbackdrop)
---@return boolean hasBackdrop
function Button:NCHasBackdrop() end

---Hide safely and reparent to the shared hidden frame.
---
---[Documentation](https://github.com/Nrsken/NorskenUI/blob/PTR/Docs/API.md#ncbanish)
---@param ... string? optional child keys to traverse first, e.g. 'Inset'
function Button:NCBanish(...) end

---Take the frame onto its picked frame as parent or back off it, as its settings ask
---@param Config NorskenCore.PositionedSettings
---@param home? Frame its parent while not on its picked frame, nil for the one it had before
---@return Frame? picked nil while not on a picked frame or before that frame exists
function Button:NCParentToAnchor(Config, home) end

---Position the frame from a config table.
---
---[Documentation](https://github.com/Nrsken/NorskenUI/blob/PTR/Docs/API.md#ncapplyposition)
---@param Config NorskenCore.PositionedSettings
---@param extraX? number added to the saved offset, not stored
---@param extraY? number
function Button:NCApplyPosition(Config, extraX, extraY) end

---@class StatusBar ---@diagnostic disable-line: class-shadows-builtin
---@field SetBackgroundColor fun(self: StatusBar, r: number, g: number, b: number, a: number?)
---@field SetBackgroundTexture fun(self: StatusBar, path: string?)
---@field UpdateBackdropFromDB fun(self: StatusBar, db: table)
---@field SetBorderColor fun(self: StatusBar, r: number, g: number, b: number, a: number?)
---@field SetBackdropShown fun(self: StatusBar, shown: boolean) Show/hide the background and the edges together
---@field NCSetSize fun(self: StatusBar, width: number, height?: number, ...) Pixel-snapped SetSize (falls back to width for height)
---@field NCSetWidth fun(self: StatusBar, width: number, ...) Pixel-snapped SetWidth
---@field NCSetHeight fun(self: StatusBar, height: number, ...) Pixel-snapped SetHeight
---@field NCSetPoint fun(self: StatusBar, point: string, arg2?: any, arg3?: any, arg4?: any, arg5?: any, ...) SetPoint with numeric offsets snapped to the pixel grid
---@field NCSetInside fun(self: StatusBar, anchor?: table, xOffset?: number, yOffset?: number, anchor2?: table) Anchor inset to a frame's corners (defaults 1px)
---@field NCSetGridPoint fun(self: StatusBar, point: string, relativeTo?: Frame|string, relativePoint?: string, offsetX?: number, offsetY?: number) SetPoint but snaps the resulting edges onto the pixel grid (for anchoring to off-grid frames)
---@field NCRefreshGridPoint fun(self: StatusBar, relativeTo?: Frame) places it again where its last NCSetGridPoint put it, after a resize or onto relativeTo
---@field NCDisablePixelSnap fun(self: StatusBar) Disable Blizzard's grid snapping / texel bias on this object
---@field NCAddBorders fun(self: StatusBar, inset: number?, keepPixelSnap: boolean?) Four 1px OVERLAY edges, inset from the frame's edges (default 0); does nothing on a frame that has them
---@field NCSnapBackdrop fun(self: StatusBar) Draws the background inset and edges in the frame's own pixels, after its scale changes
---@field SetBorderLayer fun(self: StatusBar, layer: string, sublevel?: number) Set the draw layer of all 4 edges (e.g. 'ARTWORK', 'OVERLAY')
---@field SetBorderParent fun(self: StatusBar, parent: Frame) Draw the edges from another frame (one above a statusbar fill)
---@field SetBorderShown fun(self: StatusBar, shown: boolean) Show/hide all 4 edges
---@field NCApplyOnUpdate fun(self: StatusBar, throttle?: number, callback?: fun(self: StatusBar, elapsed: number)) Run callback at most once every throttle seconds; replaces the OnUpdate script, no arguments clears it
---@field NCSetScheduledUpdate fun(self: StatusBar, callback: fun(self: StatusBar), whenVisible?: boolean) Install a coalesced one-shot handler; arm it with ScheduleUpdate
---@field NCScheduleUpdate fun(self: StatusBar) Arm the SetScheduledUpdate handler to run once next frame; repeated calls coalesce
local StatusBar

---Strip Blizzard art: the mode picks the textures, the action what happens to them.
---
---[Documentation](https://github.com/Nrsken/NorskenUI/blob/PTR/Docs/API.md#ncstriptextures)
---@param mode? string nil (clear) | 'Alpha' | 'ClearHide' | 'Kill' | 'Keyed' | 'Layer' | 'Atlas'
---@param arg? string|string[] 'Keyed': the action for every texture it reaches ('Alpha', 'ClearHide', 'Kill'), clear by default · 'Layer'/'Atlas': the draw layer(s) or atlas name(s) to hide
function StatusBar:NCStripTextures(mode, arg) end

---The background, 0.8 black until coloured; NCAddBorders adds edges. Once per frame.
---
---[Documentation](https://github.com/Nrsken/NorskenUI/blob/PTR/Docs/API.md#nccreatebackdrop)
---@param inset? number from the frame's edges, default 1 so edges at 0 sit around it
---@param insetY? number vertical inset, default `inset`; negatives sit outside the frame
function StatusBar:NCCreateBackdrop(inset, insetY) end

---Return true if a NorskenUI backdrop was already added.
---
---[Documentation](https://github.com/Nrsken/NorskenUI/blob/PTR/Docs/API.md#nchasbackdrop)
---@return boolean hasBackdrop
function StatusBar:NCHasBackdrop() end

---Hide safely and reparent to the shared hidden frame.
---
---[Documentation](https://github.com/Nrsken/NorskenUI/blob/PTR/Docs/API.md#ncbanish)
---@param ... string? optional child keys to traverse first, e.g. 'Inset'
function StatusBar:NCBanish(...) end

---Take the frame onto its picked frame as parent or back off it, as its settings ask
---@param Config NorskenCore.PositionedSettings
---@param home? Frame its parent while not on its picked frame, nil for the one it had before
---@return Frame? picked nil while not on a picked frame or before that frame exists
function StatusBar:NCParentToAnchor(Config, home) end

---Position the frame from a config table.
---
---[Documentation](https://github.com/Nrsken/NorskenUI/blob/PTR/Docs/API.md#ncapplyposition)
---@param Config NorskenCore.PositionedSettings
---@param extraX? number added to the saved offset, not stored
---@param extraY? number
function StatusBar:NCApplyPosition(Config, extraX, extraY) end

---@class Texture ---@diagnostic disable-line: class-shadows-builtin
---@field NCSetSize fun(self: Texture, width: number, height?: number, ...) Pixel-snapped SetSize (falls back to width for height)
---@field NCSetWidth fun(self: Texture, width: number, ...) Pixel-snapped SetWidth
---@field NCSetHeight fun(self: Texture, height: number, ...) Pixel-snapped SetHeight
---@field NCSetPoint fun(self: Texture, point: string, arg2?: any, arg3?: any, arg4?: any, arg5?: any, ...) SetPoint with numeric offsets snapped to the pixel grid
---@field NCSetInside fun(self: Texture, anchor?: table, xOffset?: number, yOffset?: number, anchor2?: table) Anchor inset to a frame's corners (defaults 1px)
---@field NCSetGridPoint fun(self: Texture, point: string, relativeTo?: Frame|string, relativePoint?: string, offsetX?: number, offsetY?: number) SetPoint but snaps the resulting edges onto the pixel grid (for anchoring to off-grid frames)
---@field NCRefreshGridPoint fun(self: Texture, relativeTo?: Frame) places it again where its last NCSetGridPoint put it, after a resize or onto relativeTo
---@field NCDisablePixelSnap fun(self: Texture) Disable Blizzard's grid snapping / texel bias on this texture
---@field NCSetZoom fun(self: Texture, zoom?: number, ratio?: number) Crop an icon's edges by the global zoom or its own, down to a width to height ratio
---@field NCStripTextures fun(self: Texture, mode?: string, arg?: string|string[]) Strip this texture (clear, or per `mode`). Same modes as the frame version.
local Texture

---Strip this texture (clear, or per `mode`). Same modes as the frame version.
---
---[Documentation](https://github.com/Nrsken/NorskenUI/blob/PTR/Docs/API.md#ncstriptextures)
---@param mode? string nil (clear) | 'Alpha' | 'ClearHide' | 'Kill' | 'Keyed' | 'Layer' | 'Atlas'
---@param arg? string|string[] 'Keyed': the action for every texture it reaches ('Alpha', 'ClearHide', 'Kill'), clear by default · 'Layer'/'Atlas': the draw layer(s) or atlas name(s) to hide
function Texture:NCStripTextures(mode, arg) end

---Crop an icon's edges by the global icon zoom or its own. Without a zoom it follows the global one as it changes.
---
---[Documentation](https://github.com/Nrsken/NorskenUI/blob/PTR/Docs/API.md#ncsetzoom-texture)
---@param zoom? number
---@param ratio? number width over height, to crop a wide or tall icon rather than stretch it
function Texture:NCSetZoom(zoom, ratio) end

-- MaskTextures and Lines get the pixel methods too (injected in InjectAPI).
---@class MaskTexture ---@diagnostic disable-line: class-shadows-builtin
---@field NCSetSize fun(self: MaskTexture, width: number, height?: number, ...) Pixel-snapped SetSize (falls back to width for height)
---@field NCSetWidth fun(self: MaskTexture, width: number, ...) Pixel-snapped SetWidth
---@field NCSetHeight fun(self: MaskTexture, height: number, ...) Pixel-snapped SetHeight
---@field NCSetPoint fun(self: MaskTexture, point: string, arg2?: any, arg3?: any, arg4?: any, arg5?: any, ...) SetPoint with numeric offsets snapped to the pixel grid
---@field NCSetInside fun(self: MaskTexture, anchor?: table, xOffset?: number, yOffset?: number, anchor2?: table) Anchor inset to a frame's corners (defaults 1px)
---@field NCSetGridPoint fun(self: MaskTexture, point: string, relativeTo?: Frame|string, relativePoint?: string, offsetX?: number, offsetY?: number) SetPoint but snaps the resulting edges onto the pixel grid (for anchoring to off-grid frames)
---@field NCRefreshGridPoint fun(self: MaskTexture, relativeTo?: Frame) places it again where its last NCSetGridPoint put it, after a resize or onto relativeTo
---@field NCDisablePixelSnap fun(self: MaskTexture) Disable Blizzard's grid snapping / texel bias on this mask
local MaskTexture

---@class Line ---@diagnostic disable-line: class-shadows-builtin
---@field NCDisablePixelSnap fun(self: Line) Disable Blizzard's grid snapping / texel bias on this line
---@field NCSetDiagonal fun(self: Line, relativeTo: Region|Frame, startX: number, startY: number, endX: number, endY: number) One pixel thick between two hairlines, each y the bottom edge of its hairline
local Line

-- FontStrings receive the pixel-perfect widget methods too (injected in InjectionAPI).
---@class FontString ---@diagnostic disable-line: class-shadows-builtin
---@field NCSetSize fun(self: FontString, width: number, height?: number, ...) Pixel-snapped SetSize (falls back to width for height)
---@field NCSetWidth fun(self: FontString, width: number, ...) Pixel-snapped SetWidth
---@field NCSetHeight fun(self: FontString, height: number, ...) Pixel-snapped SetHeight
---@field NCSetPoint fun(self: FontString, point: string, arg2?: any, arg3?: any, arg4?: any, arg5?: any, ...) SetPoint with numeric offsets snapped to the pixel grid
---@field NCSetInside fun(self: FontString, anchor?: table, xOffset?: number, yOffset?: number, anchor2?: table) Anchor inset to a frame's corners (defaults 1px)
---@field NCSetGridPoint fun(self: FontString, point: string, relativeTo?: Frame|string, relativePoint?: string, offsetX?: number, offsetY?: number) SetPoint but snaps the resulting edges onto the pixel grid (for anchoring to off-grid frames)
---@field NCRefreshGridPoint fun(self: FontString, relativeTo?: Frame) places it again where its last NCSetGridPoint put it, after a resize or onto relativeTo
---@field NCDisablePixelSnap fun(self: FontString) Disable Blizzard's grid snapping / texel bias on this object
local FontString

---Style this FontString in one call (font face, size, outline, shadow). See `Font:SetFontStyle`.
---
---[Documentation](https://github.com/Nrsken/NorskenUI/blob/PTR/Docs/API.md#setfontstyle)
---@param source? string|table settings block, LSM name or path, nil for the global font
---@param size? number overrides the block's
---@param outline? string overrides the block's
---@param shadow? table overrides the block's
---@param skip? boolean set by RefreshFontStyles so it doesn't register again
---@param setOwner? boolean point an owning Button/CheckButton's state font objects at ours
---@return boolean applied
function FontString:SetFontStyle(source, size, outline, shadow, skip, setOwner) end

---Anchor this FontString to its config anchor and align both axes. See `Font:SetFontJustify`.
---
---[Documentation](https://github.com/Nrsken/NorskenUI/blob/PTR/Docs/API.md#setfontjustify)
---@param source table|string settings block with a Position.AnchorFrom or an anchor point
---@param parent? Frame its parent by default
---@param offsetX? number
---@param offsetY? number
---@param skip? boolean set by RefreshFontStyles so it doesn't register again
---@param bound? table a second SetPoint argument list for a fixed width or a list of them
---@param flip? boolean flips the X offset for an anchor on the parent's right
---@return boolean applied
function FontString:SetFontJustify(source, parent, offsetX, offsetY, skip, bound, flip) end

---Widest decimal digit glyph in this string's current font (proportional fonts vary).
---Reserve space for changing numbers with this instead of assuming "0" is widest.
---@return string digit
function FontString:GetWidestDigit() end

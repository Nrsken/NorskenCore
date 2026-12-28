---@meta

-- AnchorPicker --

---@class KajiGUIAnchorPickerMixin : Frame
---@field gui KajiGUIInstance
---@field _describeValue fun(value: string?): string
---@field label FontString
---@field background Frame|BackdropTemplate
---@field buttons table<string, Button>
---@field value string
---@field disabled? boolean
---@field _callback? fun(point: string)
---@field _mixed? KajiGUIMixedEntry[]
---@field _mixedDescribe? fun(value: any): string

---@class KajiGUIAnchorPicker : KajiGUIAnchorPickerMixin

---@class KajiGUIAnchorPickerConfig : KajiGUIWidgetConfig
---@field value? string one of the nine anchor points (default "CENTER")
---@field callback? fun(point: string)
---@field mixed? KajiGUIMixedEntry[] the things it edits disagree: no dot lit, see Kaji.SetMixed

-- Button --

---@class KajiGUIButtonMixin : Button, BackdropTemplate
---@field gui KajiGUIInstance
---@field icon Texture
---@field text FontString
---@field _callback? fun()
---@field _tooltipTitle? string see gui:SetTooltip
---@field _tooltipText? string see gui:SetTooltip
---@field _tooltipContent? fun(tooltip: GameTooltip, frame: Frame) see gui:SetTooltip
---@field _bgColor number[]
---@field _accentColor number[]
---@field _bgAlpha number resting fill opacity
---@field _selectionStyle "fill"|"text"|"both"
---@field _bare boolean no fill or edge, the image alone (accent on hover)
---@field _hovered boolean
---@field _glow Texture hover glow (gui:CreateFrameGlow)
---@field _glowHost Frame one level under the button, holding the glow
---@field _selected boolean
---@field _hasIcon boolean
---@field bgImage Texture
---@field _hasBackgroundImage boolean
---@field _backgroundAspect number source width/height, for the cover crop
---@field _imageColor? number[] icon tint; may be a live theme color table
---@field _iconSize number
---@field _iconSpan number
---@field _iconYOffset number
---@field _animateBorder fun(isHover: boolean)
---@field _syncBorder fun(r: number, g: number, b: number, a?: number)

---@class KajiGUIButton : KajiGUIButtonMixin

---@class KajiGUIButtonConfig : KajiGUIWidgetConfig
---@field tooltip? string
---@field tooltipTitle? string accent title over the tooltip, the label when left out
---@field callback? fun()
---@field image? string|number
---@field imageAtlas? string atlas name for the icon, in place of `image`
---@field imageSize? number
---@field imageRotation? number radians; releases pixel snapping so the rotated texture stays crisp
---@field imageColor? number[] vertex color applied to the image
---@field width? number pixel width (default 120)
---@field height? number pixel height (default 24)
---@field bgColor? number[]
---@field bgAlpha? number resting fill opacity, overriding the default 0.9
---@field accentColor? number[] per-widget accent, overriding the theme's
---@field selected? boolean latch the button; selectionStyle decides how that reads
---@field selectionStyle? "fill"|"text"|"both" latched look, text suits skinned Blizzard frames
---@field bare? boolean no fill and no edge, the image alone, tinted with the accent on hover
---@field neutral? boolean the label rests in textPrimary and takes the accent on hover
---@field fontSize? "small"|"normal"|"medium"|"large"|number label font size, "normal" by default

-- Checkbox --

---@class KajiGUICheckboxMixin : Frame
---@field gui KajiGUIInstance
---@field label FontString
---@field toggle Frame|BackdropTemplate
---@field glow Texture accent glow around the track while on
---@field knob Frame|BackdropTemplate
---@field knobTexture Texture
---@field checkmark Texture
---@field crossmark Texture
---@field dash Texture the mixed state's mark, on a knob parked in the middle
---@field button Button
---@field animGroup AnimationGroup
---@field slideAnim Translation
---@field _state boolean
---@field _enabled boolean
---@field _animating boolean
---@field _targetX number
---@field _callback? fun(checked: boolean, revert?: fun(shouldRevert: boolean))
---@field _animateEdge fun(isHover: boolean)
---@field _syncEdge fun(r: number, g: number, b: number, a?: number)
---@field _animateBg fun(r: number, g: number, b: number, a?: number)
---@field _animateKnob fun(r: number, g: number, b: number, a?: number)
---@field _syncBg fun(r: number, g: number, b: number, a?: number)
---@field _syncKnob fun(r: number, g: number, b: number, a?: number)
---@field _msgPopup? boolean
---@field _msgText? string
---@field _bare boolean

---@class KajiGUICheckbox : KajiGUICheckboxMixin

---@class KajiGUICheckboxConfig : KajiGUIWidgetConfig
---@field value? boolean
---@field callback? fun(checked: boolean, revert?: fun(shouldRevert: boolean))
---@field msgPopup? boolean flash a message on change
---@field msgText? string message prefix
---@field tooltip? any
---@field cvartooltip? boolean show the default value in the tooltip
---@field notice? KajiGUINotice a marker after the label, see gui:SetNotice
---@field link? KajiGUILink an arrow after the label opening where this is set, see gui:SetLink
---@field mixed? KajiGUIMixedEntry[] the things it edits disagree: neither on nor off, see Kaji.SetMixed
---@field bare? boolean the switch alone, without a label or its own mouse, for a row that has both

-- ColorPicker --

---@alias KajiGUIColorChanged fun(r: number, g: number, b: number, a: number)

---@class KajiGUIColorSwatch : Button, BackdropTemplate
---@field r number
---@field g number
---@field b number
---@field a number

---@class KajiGUIColorPickerMixin : Frame
---@field gui KajiGUIInstance
---@field swatch KajiGUIColorSwatch
---@field swatchBg Texture
---@field label FontString
---@field hexText FontString
---@field _callback? KajiGUIColorChanged
---@field _pendingColor? number[] the latest pick the callback hasn't seen yet
---@field _flushScheduled? boolean
---@field _describeValue fun(value: any): string
---@field _animateBorder fun(isHover: boolean)
---@field _syncBorder fun(r: number, g: number, b: number, a?: number)

---@class KajiGUIColorPicker : KajiGUIColorPickerMixin

---@class KajiGUIColorPickerConfig : KajiGUIWidgetConfig
---@field value? number[]
---@field callback? KajiGUIColorChanged
---@field notice? KajiGUINotice a marker after the label, see gui:SetNotice
---@field mixed? KajiGUIMixedEntry[] the things it edits disagree, black with no hex, see Kaji.SetMixed
---@field hideHex? boolean the swatch alone, for a table column the hex would run out of

-- Dropdown --

---@class KajiGUIDropdownActionButton : KajiIconButton
---@field _onClick? fun()

---@class KajiGUIDropdownMixin : Frame
---@field gui KajiGUIInstance
---@field label FontString
---@field _dropdownButton Button the field, see GetField
---@field dropdown Button
---@field _mediaType? string
---@field _searchable boolean
---@field _isFontPreview boolean
---@field _isStatusbarPreview boolean
---@field _callback? fun(value: any)
---@field _currentValue any
---@field _multiSelect boolean
---@field _selectedSet? table<any, boolean>
---@field _isOpen boolean
---@field _itemButtons table[]
---@field _itemActions? fun(value: any): KajiGUIDropdownItemAction[]?
---@field _accentColor number[]
---@field _bgColor number[]
---@field _normalizedOptions table<any, string>
---@field _optionFonts table<any, string>
---@field _optionIndicators table<any, string>
---@field _optionHeaders table<any, boolean>
---@field _optionTooltips table<any, string>
---@field _optionSpells table<any, number>
---@field _applySelected fun(value: any)
---@field _closeDropdown fun(instant?: boolean)
---@field _paintGlow fun()
---@field _createItemButtons fun()
---@field _updateScroll fun()
---@field _releaseItemButtons fun()
---@field _restyle fun()
---@field _applySearchLayout fun()
---@field _setSelectedPlaceholder fun()
---@field _describeValue fun(value: any): string

---@class KajiGUIDropdownOption
---@field value? any
---@field key? any the value, when value isn't given
---@field text string
---@field color? table the option's text color, so the selected one also gets an accent dot
---@field valueColor? table tints the chosen value on the closed button only
---@field indicator? string a letter at the right end, in place of the selected dot
---@field tooltip? string
---@field spellID? number the spell's tooltip beside the open list
---@field header? boolean an unselectable group title, the options under it indented
---@field action? boolean runs the callback without ever showing as the value
---@field font? string drawn in this font, for text the theme font has no letters for

---@class KajiGUIDropdownConfig : KajiGUIWidgetConfig
---@field options? table key to text, a list of strings or a list of KajiGUIDropdownOption
---@field media? "font"|"statusbar"|"spark"|"sound"|"border"|"background" lists and previews LSM media, given options in front
---@field value? any
---@field callback? fun(value: any)
---@field searchable? boolean
---@field multiSelect? boolean toggle several options at once; value becomes an array and the list stays open on click
---@field accentColor? number[] per-widget accent, overriding the theme's
---@field bgColor? number[] per-widget background for the closed row and its list, overriding the theme's
---@field tooltip? string
---@field notice? KajiGUINotice a marker after the label, see gui:SetNotice
---@field mixed? KajiGUIMixedEntry[] the things it edits disagree: nothing picked, see Kaji.SetMixed
---@field itemActions? fun(value: any): KajiGUIDropdownItemAction[]? icon buttons drawn on each option, left to right
---@field bare? boolean the field alone, without a label, for a row that has one

---@class KajiGUIDropdownItemAction
---@field icon string|number
---@field tooltip? string
---@field tooltipText? string|string[] body under the tooltip title, a list draws one line each
---@field disabled? boolean drawn faded, tooltip still shows, click does nothing
---@field color? number[] resting icon tint, textSecondary by default; hover is always the accent
---@field rotation? number radians
---@field keepOpen? boolean the list stays open, for an action to try several options
---@field onClick fun(value: any) runs after the list starts closing

---@class KajiGUIDropdown : KajiGUIDropdownMixin

-- EditBox --

---@class KajiGUIEditBoxMixin : Frame
---@field gui KajiGUIInstance
---@field editBox EditBox
---@field container Frame|BackdropTemplate
---@field label FontString
---@field _callback? fun(text: string)
---@field _onTextChanged? fun(text: string)
---@field _animateBorder fun(isHover: boolean)
---@field _syncBorder fun(r: number, g: number, b: number, a?: number)
---@field _paintGlow fun()
---@field panelButton Button|BackdropTemplate
---@field panelIcon Texture
---@field _panel? KajiGUISidePanelConfig
---@field _panelOpen boolean
---@field _animatePanelButton fun(r: number, g: number, b: number, a: number)
---@field _setPanelButton fun(r: number, g: number, b: number, a: number)
---@field _committed string the text it was given or last saved

---@class KajiGUIEditBox : KajiGUIEditBoxMixin

---@class KajiGUIEditBoxConfig : KajiGUIWidgetConfig
---@field value? string
---@field callback? fun(text: string)
---@field onTextChanged? fun(text: string) fires on every keystroke the user types
---@field autoFocus? boolean
---@field tooltip? any
---@field inlineLabel? boolean place the label left of the box instead of above it
---@field labelWidth? number width reserved for an inline label
---@field notice? KajiGUINotice a marker after the label, see gui:SetNotice
---@field mixed? KajiGUIMixedEntry[] the things it edits disagree, blank until typed in, see Kaji.SetMixed
---@field panel? KajiGUISidePanelConfig a button right of the box opening a side panel that can type into it

-- Icon --

---@class KajiGUIIconMixin : Frame
---@field gui KajiGUIInstance
---@field iconFrame Frame the square the icon actually occupies, placed inside the widget
---@field icon Texture
---@field border Frame|BackdropTemplate
---@field qualityFrame Frame
---@field qualityTexture Texture
---@field label FontString
---@field description FontString muted line under a RIGHT label
---@field guide Texture line up to the linked icon
---@field _size number
---@field _dimmed boolean
---@field _dimmedAlpha? number
---@field _borderColor? number[]
---@field _hover boolean
---@field _hoverProgress number 0 at rest, 1 under the mouse
---@field _animateHover fun(r: number, g: number, b: number, progress: number)
---@field _syncHover fun(r: number, g: number, b: number, progress: number)
---@field _onClick? fun(button: string)
---@field _onDrag? fun()
---@field _button boolean framed as a button
---@field chromeFill Texture the button frame's fill
---@field chromeEdges Texture[] its border, top/bottom/left/right
---@field _glow Texture
---@field _animateBorder fun(isHover: boolean)
---@field _syncBorder fun(r: number, g: number, b: number, a?: number)
---@field _disabled boolean? switched off by a page's state manager, faded and unclickable
---@field _align string
---@field _textPosition? string
---@field _textSpacing number
---@field _textColor? number[]
---@field _row boolean a full-width button row
---@field _tile boolean an upright button tile
---@field _locked boolean? configured disabled, which no SetEnabled undoes

---@class KajiGUIIcon : KajiGUIIconMixin

---@class KajiGUIIconConfig : KajiGUIWidgetConfig
---@field size? number pixels, apart from the row's width, 24 by default
---@field align? 'LEFT'|'CENTER'|'RIGHT'|'FILL' where the icon sits in its share, LEFT by default
---@field texture? string|number
---@field draw? fun(canvas: Frame, size: number, width: number): boolean? its own picture, false shows texture
---@field itemID? number
---@field showBorder? boolean
---@field tooltip? string|{ text?: string, default?: any }|fun(tooltip: GameTooltip, frame: Frame) a function fills it
---@field tooltipTitle? string accent title over a text tooltip
---@field text? KajiGUIIconTextConfig a label on one side of the icon
---@field linkTo? KajiGUIIcon the icon above, joined to this one by a guide line
---@field dimmed? boolean grays the icon and fades its text, for an entry switched off
---@field dimmedAlpha? number how far dimmed fades
---@field mixed? KajiGUIMixedEntry[] a toggle that differs between the things edited together
---@field hover? boolean full color and an accent border under the mouse, for a click without a frame
---@field onClick? fun(button: string) a click anywhere on the widget
---@field onDrag? fun() a left drag off the widget, to put something on the cursor
---@field button? boolean framed as a button, fill, accent border and glow on hover
---@field row? boolean a full-width button row, icon and text centered
---@field tile? boolean an upright tile, the icon on top and the label under it
---@field tileHeight? number
---@field previewWidth? number a tile's or row's picture wider than size, handed to draw as width
---@field disabled? boolean grayed and unclickable, whatever the state manager says
---@field rowHeight? number a row taller than its icon, which sits centered

---@class KajiGUIIconTextConfig
---@field text? string
---@field enabled? boolean false keeps the config but hides the label
---@field position? 'LEFT'|'RIGHT'|'TOP'|'BOTTOM' RIGHT by default
---@field size? 'small'|'normal'|'large'|number normal by default
---@field justify? 'LEFT'|'CENTER'|'RIGHT' reads away from the icon by default
---@field color? number[] textSecondary by default
---@field spacing? number between icon and label, 6 by default
---@field description? string a muted second line under a RIGHT label

-- ListRow --

---@class KajiGUIListRowMixin : Button
---@field gui KajiGUIInstance
---@field label FontString
---@field text FontString
---@field selection table gui:CreateRowSelection's state
---@field _callback? fun()

---@class KajiGUIListRow : KajiGUIListRowMixin

---@class KajiGUIListRowConfig : KajiGUIWidgetConfig
---@field text? string the description after the label
---@field labelWidth? number room for the label, 96 by default
---@field height? number 20 by default
---@field tooltip? any
---@field callback? fun()

-- MultiLineEditBox --

---@class KajiGUIMultiLineEditBoxMixin : Frame
---@field gui KajiGUIInstance
---@field editBox EditBox
---@field container Frame|BackdropTemplate
---@field scrollFrame ScrollFrame
---@field scrollbar table
---@field label FontString
---@field rowHeight number
---@field _callback? fun(text: string)
---@field _onTextChanged? fun(text: string)
---@field _animateBorder fun(isHover: boolean)
---@field _syncBorder fun(r: number, g: number, b: number, a?: number)
---@field _paintGlow fun()

---@class KajiGUIMultiLineEditBox : KajiGUIMultiLineEditBoxMixin

---@class KajiGUIMultiLineEditBoxConfig : KajiGUIWidgetConfig
---@field value? string
---@field height? number
---@field tooltip? string
---@field callback? fun(text: string)
---@field onTextChanged? fun(text: string) every keystroke and paste
---@field notice? KajiGUINotice a marker after the label, see gui:SetNotice
---@field mixed? KajiGUIMixedEntry[] the things it edits disagree, blank until typed in, see Kaji.SetMixed

-- Radio --

---@class KajiGUIRadioMixin : Frame
---@field gui KajiGUIInstance
---@field dot KajiTickBox
---@field guide Texture line up to the linked option's box
---@field title FontString
---@field description FontString
---@field button Button
---@field _selected boolean
---@field _hovered boolean
---@field _callback? fun()

---@class KajiGUIRadio : KajiGUIRadioMixin

---@class KajiGUIRadioConfig : KajiGUIWidgetConfig
---@field description? string one line under the title
---@field selected? boolean
---@field callback? fun() fires when an unselected option is clicked
---@field tooltip? any string, table or a filler function, see gui:SetTooltip
---@field linkTo? KajiGUIRadio the previous option, joined to this one by a guide line

-- SectionHeader --

---@class KajiGUISectionHeaderAction : KajiIconButton
---@field _callback fun()?

---@class KajiGUISectionHeaderMixin : Button, BackdropTemplate
---@field gui KajiGUIInstance
---@field arrow Texture
---@field hoverBg Texture
---@field _syncHover fun(r: number, g: number, b: number, a?: number)
---@field _setHovered fun(hovered: boolean)
---@field _hovered boolean? the pointer is on the row or one of its buttons
---@field _hoverCard table?
---@field _hoverKey any
---@field label FontString
---@field summary FontString
---@field actions table<string, KajiGUISectionHeaderAction>
---@field _title string
---@field _summary string?
---@field _summaryColor number[]?
---@field _textLeft number
---@field _textRight number negative, the action cluster's left edge from the row's right

---@class KajiGUISectionHeader : KajiGUISectionHeaderMixin

---@class KajiGUISectionHeaderConfig
---@field collapsed? boolean
---@field summary? string
---@field summaryColor? number[]
---@field notice? KajiGUINotice
---@field onToggle? fun()
---@field onMoveUp? fun()
---@field onMoveDown? fun()
---@field onDuplicate? fun()
---@field onDelete? fun()
---@field info? string

-- Separator --

---@class KajiGUISeparatorMixin : Frame, BackdropTemplate
---@field gui KajiGUIInstance
---@field texture Texture
---@field rule Texture the labelled heading's line
---@field ruleLeft Texture a centered heading's line on the left of its label
---@field label FontString
---@field _useLabel boolean

---@class KajiGUISeparatorConfig
---@field useLabel? boolean
---@field centered? boolean
---@field height? number

---@class KajiGUISeparator : KajiGUISeparatorMixin

-- Slider --

---@class KajiGUISliderMixin : Frame
---@field gui KajiGUIInstance
---@field label FontString
---@field slider Slider
---@field sliderBG Frame|BackdropTemplate
---@field fillBar StatusBar
---@field fillGlow Texture[] halo above and below the fill
---@field thumb Texture
---@field thumbFrame Frame|BackdropTemplate
---@field thumbFrameBG Frame|BackdropTemplate
---@field leftStepper Button
---@field rightStepper Button
---@field valueContainer Frame|BackdropTemplate
---@field valueEdit EditBox
---@field _step number
---@field _stepper? fun(value: number, direction: number): number see the config's stepper
---@field _showMixedValue? boolean
---@field _shownText? string what UpdateFill last put in the box
---@field _callback? fun(value: number)
---@field _callbackOnRelease? boolean
---@field _dragging boolean
---@field _updating boolean
---@field _suppressCallback boolean
---@field _lastUpdate number
---@field _thumbSyncPending boolean
---@field _animateThumb fun(r: number, g: number, b: number, a?: number)
---@field _syncThumb fun(r: number, g: number, b: number, a?: number)
---@field _syncLeftStepper fun(r: number, g: number, b: number, a?: number)
---@field _syncRightStepper fun(r: number, g: number, b: number, a?: number)
---@field _syncValueBorder fun(r: number, g: number, b: number, a?: number)
---@field _paintThumbGlow fun()
---@field _paintValueGlow fun()

---@class KajiGUISlider : KajiGUISliderMixin

---@class KajiGUISliderConfig : KajiGUIWidgetConfig
---@field min? number
---@field max? number
---@field step? number
---@field stepper? fun(value: number, direction: number): number where an arrow click goes, as Pixel.PixelStepper(frame)
---@field value? number
---@field callback? fun(value: number)
---@field callbackOnRelease? boolean fire callback only when the drag is released
---@field tooltip? any
---@field cvartooltip? boolean
---@field notice? KajiGUINotice a marker after the label, see gui:SetNotice
---@field link? KajiGUILink an arrow after the label opening where this is set, see gui:SetLink
---@field mixed? KajiGUIMixedEntry[] the things it edits disagree: blank, resting at 0, see Kaji.SetMixed
---@field showMixedValue? boolean a mixed box shows its resting 0 instead of a blank (offsets)
---@field bare? boolean the slider alone, without a label, for a row that has one

-- SettingRow --

---@class KajiGUISettingRowMixin : Button
---@field gui KajiGUIInstance
---@field label FontString
---@field control KajiGUICheckbox|KajiGUISlider|KajiGUIDropdown the bare widget on the right, held from acquire to release
---@field checkbox? KajiGUICheckbox the control when it's a switch, which the row clicks and hovers
---@field selection table gui:CreateRowSelection's state

---@class KajiGUISettingRow : KajiGUISettingRowMixin

---@class KajiGUISettingRowConfig : KajiGUIWidgetConfig
---@field tooltip? string what the setting does
---@field value? any a switch's boolean, a slider's number or a dropdown's pick
---@field default? boolean|number a tooltip line naming it, for a CVar
---@field slider? KajiGUISettingRange a slider in place of the switch
---@field options? table a dropdown in place of the switch, as Dropdown's options
---@field media? "font"|"statusbar"|"spark"|"sound"|"border"|"background" a searchable dropdown of LSM media
---@field link? KajiGUILink an arrow after the label, opening where the rest of it is set
---@field callback? fun(value: any, revert?: fun(shouldRevert: boolean))

---@class KajiGUISettingRange
---@field min number
---@field max number
---@field step number

-- KeyList --

---@class KajiGUIKeyListMixin : Frame
---@field gui KajiGUIInstance
---@field rows KajiGUIKeyListRow[]
---@field labels FontString[] kept between uses, one per row
---@field _onLayout? fun(width: number, height: number)

---@class KajiGUIKeyList : KajiGUIKeyListMixin

---@class KajiGUIKeyListRow
---@field label FontString
---@field keycaps KajiGUIButton[] none on a caption
---@field keysWidth number
---@field isCaption? boolean
---@field when? fun(): boolean

---@class KajiGUIKeyListEntry
---@field keys (string|number)[] what the keycaps read, a number is an arrow turned that many degrees
---@field text string
---@field when? fun(): boolean dimmed while it returns false

---@class KajiGUIKeyListConfig : KajiGUIWidgetConfig
---@field rows (string|KajiGUIKeyListEntry)[] a string is a caption over the rows after it
---@field onLayout? fun(width: number, height: number) with its size, each time it's laid out

-- SlimCheckbox --

---@class KajiGUISlimCheckboxMixin : Frame
---@field gui KajiGUIInstance
---@field box KajiTickBox
---@field label FontString
---@field button Button
---@field _state boolean?
---@field _labelText string
---@field _tristate boolean
---@field _hovered boolean
---@field _align 'LEFT'|'CENTER'
---@field _callback? fun(checked: boolean?)

---@class KajiGUISlimCheckbox : KajiGUISlimCheckboxMixin

---@class KajiGUISlimCheckboxConfig : KajiGUIWidgetConfig
---@field value? boolean
---@field callback? fun(checked: boolean?) nil only comes from a tristate one
---@field tristate? boolean nil, true or false, see the header
---@field align? 'LEFT'|'CENTER' where the box sits in its share of the row, LEFT by default
---@field height? number
---@field tooltip? any string, table or a filler function, see gui:SetTooltip
---@field notice? KajiGUINotice a marker after the label, see gui:SetNotice
---@field mixed? KajiGUIMixedEntry[] the things it edits disagree, unticked with a marked label, see Kaji.SetMixed

-- SortableStack --

---@class KajiGUISortableStackGlide : Frame
---@field elapsed number
---@field fromX number
---@field fromY number
---@field toX number
---@field toY number

---@class KajiGUISortableStackRow : Button
---@field glide KajiGUISortableStackGlide eases the row to its new slot
---@field stack KajiGUISortableStack
---@field key any
---@field item KajiGUISortableStackItem
---@field hovered boolean
---@field steps table[] the up and down arrow buttons

---@class KajiGUISortableStackDrag
---@field key any
---@field target? any
---@field position? string
---@field started? boolean

---@class KajiGUISortableStackMixin : Frame
---@field gui KajiGUIInstance
---@field rows KajiGUISortableStackRow[] pooled row buttons, in display order
---@field captions table[] pooled caption rows
---@field lines table<string, Texture[]> pooled spine segments and elbows
---@field overlay Frame
---@field dropLine Texture
---@field intoMark Texture
---@field ghost Frame|BackdropTemplate
---@field ghostLabel FontString
---@field dragFrame Frame
---@field drag? KajiGUISortableStackDrag
---@field _config table
---@field _enabled boolean
---@field _blurToken number?
---@field _lineY number?
---@field _lineTargetY number?
---@field lineFade fun(to: number, from?: number)
---@field intoFade fun(to: number, from?: number)
---@field ghostFade fun(to: number, from?: number)
---@field _settleUntil number? GetTime() until which a fresh move keeps the hover color off

---@alias KajiGUISortableStack KajiGUISortableStackMixin

---@class KajiGUISortableStackItem
---@field key any
---@field text string
---@field description? string a muted line under the name
---@field icon? string|number
---@field iconColor? number[] tints the icon
---@field iconCoords? number[] crops the icon, for one cell of a sprite sheet
---@field iconBare? boolean no black border, for art with a shape of its own
---@field locked? boolean

---@class KajiGUISortableStackConfig
---@field groups { label?: string, items: KajiGUISortableStackItem[] }[] top to bottom
---@field id? string names the list across rebuilds, so rows glide and the moved row flashes
---@field sharedCaption? string format for a shared group's caption, given its label
---@field spine? boolean false leaves out the line through the icons
---@field onMove? fun(key: any, targetKey: any, position: "before"|"after"|"into")
---@field onHover? fun(key: any?, targetKey: any?, position: string?) a nil key when the drag ends
---@field onStep? fun(key: any, dir: number) up / down arrows on every row; dir 1 is up
---@field onFocus? fun(key: any?) the row under the cursor outside a drag, nil once it has left them all
---@field onClick? fun(key: any) a click on a row that was not a drag
---@field canDrop? fun(key: any, targetKey: any, position: string): boolean
---@field highlight? any the key of a row to draw selected

-- TalentTree --

---@class KajiGUITalentTreeMixin : Frame
---@field gui KajiGUIInstance
---@field buttons Button[]
---@field lines Line[]

---@class KajiGUITalentTreeConfig
---@field specID? number
---@field section? 'main'|'apex'|'hero'|'pvp'
---@field entries table<number, boolean> must have or must not have, by entryID or PvP talent ID
---@field onChange? fun()

---@class KajiGUITalentTree : KajiGUITalentTreeMixin

-- Text --

---@alias KajiGUITextBody string|string[]|fun(): string|string[]

---@class KajiGUITextMixin : Frame
---@field gui KajiGUIInstance
---@field container Frame|BackdropTemplate
---@field title FontString
---@field label FontString
---@field _autoHeight boolean
---@field _minHeight number
---@field _titleSpacer number
---@field _measured? number last settled height, nil until the first measure
---@field _linkReserve number room kept free at the right for a link arrow

---@class KajiGUIText : KajiGUITextMixin

---@class KajiGUITextConfig : KajiGUIWidgetConfig
---@field text? KajiGUITextBody
---@field height? number fixed height, without one the block sizes to its wrapped text
---@field autoHeight? boolean auto sizing even with a height set, which is then the size until measured
---@field minHeight? number shortest the block may get while auto sizing
---@field bgMode? "show"|"border"|"hide"
---@field justify? "LEFT"|"CENTER"|"RIGHT" body alignment, LEFT by default
---@field link? KajiGUILink the whole block opens where this is set, an arrow at its right end

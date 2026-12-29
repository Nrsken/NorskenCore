---@meta

---Where a shown page opens, a search result or a followed link names it
---@class KajiGUIPageTarget
---@field tabId string?
---@field itemKey string?

---A view a page that takes the window was opened from, where Back goes
---@class KajiGUIPageView
---@field id string
---@field itemKey? any
---@field tabId? any

---The saved half of a theme, an addon's copy of Core.ThemeDefaults
---@class KajiThemeStore
---@field mode 'preset'|'class'|'custom'
---@field selectedPreset string
---@field customColors table<string, number[]>
---@field fontSizeNormal number
---@field fontSizeSmall number
---@field fontSizeMedium number
---@field fontSizeLarge number
---@field fontOutline string

-- Kaji --

---@class Kaji
---@field windows KajiGUIWindowMixin[] every settings window, see Window.lua

---@class KajiGUIInstanceMixin : CallbackHandler.Target
---@field overlay Frame
---@field theme KajiTheme
---@field classColorProvider fun(): ColorMixin?
---@field _storeAccessor (fun(): table?)?
---@field _defaultPreset string what a new or reset theme starts on
---@field _acquired table<table, string> widget -> its type, while in use
---@field _themeCallbacks CallbackHandler.Registry
---@field _pools table
---@field _poolHost Frame
---@field _pages table?
---@field _flashContainer Frame?
---@field _flashToken number?
---@field _frameChooser table?
---@field _contextMenu table? the open menu: its frame and armed state
---@field _flyout KajiFlyout?
---@field _activePrompt Frame?
---@field _activeDropdown Frame?
---@field _dropdownPool table?
---@field _noticesSeen table?
---@field _releasedHoverKey any
---@field _releasedHoverCard any

---An instance is the mixin plus its data, one type for both
---@alias KajiGUIInstance KajiGUIInstanceMixin

-- ContextMenu --

---@class KajiGUIContextMenuEntry
---@field text? string
---@field onClick? fun()
---@field submenu? KajiGUIContextMenuEntry[] opens beside the entry on hover, its onClick is ignored
---@field disabled? boolean
---@field selected? boolean the current choice, in the accent
---@field note? string|number a muted text at the right end, not on one with a submenu
---@field divider? boolean a line in place of an entry

-- Flyout --

---@class KajiFlyout
---@field frame Frame|BackdropTemplate
---@field content Frame the page's parent
---@field armed boolean the press that opened it has passed
---@field owner Frame? the widget it's open for

---@class KajiFlyoutConfig
---@field width number
---@field build fun(page: KajiGUIPage)

-- Dialog --

---@class KajiFlashOptions
---@field duration? number
---@field size? 'small'|'normal'|'large'|number
---@field parent? Frame
---@field x? number
---@field y? number
---@field anchorFrom? string
---@field anchorTo? string

---@class KajiPromptTexture
---@field path string|number
---@field glow? string|number its glow art, as the header icons have
---@field width? number
---@field height? number
---@field color? { r: number, g: number, b: number }

---@class KajiPromptOptions
---@field title? string
---@field text? string
---@field width? number
---@field editBox? boolean
---@field editBoxLabel? string
---@field texture? KajiPromptTexture
---@field onAccept? function
---@field onCancel? function
---@field acceptText? string
---@field cancelText? string
---@field altText? string a third button between accept and cancel, for a prompt with two ways forward
---@field onAlt? function

-- FrameChooser --

---@alias KajiGUIFrameFinder fun(): Frame?, string?, string?

-- How Select Frame deals with frames that have no global name of their own
---@class KajiGUIFrameNames
---@field find KajiGUIFrameFinder the frame under the cursor, the name to save and what to show for it
---@field describe fun(frameName: string): string what the box shows for a saved name
---@field read fun(text: string): string? the name to save for a typed text, nil keeps the old one
---@field tooltip string?

---@class KajiGUIFrameChooser
---@field gui KajiGUIInstance
---@field active boolean
---@field initialValue string?
---@field find KajiGUIFrameFinder?

-- Theme --

---@class KajiGUIInstanceMixin
---@field theme KajiTheme

---@class KajiTheme
---@field bgDark number[]
---@field bgMedium number[]
---@field bgLight number[]
---@field bgHover number[]
---@field border number[]
---@field widgetBorder number[]
---@field accent number[]
---@field accentHover number[]
---@field accentDim number[]
---@field textPrimary number[]
---@field textSecondary number[]
---@field textMuted number[]
---@field selectedBg number[]
---@field selectedText number[]
---@field error number[]
---@field success number[]
---@field warning number[]
---@field mixed number[] a setting that differs between the displays being edited together
---@field dragCursor string|number a cursor mode (number) or a cursor name, see SortableStack
---@field dragCursorHeld string|number

-- Util --

---@class KajiGUIBackdropSpec
---@field bg? string|number[] theme key or literal color; omit for no fill
---@field border? string|number[] theme key or literal color; omit for no edge
---@field edgeSize? string|number theme key or literal thickness (default 1)
---@field insets? table passed straight through to SetBackdrop
---@field bgAlpha? number overrides the fill color's own alpha
---@field borderAlpha? number overrides the edge color's own alpha

---@class KajiGUINotice
---@field level? "info"|"warning"|"error" defaults to warning
---@field title? string the tooltip's title, the level's name by default
---@field text string|string[] what the marker's tooltip says, several list as bullets

---@class KajiGUILink
---@field onClick fun() opens where the setting lives
---@field tooltip string where that is, e.g. "Open Duration Text"

---@class KajiGUIMixedEntry
---@field name string whose value it is, e.g. a display's name
---@field value any

---@class KajiTickBox : Frame, BackdropTemplate
---@field SetChecked fun(self: KajiTickBox, checked: boolean, instant?: boolean)
---@field SetHovered fun(self: KajiTickBox, hovered: boolean, instant?: boolean)
---@field SetTriState fun(self: KajiTickBox, state: boolean?) true a tick on success, false a cross on error, nil the accent
---@field Repaint fun(self: KajiTickBox) after a theme change
---@field SetEnabled fun(self: KajiTickBox, enabled: boolean) a disabled box keeps its fill but loses the glow

-- Kaji's state on any frame it styles, read by more than one of its Core files --

---@class Frame ---@diagnostic disable-line: class-shadows-builtin
---@field _kajiGui KajiGUIInstance? set by SetBackdrop, SetTooltip and SetNotice
---@field _mixedDescribe? fun(value: any): string set by SetMixed
---@field _tooltipAnchor? KajiTooltipAnchor set once where a kind of frame is built, cursor without

-- IconButton --

---@class KajiIconButtonMixin : Button
---@field _gui KajiGUIInstance
---@field _accent? boolean
---@field _hover number 0 at rest to 1 hovered
---@field _hoverTo number
---@field _restColor? number[]
---@field _restAlpha? number
---@field _active? boolean
---@field _onEnter? fun(button: KajiIconButton) after it lights, for an owner lighting its row too
---@field _onLeave? fun(button: KajiIconButton)
---@field icon Texture

---@class KajiIconButton : KajiIconButtonMixin

-- Tooltip --

---@alias KajiTooltipAnchor 'cursor'|'above'|'beside'

---A body under the title, a list one line each, a table with a default value line, or a filler
---@alias KajiTooltipBody string|string[]|{ text?: string, default?: any }|fun(tooltip: GameTooltip, frame: Frame)

-- PopupList --

---@class KajiPopupRow : Button
---@field text FontString
---@field selection table gui:CreateRowSelection's state

-- TabStrip --

---@class KajiTabMixin : Button
---@field gui KajiGUIInstance
---@field label FontString
---@field selection table
---@field selected? boolean set by the owner
---@field disabled? boolean set by the owner
---@field hovered? boolean
---@field value any what the owner's tab stands for

---@class KajiTab : KajiTabMixin

-- RenameBox --

---@class KajiRenameBoxMixin : EditBox, BackdropTemplate
---@field _gui KajiGUIInstance
---@field _onCommit? fun(text: string): boolean?
---@field _onEnd? fun()
---@field _label? FontString

---@class KajiRenameBox : KajiRenameBoxMixin

-- ListDrag --

---@class KajiListDragOptions
---@field owner Frame
---@field scrollFrame ScrollFrame
---@field scrollChild Frame
---@field scrollbar KajiGUIScrollbarMixin
---@field iconSize number the ghost's icon
---@field iconInset number the ghost's icon from its left edge
---@field find fun(state: table, cursorY: number): Frame?, any, ('before'|'after'|'into')? the spot under the cursor
---@field mark fun(state: table, row: Frame?) the list's own marks, as an 'into' fill, nil row clears them
---@field canOpen? fun(row: Frame): boolean a closed section the drag can open by resting on it
---@field open? fun(row: Frame)
---@field onDrop fun(state: table) state.target and state.position say where
---@field onChange fun() as a drag starts and stops, for repainting the rows

---@class KajiListDragGhost
---@field icon? string|number
---@field text string
---@field look? fun(icon: Texture) the list's own crop and tint

---@class KajiListDragMixin : Frame
---@field _gui KajiGUIInstance
---@field _opts KajiListDragOptions
---@field _ghost Frame|BackdropTemplate
---@field _ghostIcon Texture
---@field _ghostLabel FontString
---@field _line Texture
---@field state? table the running drag, with key, target, position and hoverTime

---@class KajiListDrag : KajiListDragMixin

-- Fold --

---@class KajiFold
---@field p number how far open, 0 to 1
---@field from number
---@field to 0|1
---@field t number seconds run
---@field duration number
---@field onDone? fun() a card section's, once it's finished
---@field header? table a card section's header, its arrow turning with the fold

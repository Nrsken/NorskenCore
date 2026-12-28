---@meta

-- ContentArea --

---@class KajiGUIPageSidebar : KajiGUIMiniSidebarConfig
---@field default? any the item picked when none is remembered
---@field create? fun(gui: KajiGUIInstance, parent: Frame, opts: KajiGUIColumnOptions): table a column of the page's own in place of a MiniSidebar

---What a page's column is made with
---@class KajiGUIColumnOptions
---@field onSelect fun(key: any, item: table)
---@field onBack? fun() leaves a page that takes the window

---@class KajiGUIPageTab
---@field id any
---@field text string
---@field disabled? boolean
---@field sidebar? KajiGUIPageSidebar the tab decides the item list

---@class KajiGUIPageDescriptor
---@field mode? 'clean'|'tabs'
---@field build fun(page: KajiGUIPage, tabId?: any, itemKey?: any, item?: table) the args after page are nil without them
---@field tabs? KajiGUIPageTab[]|fun(itemKey: any, item: table): KajiGUIPageTab[] per item of a page-level sidebar
---@field sidebar? KajiGUIPageSidebar beside the page, at page level the item decides the tabs
---@field search? (string|table)[] search terms the build doesn't show
---@field noHarvest? boolean search skips running the build
---@field onEnter? fun(pageId: string) on every ShowPage of this page, kept apart from build as search runs that
---@field onLeave? fun(pageId: string) when another page shows
---@field window? boolean takes the whole window, its sidebar hidden, a Back row atop its own list

---Creates the scrollable content host filling a parent frame
---@class KajiGUIContentHostOptions
---@field topOffset? number
---@field scrollbarOptions? KajiGUIScrollbarOptions
---@field onTakeWindow? fun(takes: boolean, left?: KajiGUIPageView) on every ShowPage, the view left when one starts taking it
---@field onBack? fun() what a column's Back row runs

---@class KajiGUIFooterBarMixin : Frame
---@field gui KajiGUIInstance
---@field line Texture
---@field text FontString
---@field lastButton? KajiGUIButton

---@alias KajiGUIFooterBar KajiGUIFooterBarMixin

---@class KajiGUIContentHost
---@field _pageFooter? KajiGUIFooterBar the open page's own, taken away with it
---@field frame Frame
---@field scrollFrame ScrollFrame
---@field scrollChild Frame
---@field scrollbar any
---@field UpdateScrollbar fun(): void
---@field ShowPage fun(self: KajiGUIContentHost, id: string, target?: table): void
---@field FlashWidget fun(self: KajiGUIContentHost, widget: Frame): void
---@field ScrollToLabel fun(self: KajiGUIContentHost, label: string): void
---@field SetHeader fun(self: KajiGUIContentHost, headerFrame?: Frame, height?: number): void
---@field SetFooter fun(self: KajiGUIContentHost, footerFrame?: Frame, height?: number): void
---@field page? KajiGUIPage
---@field currentId? string
---@field view? string the page, tab and item last built, what a side panel belongs to
---@field tabStrip? table
---@field miniSidebar? table

-- ItemTree --

---@class KajiGUIItemTreeRowData
---@field key any
---@field text string
---@field icon? string|number
---@field depth? number
---@field enabled? boolean
---@field loadState? 'loaded'|'standby'|'unloaded' draws the state dot
---@field stateTitle? string the state dot's tooltip
---@field stateText? string
---@field preview? 0|1|2 draws the eye
---@field isGroup? boolean folds its children
---@field children? KajiGUIItemTreeRowData[]
---@field canMoveUp? boolean reorders it inside its group
---@field canMoveDown? boolean
---@field fixed? boolean a child with no reorder column, the ungroup arrow only shows with sd.onUngroup
---@field badge? { texture: string|number, tipTitle?: string, tipText?: string } where a group's fold button sits
---@field mark? KajiGUIItemTreeMark right of the state dot
---@field note? string a short text right of the state dot or in its place, for a row without a mark
---@field draw? fun(canvas: Frame, size: number): boolean? draws the picture itself, true shows it over the icon
---@field tooltip? fun(tooltip: GameTooltip)

---@class KajiGUIItemTreeMark
---@field texture string|number
---@field color string the theme key it's tinted with, so a theme change repaints it
---@field tipTitle? string
---@field tipText? string

---@class KajiGUIItemTreeSectionData
---@field key any
---@field text? string a section without one has no band
---@field collapsed? boolean
---@field rows KajiGUIItemTreeRowData[]
---@field preview? 0|1|2 draws the section's eye

---@class KajiGUITreeRow : Button
---@field data KajiGUIItemTreeRowData
---@field _noticeMarker? Frame the warning marker left of the eye, made by gui:SetNotice
---@field inUse boolean
---@field bg Texture
---@field hovered boolean?
---@field selection table gui:CreateRowSelection's state; its bar sits on bg
---@field dropFill Texture
---@field up KajiIconButton
---@field ungroup KajiIconButton
---@field down KajiIconButton
---@field iconBorder Texture
---@field icon Texture
---@field canvas Frame the drawn picture, shown instead of icon when the display has one
---@field title FontString
---@field expand KajiIconButton
---@field badge KajiIconButton
---@field state KajiIconButton
---@field mark KajiIconButton
---@field note FontString
---@field eye KajiIconButton

---@class KajiGUITreeSection : Frame, BackdropTemplate
---@field data KajiGUIItemTreeSectionData
---@field inUse boolean
---@field label FontString
---@field collapse KajiIconButton
---@field eye KajiIconButton

-- MiniSidebar --

---@class KajiGUIMiniSidebarRow : Button
---@field key any
---@field item table
---@field mark Texture
---@field hovered boolean?

---@class KajiGUIMiniSidebarItem
---@field key any
---@field text string
---@field icon? string|number
---@field iconColor? number[] tints the icon
---@field iconCoords? number[] crops the icon, left right top bottom
---@field accent? number[] the icon border's color, a class color say
---@field disabled? boolean dims the row and desaturates its icon
---@field hidden? boolean selectable without a row, for a page a header button opens
---@field mark? KajiGUIMiniSidebarMark
---@field type? 'header'|'label' a folding section of items or a caption over the rows after it
---@field items? KajiGUIMiniSidebarItem[] a section's rows, one level deep
---@field defaultExpanded? boolean
---@field renamable? boolean a double-click starts a rename
---@field draggable? boolean

---A small white icon at a row's right end, a state such as done
---@class KajiGUIMiniSidebarMark
---@field texture string
---@field color string the theme key it's tinted with, so a theme change repaints it

---@class KajiGUIMiniSidebarConfig
---@field items table|fun(): table KajiGUIMiniSidebarItem entries
---@field width? number
---@field buttons? table[] the first rows, one with a key is selectable, one without is an action row
---@field renderItem? fun(itemFrame: Frame, item: table, selected: boolean) draws a row instead of the default
---@field onContextMenu? fun(key: any, item: table, itemFrame: Frame) a right-click on a row or a section head
---@field onToggle? fun(key: any, expanded: boolean) the caller keeps it and hands it back as defaultExpanded
---@field onRename? fun(key: any, text: string, item: table): boolean? false keeps the box open as an error
---@field onMove? fun(key: any, targetKey: any, position: 'before'|'after'|'into') turns on dragging
---@field canDrop? fun(item: table, target: table, position: string): boolean every spot is allowed without it

-- PageHeader --

---@class KajiGUIHeaderSwitch
---@field text string
---@field value boolean
---@field enabled? boolean
---@field msgText? string
---@field onToggle fun(checked: boolean)

---@class KajiGUIPageHeader
---@field frame Frame the whole header, for host:SetHeader

-- Scrollbar --

---@class KajiGUIScrollbarMixin : Slider
---@field thumb Texture unseen, the slim line drawn follows it
---@field up KajiIconButton
---@field down KajiIconButton
---@field onValueChanged? fun(self: Slider, value: number)
---@field _scrollFrame ScrollFrame

---@class KajiGUIScrollbarOptions
---@field width? number
---@field thumbHeight? number
---@field padding? { top: number, bottom: number, right: number }
---@field scrollStep? number
---@field anchorToScrollFrame? boolean placed on the scroll frame instead of its parent

-- Search --

---@class KajiGUISearchBoxOptions
---@field placeholder? string Search... by default
---@field onChanged? fun(text: string) as the user types
---@field onEnter? fun(text: string) after Enter takes the focus away
---@field onEscape? fun() after Escape clears it
---@field height? number the box, SearchBoxHeight by default
---@field fieldTop? number the field from the box's top, barInset by default

---@class KajiGUISearchBox : Frame
---@field text string What's typed, '' while the placeholder shows
---@field editBox EditBox
---@field Clear fun() Empties the field and fires onChanged('')

-- SidePanel --

---@class KajiGUISidePanelConfig
---@field key string the box's identity in its view, the same after a card rebuild
---@field title string
---@field tooltip? string the edit box button's, under the title
---@field build fun(page: KajiGUIPage, insert: fun(code: string))

---@class KajiGUISidePanel
---@field frame Frame|BackdropTemplate
---@field title FontString
---@field scrollFrame ScrollFrame
---@field scrollChild Frame
---@field scrollbar KajiGUIScrollbarMixin
---@field UpdateScrollbar fun()

---@class KajiGUISidePanelState
---@field window KajiGUIWindowMixin
---@field panel KajiGUISidePanel
---@field key string
---@field view? string
---@field box? KajiGUIEditBoxMixin
---@field cursor? number

-- Sidebar --

---@class KajiGUISidebarItem : Button
---@field id? string
---@field searchResult? table
---@field disabled? boolean

---@class KajiGUISidebarEntry
---@field type 'header'|'item' a folding section or a leaf styled as a header that opens page id
---@field id any
---@field text string
---@field defaultExpanded? boolean
---@field items? { id: any, text: string }[] a section's rows

---@class KajiGUISidebarConfig
---@field config? KajiGUISidebarEntry[]
---@field onSelect fun(id: any, searchResult?: table)
---@field isDisabled? fun(entry: table): boolean
---@field top? number room at the panel's top for what the window puts there
---@field onPage? boolean on a page's ground already, so it paints none of its own
---@field onScrollbar? fun(shown: boolean)

-- Window --

---@class KajiGUIColumnSlide
---@field folds table<string, KajiFold>
---@field openWidth number the column's
---@field restingWidth number the window's once it's done
---@field onStep fun(shown: number, done: boolean)

---@class KajiGUIWindowMixin
---@field gui KajiGUIInstance
---@field frame Frame & BackdropTemplate
---@field header Frame
---@field footer Frame
---@field _footerText? FontString
---@field content KajiGUIContentHost
---@field contentContainer Frame
---@field _state? table
---@field _defW number
---@field _minW number
---@field _minH number
---@field _defH number
---@field _columnWidth number
---@field _columnSlide? KajiGUIColumnSlide a column opening or closing
---@field sidebar? table
---@field _defaultPage? string
---@field _staysInCombat? boolean
---@field _taken? boolean a page taking the window shows
---@field _returnView? KajiGUIPageView
---@field _windowPageButton? KajiHeaderButton

---@class KajiHeaderButtonConfig
---@field icon string
---@field glow? string
---@field size? number
---@field minSize? number the smallest a slim header draws it
---@field width? number the drawn shape's
---@field xOffset? number centers off-center art
---@field yOffset? number
---@field rotation? number degrees
---@field strata? FrameStrata
---@field onClick? fun(btn: KajiHeaderButton)
---@field tooltip? string
---@field windowPage? boolean opens a page that takes the window, so it leads back out and is lit there

---@class KajiHeaderButton : KajiIconButton

---@class KajiFooterSocialConfig
---@field icon string
---@field glow? string
---@field size? number
---@field width? number the drawn shape's
---@field color? number[] the icon's on hover and its tooltip title's, the accent without it
---@field onClick? fun()
---@field tooltip? string
---@field tooltipText? string

---@class KajiGUIWindowSidebarOptions
---@field isDisabled? fun(entry: table): boolean
---@field redirect? fun(id: any): boolean
---@field search? table[] entries searched like the config's but not listed

---@class KajiGUIWindowLogo
---@field layers table[] { texture, size, anchor, color, alpha, glow? } each
---@field title string the start of the addon's name, centered over the version
---@field titleAccent string the rest of it, in the accent
---@field version? string
---@field oneLine? boolean the version beside the name, for a slim header

---@class KajiGUIWindowOptions
---@field name? string global frame name
---@field size? number[] { width, height }
---@field minSize? number[] { minWidth, minHeight }
---@field resizable? boolean false keeps the window at its size, with no handle
---@field headerInset? number moves the header buttons in from the right edge
---@field logo? KajiGUIWindowLogo
---@field state? table { load: fun(): table?, save: fun(data: table) } addon-owned persistence
---@field defaultPage? string page id shown on first open
---@field onShow? fun()
---@field onClose? fun()
---@field onCombatDefer? fun() called when Show is blocked by combat
---@field staysInCombat? boolean opens and stays open in combat, needs a name

---@class KajiGUIWindow : KajiGUIWindowMixin

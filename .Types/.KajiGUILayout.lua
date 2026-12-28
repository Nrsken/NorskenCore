---@meta

-- Card --

---@class KajiGUICardMixin : Frame
---@field gui KajiGUIInstance
---@field content Frame
---@field header Frame|BackdropTemplate
---@field titleText FontString
---@field corners Frame holds the accent corner ticks, kept above the header band
---@field cornerTicks Texture[]
---@field headerHeight number
---@field contentHeight number
---@field rows table
---@field currentY number
---@field _leadPad? number
---@field _onHeightChanged? fun(card: KajiGUICard) set by the card stack, for rows that resize themselves
---@field _enabledHandler? fun(enabled: boolean) see FluentCard:SetEnabledHandler
---@field _yOffset number
---@field _body? KajiGUIBodyMixin the section body new rows go into, between BeginBody and EndBody
---@field _bodies KajiGUIBodyMixin[] pooled section bodies
---@field _anims table<any, table> [section key] = { p, from, to, t, duration, onDone?, header? }
---@field _driver? Frame steps the section animations

---@class KajiGUIBodyMixin : Frame
---@field _owner KajiGUICard
---@field _inUse boolean
---@field _key any
---@field _isBody boolean
---@field _parentBody? KajiGUIBodyMixin
---@field _layoutHeight number
---@field rows Frame[]

---@class KajiGUICardHeaderButtonConfig
---@field atlas? string
---@field texture? string|number
---@field size? number
---@field rotation? number
---@field color? string a theme key it rests in instead of the accent, as 'error' for a remove
---@field tooltip? string
---@field onClick fun()

---@class KajiGUICardConfig
---@field yOffset? number
---@field width? number

---@alias KajiGUICard KajiGUICardMixin

---@class KajiGUIRowMixin : Frame
---@field gui KajiGUIInstance
---@field widgets table
---@field _rowHeight number
---@field _indent number left inset before the first widget
---@field _divider? Texture the bottom rule SetDivider shows
---@field _card? KajiGUICard set when the row is added to a card
---@field _flush? boolean first or last in its card, it reaches the card's edge

---@class KajiGUIRowConfig
---@field height? number
---@field indent? number

---@alias KajiGUIRow KajiGUIRowMixin

-- CardStack --

---@class KajiGUICardStackMixin
---@field gui KajiGUIInstance owning instance (for theme)
---@field parent Frame the scroll child cards live in
---@field topOffset number y position of the first card
---@field cards KajiGUICardMixin[] ordered cards
---@field laying boolean
---@field pending boolean
---@field onLayout? fun(height: number)

---@class KajiGUICardStack : KajiGUICardStackMixin

-- Page --

---Widget config for the fluent row methods, every field optional
---@class KajiGUIWidgetConfig
---@field width? number|'fill' a share of the row, 0.5 by default, fill takes what the others leave
---@field spacing? number
---@field xOffset? number
---@field yOffset? number
---@field fixedWidth? number pixels, in place of a share of the row
---@field columnAt? number where in the row (0..1) this widget starts, for columns that hold whatever the row's width
---@field conditions? string[] extra condition groups on top of the card's group
---@field master? boolean if true the widget is left ungated (never disabled)

---@class KajiGUIFluentRow
---@field real KajiGUIRow the underlying row frame
---@field card KajiGUIFluentCard owning card

---@class KajiGUIFluentCard
---@field real KajiGUICard the underlying card
---@field page KajiGUIPage owning page
---@field defaultGroup? string condition group every widget in this card inherits
---@field widgets Frame[] manager-registered widgets, cleared on rebuild
---@field buildFn? fun(card: KajiGUIFluentCard)

---@class KajiGUISetting
---@field key string where in the settings table its value is kept
---@field label string
---@field tooltip? string what it does
---@field default? boolean|number a tooltip line naming it, for a CVar
---@field slider? KajiGUISettingRange a slider in place of the switch
---@field options? table a dropdown in place of the switch, as Dropdown's options
---@field media? "font"|"statusbar"|"spark"|"sound"|"border"|"background" a searchable dropdown of LSM media
---@field link? KajiGUILink an arrow after the label, opening where the rest of it is set
---@field conditions? string[] extra condition groups on top of the card's group

---@class KajiGUISectionConfig : KajiGUISectionHeaderConfig
---@field key? any

---@class KajiGUISubSectionConfig
---@field key any
---@field collapsed? boolean
---@field summary? string
---@field onToggle? fun()
---@field indent? number

---@class KajiGUISeparatorRowConfig : KajiGUISeparatorConfig
---@field spacing? number
---@field inSection? boolean

---@class KajiGUIPage
---@field gui KajiGUIInstance
---@field parent Frame scroll child
---@field manager KajiGUIStateManager
---@field stack KajiGUICardStack
---@field enabledFn? fun(): boolean
---@field cards KajiGUIFluentCard[]
---@field filler? table the one widget of a page without cards
---@field footer? KajiGUIFooterBar
---@field built boolean

---@class KajiGUIPageOptions
---@field enabled? fun(): boolean
---@field onLayout? fun(height: number)

-- StateManager --

---@class KajiGUIStateManagerMixin
---@field groups table<string, Frame[]>
---@field conditions table<string, function>
---@field widgetGroups table<Frame, table<string, boolean>>

---@class KajiGUIStateManager : KajiGUIStateManagerMixin

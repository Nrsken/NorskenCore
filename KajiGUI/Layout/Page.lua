---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local L = Core.L

--[[
# Page

Cards and widgets built fluently on a scroll child, over CardStack and StateManager

## Example

local page = gui:CreatePage(scrollChild, yOffset, { enabled = function() return db.Enabled end })
page:SetCondition('custom', function() return db.Mode == 'custom' end)

local card = page:Card(L['Appearance'], 'all')
card:Row(40):Dropdown(L['Style'], {
    -- Every widget takes these beside its own options
    width = 0.5, -- A share of the row, or 'fill' for what the others leave
    fixedWidth = 120, -- Pixels, in place of a share
    columnAt = 0.5, -- Where in the row it starts, for columns
    spacing = 8,
    xOffset = 0,
    yOffset = 0,
    conditions = { 'custom' }, -- Groups on top of the card's
    master = false, -- Never turned off, for the enable toggle itself
})

if card:Section(L['Advanced'], { key = 'advanced' }) then
    card:Row(40):Checkbox(L['Enable'], { value = db.Enabled })
end
card:EndSection()

return page:Finish()
]]

local setmetatable = setmetatable
local floor = math.floor
local wipe = table.wipe
local ipairs = ipairs
local unpack = unpack
local pairs = pairs
local PI = math.pi

-- Fluent Row --

---@class KajiGUIFluentRow
local FluentRow = {}
local FluentRowMeta = { __index = FluentRow }

---Adds a widget built on this row to it and registers it with the manager
---@generic W : Frame
---@param widget W
---@param config? KajiGUIWidgetConfig
---@return W widget
function FluentRow:_Add(widget, config)
    config = config or {}
    self.real:AddWidget(widget, config.width or config.widthPct, config.spacing, config.xOffset, config.yOffset, config.fixedWidth, config.columnAt)
    self.card:_Track(widget, config)
    return widget
end

---Adds a widget of any registered type, for an addon's own widgets with no fluent shortcut
---@param widgetType string
---@param label? string
---@param config? KajiGUIWidgetConfig
---@return Frame widget
function FluentRow:Widget(widgetType, label, config)
    return self:_Add(self.card.page.gui:BuildWidget(widgetType, self.real, label, config), config)
end

---@param label? string
---@param config? KajiGUICheckboxConfig
---@return KajiGUICheckbox widget
function FluentRow:Checkbox(label, config)
    return self:_Add(self.card.page.gui:CreateCheckbox(self.real, label, config), config)
end

---@param label string
---@param config? KajiGUISettingRowConfig
---@return KajiGUISettingRow widget
function FluentRow:SettingRow(label, config)
    return self:_Add(self.card.page.gui:CreateSettingRow(self.real, label, config), config)
end

---@param label? string
---@param config? KajiGUISlimCheckboxConfig
---@return KajiGUISlimCheckbox widget
function FluentRow:SlimCheckbox(label, config)
    return self:_Add(self.card.page.gui:CreateSlimCheckbox(self.real, label, config), config)
end

---@param label? string
---@param config? KajiGUIRadioConfig
---@return KajiGUIRadio widget
function FluentRow:Radio(label, config)
    return self:_Add(self.card.page.gui:CreateRadio(self.real, label, config), config)
end

---@param label? string
---@param config? KajiGUISliderConfig
---@return KajiGUISlider widget
function FluentRow:Slider(label, config)
    return self:_Add(self.card.page.gui:CreateSlider(self.real, label, config), config)
end

---@param label? string
---@param config? KajiGUIDropdownConfig
---@return KajiGUIDropdown widget
function FluentRow:Dropdown(label, config)
    return self:_Add(self.card.page.gui:CreateDropdown(self.real, label, config), config)
end

---@param label? string
---@param config? KajiGUIButtonConfig
---@return KajiGUIButton widget
function FluentRow:Button(label, config)
    return self:_Add(self.card.page.gui:CreateButton(self.real, label, config), config)
end

---@param label? string
---@param config? KajiGUIColorPickerConfig
---@return KajiGUIColorPicker widget
function FluentRow:ColorPicker(label, config)
    return self:_Add(self.card.page.gui:CreateColorPicker(self.real, label, config), config)
end

---@param label? string
---@param config? KajiGUIEditBoxConfig
---@return KajiGUIEditBox widget
function FluentRow:EditBox(label, config)
    return self:_Add(self.card.page.gui:CreateEditBox(self.real, label, config), config)
end

---@param label? string
---@param config? KajiGUIMultiLineEditBoxConfig
---@return KajiGUIMultiLineEditBox widget
function FluentRow:MultiLineEditBox(label, config)
    return self:_Add(self.card.page.gui:CreateMultiLineEditBox(self.real, label, config), config)
end

---@param label? string
---@param config? KajiGUITextConfig
---@return KajiGUIText widget
function FluentRow:Text(label, config)
    return self:_Add(self.card.page.gui:CreateText(self.real, label, config), config)
end

---@param label string
---@param config? KajiGUIListRowConfig
---@return KajiGUIListRow widget
function FluentRow:ListRow(label, config)
    return self:_Add(self.card.page.gui:CreateListRow(self.real, label, config), config)
end

---@param label? string
---@param config? KajiGUIAnchorPickerConfig
---@return KajiGUIAnchorPicker widget
function FluentRow:AnchorPicker(label, config)
    return self:_Add(self.card.page.gui:CreateAnchorPicker(self.real, label, config), config)
end

---Equal shares come out equally wide, as a grid of tiles
---@return self
function FluentRow:Even()
    self.real._even = true
    return self
end

---Draws a thin rule along the row's bottom edge, for table-like lists
---@return KajiGUIFluentRow
function FluentRow:Divider()
    self.real:SetDivider(true)
    return self
end

---Puts a light band behind the row, for every other row of a long list
---@param shown? boolean defaults to true
---@return KajiGUIFluentRow
function FluentRow:Stripe(shown)
    self.real:SetStripe(shown ~= false)
    return self
end

---Icon has a (parent, config) signature, so it gets its own method
---@param config? KajiGUIIconConfig
---@return KajiGUIIcon widget
function FluentRow:Icon(config)
    return self:_Add(self.card.page.gui:CreateIcon(self.real, nil, config), config)
end

-- Fluent Card --

---@class KajiGUIFluentCard
local FluentCard = {}
local FluentCardMeta = { __index = FluentCard }

---Tracks a widget with the page's manager unless config.master is true
---It joins the card's defaultGroup and any groups in config.conditions
---@param widget Frame
---@param config table
function FluentCard:_Track(widget, config)
    if config.master then return end

    local groups = {}
    if self.defaultGroup then
        groups[#groups + 1] = self.defaultGroup
    end

    if config.conditions then
        for _, condition in ipairs(config.conditions) do
            groups[#groups + 1] = condition
        end
    end

    if #groups > 0 then
        self.page.manager:Register(widget, unpack(groups))
        self.widgets[#self.widgets + 1] = widget
    end
end

---@param height number
---@param spacing? number trailing spacing, 0 for the last row in a card
---@param indent? number left inset, the widgets share the width that is left
---@return KajiGUIFluentRow
function FluentCard:Row(height, spacing, indent)
    local row = self.page.gui:CreateRow(self.real.content, height, indent)
    self.real:AddRow(row, height, spacing)
    return setmetatable({ real = row, card = self }, FluentRowMeta)
end

---A setting row for each switch, slider or dropdown, a line between them and any right above
---@param db table<string, any> where they are kept
---@param settings KajiGUISetting[]
---@param onChange? fun()
---@return self
function FluentCard:SettingRows(db, settings, onChange)
    local host = self.real._body or self.real
    local above = host.rows[#host.rows]
    if above and above._flush then
        above:SetDivider(true)
    end

    for i, setting in ipairs(settings) do
        local row = self:Row(self.page.gui.theme.rowHeight, 0)
        row.real._flush = true
        if i < #settings then
            row:Divider()
        end
        row:SettingRow(setting.label, {
            width = 1,
            tooltip = setting.tooltip,
            value = db[setting.key],
            default = setting.default,
            slider = setting.slider,
            options = setting.options,
            media = setting.media,
            link = setting.link,
            conditions = setting.conditions,
            callback = function(value)
                db[setting.key] = value
                if onChange then
                    onChange()
                end
                self.page:Refresh()
            end,
        })
    end
    host:Relayout()
    return self
end

---@param title string
---@return self
function FluentCard:SetTitle(title)
    self.real:SetTitle(title)
    return self
end

---A marker after the card's title, for a message about the whole card, nil removes it
---@param notice? KajiGUINotice
---@return self
function FluentCard:SetNotice(notice)
    self.real:SetNotice(notice)
    return self
end

---Gives the card its own enable logic, for cards whose controls gate each other
---The state manager defers the card, so fn runs after every plain widget and wins
---@param fn fun(enabled: boolean)
---@return self
function FluentCard:SetEnabledHandler(fn)
    self.real._hasInternalWidgetState = true
    self.real._enabledHandler = fn
    return self
end

---A callback that reads outside state back in, as after a mover drag
---@param fn fun()
---@return self
function FluentCard:OnExternalRefresh(fn)
    self.real._refreshPositions = fn
    return self
end

-- A gap above the header when rows come before it
---@param card KajiGUICard
---@param header KajiGUISectionHeader
local function AddSectionHeader(card, header)
    local host = card._body or card
    local lead = #host.rows > 0 and card.gui.theme.paddingSmall / 2 or 0
    header._layoutOffsetY = lead
    card:AddRow(header, header.layoutHeight + lead)
end

---A collapsible section header, false when collapsed so the caller skips the body
---The body animates and runs until the next Section, a Separator or :EndSection
---@param title string
---@param config? KajiGUISectionConfig
---@return boolean expanded
---@return KajiGUISectionHeader header for SetTitle/SetSummary while its settings change
function FluentCard:Section(title, config)
    config = config or {}
    local real = self.real
    real:EndBody()

    -- Keyless sections go by their place in the card, as titles carry counts that change
    self._sectionCount = (self._sectionCount or 0) + 1
    local key = config.key or self._sectionCount

    local header
    local headerConfig = {}
    for k, v in pairs(config) do
        headerConfig[k] = v
    end

    headerConfig.onToggle = config.onToggle and function()
        local running = real:GetSectionAnim(key)
        if running and running.to == 0 then
            -- Turned round while closing, so it never closed and the caller isn't told
            real:AnimateSection(key, 1).header = header
        elseif config.collapsed then
            real:AnimateSection(key, 1).header = header
            config.onToggle()
        else
            -- The arrow turns with the body and a rebuild hands the new header over
            real:AnimateSection(key, 0, config.onToggle).header = header
        end
    end

    header = self.page.gui:CreateSectionHeader(real.content, title, headerConfig)
    header:ClaimHover(real, key)
    -- A pooled header may last have been a sub-section's
    header._layoutIndent = nil
    AddSectionHeader(real, header)

    local anim = real:GetSectionAnim(key)
    if anim then
        anim.header = header
        header.arrow:SetRotation((1 - anim.p) * PI / 2)
    end

    if not config.collapsed then
        real:BeginBody(key)
    end

    return not config.collapsed, header
end

---Ends the current section's body, for rows after it that belong to the card itself
---@return self
function FluentCard:EndSection()
    self.real:EndBody()
    return self
end

---A collapsible header inside an open section, for that section's less used settings
---Its body runs until the next SubSection, :EndSubSection or the section's end
---@param title string
---@param config KajiGUISubSectionConfig
---@return boolean expanded
---@return KajiGUISectionHeader header for SetSummary while its settings change
function FluentCard:SubSection(title, config)
    local real = self.real
    real:EndNestedBody()
    local key = config.key

    local header
    local headerConfig = { collapsed = config.collapsed, summary = config.summary }
    headerConfig.onToggle = config.onToggle and function()
        local running = real:GetSectionAnim(key)
        if running and running.to == 0 then
            real:AnimateSection(key, 1).header = header
        elseif config.collapsed then
            real:AnimateSection(key, 1).header = header
            config.onToggle()
        else
            real:AnimateSection(key, 0, config.onToggle).header = header
        end
    end

    header = self.page.gui:CreateSectionHeader(real.content, title, headerConfig)
    header:ClaimHover(real, key)
    header._layoutIndent = config.indent
    AddSectionHeader(real, header)

    local anim = real:GetSectionAnim(key)
    if anim then
        anim.header = header
        header.arrow:SetRotation((1 - anim.p) * PI / 2)
    end

    if not config.collapsed then
        real:BeginBody(key, true)
    end

    return not config.collapsed, header
end

---Ends the current sub-section's body, so rows after it belong to the section again
---@return self
function FluentCard:EndSubSection()
    self.real:EndNestedBody()
    return self
end

---An icon action at the right end of the card's header
---@param config KajiGUICardHeaderButtonConfig
---@return self
function FluentCard:HeaderButton(config)
    self.real:SetHeaderButton(config)
    return self
end

---A full-width separator row, with config.useLabel a heading with its own rule
---With config.inSection it stays inside the open section instead of ending it
---@param label? string
---@param config? KajiGUISeparatorRowConfig
---@return self
function FluentCard:Separator(label, config)
    local theme = self.page.gui.theme
    if config and config.inSection then
        self.real:EndNestedBody()
    else
        self.real:EndBody()
    end
    local sep = self.page.gui:CreateSeparator(self.real.content, label, config)
    local height = config and config.height or (config and config.useLabel and theme.rowHeightLabelSeparator or theme.rowHeightSeparator)
    self.real:AddRow(sep, height, config and config.spacing)
    return self
end

---Builds a premade card's rows into this card, for one in a section the caller titles
---@param name string key in Kaji.premadeCards
---@param config? table
---@return self
function FluentCard:Premade(name, config)
    local def = Kaji.premadeCards[name]
    if not def then
        error("Unknown premade card '" .. tostring(name) .. "'", 2)
    end

    def.build(self, config or {}, self.page.gui)
    return self
end

---Clears every widget and runs buildFn again, a new buildFn replacing the old one
---@param buildFn? fun(card: KajiGUIFluentCard)
---@return self
function FluentCard:Rebuild(buildFn)
    if buildFn then
        self.buildFn = buildFn
    end

    for _, widget in ipairs(self.widgets) do
        self.page.manager:Unregister(widget)
    end
    wipe(self.widgets)

    local function Build()
        self._sectionCount = 0
        self.real:Reset()
        if self.buildFn then
            self.buildFn(self)
        end

        self.real:EndBody()
    end

    -- Finish does the first layout, so only a live page reflows here
    if not self.page.built then
        Build()
        return self
    end

    -- Laid out once at the end, as a pass over the half-built card loses the scroll position
    self.page.stack:Batch(Build)
    self.page:Refresh()

    return self
end

-- Page --

---@class KajiGUIPage
local Page = {}
local PageMeta = { __index = Page }

---@param name string
---@param fn fun(): boolean
---@return self
function Page:SetCondition(name, fn)
    self.manager:SetCondition(name, fn)
    return self
end

---Gates every widget on the page, set inside a page build before Finish
---@param fn fun(): boolean
---@return self
function Page:SetEnabled(fn)
    self.enabledFn = fn
    return self
end

---A row of actions under the scroll region that goes with the page, see gui:CreateFooterBar
---@param bar KajiGUIFooterBar
---@return self
function Page:SetFooter(bar)
    self.footer = bar
    return self
end

---@return boolean
function Page:IsEnabled()
    if self.enabledFn then
        return self.enabledFn() and true or false
    end

    return true
end

---Re-applies enabled/disabled state to every registered widget
function Page:Refresh()
    self.manager:UpdateAll(self:IsEnabled())
end

---@param title string
---@param group? string condition group the card and its widgets inherit (e.g. 'all')
---@return KajiGUIFluentCard
function Page:Card(title, group)
    local real = self.gui:CreateCard(self.parent, title, 0)
    self.stack:Add(real)
    if group then
        self.manager:Register(real, group)
    end

    local card = setmetatable({
        real = real,
        page = self,
        defaultGroup = group,
        widgets = {},
    }, FluentCardMeta)
    self.cards[#self.cards + 1] = card
    return card
end

-- Premade cards --

---Builds a registered premade card into the page, through card:Rebuild as any card
---@param name string key in Kaji.premadeCards
---@param config? table card config, `title` overrides the card's default
---@param group? string condition group (defaults to 'all')
---@return KajiGUIFluentCard
function Page:PremadeCard(name, config, group)
    local def = Kaji.premadeCards[name]
    if not def then
        error("Unknown premade card '" .. tostring(name) .. "'", 2)
    end

    config = config or {}
    local gui = self.gui
    local card = self:Card(config.title or L[def.title], group or 'all')
    return card:Rebuild(function(fluent) def.build(fluent, config, gui) end)
end

---One widget over the whole page in place of cards, which scrolls its own content
---@param widgetType string
---@param config? table
---@return Frame widget
function Page:Fill(widgetType, config)
    self.filler = self.gui:BuildWidget(widgetType, self.parent, nil, config)
    return self.filler
end

---Fits the widget filling the page to its scroll frame, once built and on each resize
function Page:FitHeight()
    local filler = self.filler
    if not filler then return end

    -- Rounded down, as a part of a pixel too much would bring up the page's scrollbar
    local height = floor(self.parent:GetParent():GetHeight())
    self.parent:NCSetHeight(height)
    filler:ClearAllPoints()
    filler:NCSetPoint('TOPLEFT', self.parent, 'TOPLEFT', 0, 0)
    filler:NCSetPoint('RIGHT', self.parent, 'RIGHT', 0, 0)
    filler:NCSetHeight(height)
    -- Told directly, as a widget placed at its last size raises no OnSizeChanged
    if filler.OnLayout then
        filler:OnLayout(filler:GetWidth())
    end
end

---Lays the page out and refreshes it the first time, returning its height
---@return number height
function Page:Finish()
    self.built = true
    self.stack:DoLayout()
    self:FitHeight()
    self:Refresh()
    return self.parent:GetHeight()
end

---Creates a page bound to a scroll child
---@param scrollChild Frame
---@param topOffset number initial y offset
---@param opts? KajiGUIPageOptions
---@return KajiGUIPage
function InstanceMixin:CreatePage(scrollChild, topOffset, opts)
    opts = opts or {}
    return setmetatable({
        gui = self,
        parent = scrollChild,
        manager = self:CreateStateManager(),
        stack = self:CreateCardStack(scrollChild, topOffset, opts.onLayout),
        enabledFn = opts.enabled,
        cards = {},
        built = false,
    }, PageMeta)
end

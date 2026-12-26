---@class NorskenCore
local Core = select(2, ...)
---@class Kaji
local Kaji = Core.Kaji
---@class KajiGUIInstanceMixin
local InstanceMixin = Kaji.InstanceMixin
local L = Core.L

--[[
# ContentArea

The window's content host, a scrollable region that builds a registered page by id. A page is clean
or a strip of tabs, with an item list beside it if it asks for one (KajiGUIPageDescriptor)

## Example

gui:RegisterPage('general', { build = function(page) page:Card(L['Options']) end })
host:ShowPage('general')
]]

local CreateFrame = CreateFrame
local strlower = string.lower
local tremove = table.remove
local strfind = string.find
local ipairs = ipairs
local max = math.max
local min = math.min
local Mixin = Mixin

local After = C_Timer.After

-- Footer bar --

local FOOTER_BUTTON_WIDTH = 100
local FOOTER_BUTTON_HEIGHT = 28

---@class KajiGUIFooterBarMixin
local FooterBarMixin = {}

---Adds a button at the right end, each one left of the last
---@param label? string
---@param config? KajiGUIButtonConfig
---@return KajiGUIButton
function FooterBarMixin:AddButton(label, config)
    local theme = self.gui.theme
    config = config or {}
    config.width, config.height = FOOTER_BUTTON_WIDTH, FOOTER_BUTTON_HEIGHT
    local button = self.gui:CreateButton(self, label, config)
    if self.lastButton then
        button:NCSetPoint('RIGHT', self.lastButton, 'LEFT', -theme.paddingMedium, 0)
    else
        button:NCSetPoint('RIGHT', self, 'RIGHT', -theme.paddingLarge, 0)
    end
    self.lastButton = button
    self.text:NCSetPoint('RIGHT', button, 'LEFT', -theme.paddingLarge, 0)
    return button
end

function FooterBarMixin:Restyle()
    local theme = self.gui.theme
    local border, muted = theme.border, theme.textMuted
    self.line:SetColorTexture(border[1], border[2], border[3], border[4])
    self.text:SetTextColor(muted[1], muted[2], muted[3], 1)
end

---A text at the left, cut off at the buttons, for host:SetFooter or page:SetFooter
---@param parent Frame the host's frame
---@return KajiGUIFooterBar
function InstanceMixin:CreateFooterBar(parent)
    local theme = self.theme
    local bar = Mixin(CreateFrame('Frame', nil, parent), FooterBarMixin)
    bar.gui = self

    bar.line = bar:CreateTexture(nil, 'BORDER')
    bar.line:NCSetHeight(theme.borderSize)
    bar.line:NCSetPoint('TOPLEFT', bar, 'TOPLEFT', 0, 0)
    bar.line:NCSetPoint('TOPRIGHT', bar, 'TOPRIGHT', 0, 0)

    bar.text = bar:CreateFontString(nil, 'OVERLAY')
    bar.text:NCSetPoint('LEFT', bar, 'LEFT', theme.paddingLarge, 0)
    bar.text:SetJustifyH('LEFT')
    bar.text:SetWordWrap(false)
    self:ApplyFont(bar.text, 'normal')

    bar:Restyle()
    self.RegisterCallback(bar, 'ThemeChanged', function() bar:Restyle() end)
    return bar
end

-- Page registry --

---Registers a page descriptor, the content host builds it on ShowPage(id)
---@param id string
---@param descriptor KajiGUIPageDescriptor
function InstanceMixin:RegisterPage(id, descriptor)
    self._pages = self._pages or {}
    -- Re-registering replaces the build function, so any labels harvested from the
    -- old one are stale
    if self._pages[id] then
        self:InvalidateSearchLabels(id)
    end
    self._pages[id] = descriptor
end

---Tears down the previous page. Every child here is a pooled card, so releasing them
---hands back their rows and widgets too and the frames get reused by the next page -
---orphaning them with SetParent(nil) leaked the whole subtree, permanently
---@param scrollChild Frame
function InstanceMixin:ClearScrollChild(scrollChild)
    local gui = self
    for _, child in ipairs({ scrollChild:GetChildren() }) do
        gui:ReleaseWidget(child)
    end
    scrollChild:NCSetHeight(1)
end

-- Host --

-- The frame owning the first FontString under root whose text holds label, any case
-- For jumping to a search result
local function FindOwnerByLabel(root, label)
    local q = strlower(label)
    local stack = { root }
    while #stack > 0 do
        local f = tremove(stack)
        for _, region in ipairs({ f:GetRegions() }) do
            if region:IsObjectType('FontString') then
                local t = region:GetText()
                if t and strfind(strlower(t), q, 1, true) then
                    return region:GetParent()
                end
            end
        end
        for _, child in ipairs({ f:GetChildren() }) do
            stack[#stack + 1] = child
        end
    end
end

---@param parent Frame
---@param opts? KajiGUIContentHostOptions
---@return table host
function InstanceMixin:CreateContentHost(parent, opts)
    opts = opts or {}
    local gui = self
    local theme = self.theme
    local topOffset = opts.topOffset or theme.paddingSmall
    local scrollbarWidth = (opts.scrollbarOptions and opts.scrollbarOptions.width) or theme.scrollbarWidth or 16

    local frame = CreateFrame('Frame', nil, parent, 'BackdropTemplate')
    frame:SetAllPoints(parent)
    -- Also covers the item list column, which sits inside this frame on a translucent fill
    gui:AddPageGround(frame)

    local scrollFrame = CreateFrame('ScrollFrame', nil, frame)
    scrollFrame:SetClipsChildren(true)

    local tabStrip, miniSidebar
    local sidebarInset = 0
    local header, headerHeight = nil, 0
    local footer, footerHeight = nil, 0

    -- The header spans the whole host, over the mini sidebar, the strip and the scroll region
    local function AnchorHeader()
        if tabStrip then
            tabStrip:SetTopInset(headerHeight)
        end
        if not header then return end
        header:ClearAllPoints()
        header:NCSetPoint('TOPLEFT', frame, 'TOPLEFT', 0, 0)
        header:NCSetPoint('TOPRIGHT', frame, 'TOPRIGHT', 0, 0)
        header:NCSetHeight(headerHeight)
    end

    -- Scroll region fills the host (clean mode), starts below the tab strip (tabs mode)
    -- and to the right of the mini sidebar when one is active
    local function AnchorScrollTop()
        AnchorHeader()
        scrollFrame:ClearAllPoints()
        scrollFrame:NCSetPoint('TOPLEFT', frame, 'TOPLEFT', 0, -headerHeight)
        scrollFrame:NCSetPoint('BOTTOMRIGHT', frame, 'BOTTOMRIGHT', 0, footerHeight)
    end
    local function AnchorScrollBelow(stripFrame)
        AnchorHeader()
        scrollFrame:ClearAllPoints()
        scrollFrame:NCSetPoint('TOPLEFT', stripFrame, 'BOTTOMLEFT', 0, 0)
        scrollFrame:NCSetPoint('TOPRIGHT', stripFrame, 'BOTTOMRIGHT', 0, 0)
        scrollFrame:NCSetPoint('BOTTOMRIGHT', frame, 'BOTTOMRIGHT', 0, footerHeight)
    end
    local function AnchorScrollBeside(sidebarFrame)
        AnchorHeader()
        scrollFrame:ClearAllPoints()
        scrollFrame:NCSetPoint('TOPLEFT', sidebarFrame, 'TOPRIGHT', 0, 0)
        scrollFrame:NCSetPoint('BOTTOMRIGHT', frame, 'BOTTOMRIGHT', 0, footerHeight)
    end
    AnchorScrollTop()

    local scrollChild = CreateFrame('Frame', nil, scrollFrame)
    scrollChild:NCSetHeight(1)
    scrollFrame:SetScrollChild(scrollChild)

    -- Anchored to the scroll region, not the host, so it starts below the tab strip in tabs mode
    local scrollbarOptions = opts.scrollbarOptions or {
        width = scrollbarWidth,
        thumbHeight = 40,
        padding = { top = -1, bottom = -1, right = 0 },
        scrollStep = 40,
    }
    scrollbarOptions.anchorToScrollFrame = true
    local scrollbar = gui:CreateScrollbar(scrollFrame, scrollbarOptions)

    local scrollbarVisible = false
    local function ApplyScrollChildWidth()
        local w = frame:GetWidth() - sidebarInset
        scrollChild:NCSetWidth(scrollbarVisible and (w - scrollbarWidth) or w)
    end

    local function UpdateScrollbar()
        scrollbarVisible = scrollbar:UpdateVisibility(scrollChild:GetHeight(), scrollFrame:GetHeight())
        ApplyScrollChildWidth()
    end

    scrollFrame:HookScript('OnShow', function() UpdateScrollbar() end)
    ApplyScrollChildWidth()

    ---@class KajiGUIContentHost
    local host = {
        frame = frame,
        scrollFrame = scrollFrame,
        scrollChild = scrollChild,
        scrollbar = scrollbar,
        UpdateScrollbar = UpdateScrollbar,
        _tabMemory = {}, -- Last selected tab id per page id
        _itemMemory = {}, -- Last selected sidebar item key per page/tab
    }

    scrollFrame:HookScript('OnSizeChanged', function()
        if host.page then
            -- The width first, so a widget filling the page lays out once
            ApplyScrollChildWidth()
            host.page:FitHeight()
        end
        UpdateScrollbar()
    end)

    -- The page's own footer goes with it, before the next page builds
    local function ClearPage()
        gui:ClearScrollChild(scrollChild)
        host.page = nil
        if host._pageFooter then
            host:SetFooter(nil)
            host._pageFooter = nil
        end
    end

    local ApplyTabsForItem -- Defined once the strip helpers exist

    ---@param value number
    local function SetScroll(value)
        if scrollbar:IsShown() then
            scrollbar:SetValue(value)
        else
            scrollFrame:SetVerticalScroll(value)
        end
    end

    local function ResetScroll()
        SetScroll(0)
    end

    -- Puts a page back at its offset once rebuilt, as far as its new height allows
    ---@param id string
    ---@param offset number
    local function RestoreScroll(id, offset)
        if offset <= 0 then return end
        local function Place()
            if host.currentId ~= id then return end
            UpdateScrollbar()
            SetScroll(min(offset, max(0, scrollChild:GetHeight() - scrollFrame:GetHeight())))
        end
        Place()
        -- Cards can settle their height a frame after the build
        After(0, Place)
    end

    -- A page-level sidebar beside tabs is the outer axis, the picked item decides the tabs
    -- A tab's own sidebar is the reverse. The inner axis is remembered by the outer one
    local function IsSidebarOuter(descriptor)
        return descriptor ~= nil and descriptor.sidebar ~= nil and (descriptor.mode or 'clean') == 'tabs'
    end

    local function ItemMemoryKey()
        if IsSidebarOuter(host._descriptor) then
            return host.currentId or ''
        end
        return (host.currentId or '') .. '/' .. (host._currentTab or '')
    end

    local function TabMemoryKey()
        if IsSidebarOuter(host._descriptor) then
            return (host.currentId or '') .. '/' .. (host._currentItem or '')
        end
        return host.currentId or ''
    end

    -- The tab list, which a sidebar-outer page may derive from the selected item
    ---@return table[]
    local function ResolveTabs(descriptor, itemKey, item)
        local tabs = descriptor.tabs
        if type(tabs) == 'function' then
            local resolved = select(2, Core:SafeCall(tabs, itemKey, item))
            return resolved or {}
        end
        return tabs or {}
    end

    -- The way back from a followed link, on the view it opened until another view builds
    local function GoBack()
        local back = host._back
        if not back then return end
        host._back = nil
        local target = { itemKey = back.itemKey, tabId = back.tabId }
        if back.window then
            back.window:ShowPage(back.id, target)
        else
            host:ShowPage(back.id, target)
        end
        RestoreScroll(back.id, back.scroll)
    end

    ---@param page table
    local function ShowBackButton(page)
        local first = page.cards[1]
        if not first then return end
        first:HeaderButton({ texture = gui.theme.backTexture, size = 18, tooltip = L['Back'], onClick = GoBack })
    end

    -- A fluent page in the cleared scroll child, its tab and item nil without a strip or sidebar
    local function BuildPage(descriptor, tabId, itemKey, item)
        local page = gui:CreatePage(scrollChild, topOffset, {
            onLayout = function() UpdateScrollbar() end,
        })
        Core:SafeCall(descriptor.build, page, tabId, itemKey, item)
        -- Before the layout, as a widget filling the page fits what the footer leaves
        if page.footer then
            host:SetFooter(page.footer, theme.rowHeight)
            host._pageFooter = page.footer
        end
        page:Finish()
        host.page = page
        UpdateScrollbar()

        local view = tostring(descriptor) .. '/' .. tostring(tabId) .. '/' .. tostring(itemKey)
        host.view = view
        Kaji.ViewBuilt(host)
        if host._following then
            host._landed = view
        elseif host._back and host._backView == view then
            ShowBackButton(page)
        else
            host._back = nil
        end
    end

    ---Runs a link's open, so the view it lands on offers a way back here, scroll and all
    ---@param open fun()
    ---@param window? table this host's window, which keeps its sidebar in step on the way back
    function host:FollowLink(open, window)
        local back = {
            id = host.currentId,
            itemKey = host._currentItem,
            tabId = host._currentTab,
            scroll = scrollFrame:GetVerticalScroll(),
            window = window,
        }
        host._following, host._landed = true, nil
        Core:SafeCall(open)
        host._following = nil
        if host._landed and host.page then
            host._back, host._backView = back, host._landed
            ShowBackButton(host.page)
        end
    end

    -- The mini sidebar runs from under the header to the host's foot
    -- In tabs mode the strip is inset beside it
    local function AnchorMiniSidebar()
        local msf = miniSidebar.frame
        msf:ClearAllPoints()
        msf:NCSetPoint('TOPLEFT', frame, 'TOPLEFT', 0, -headerHeight)
        msf:NCSetPoint('BOTTOMLEFT', frame, 'BOTTOMLEFT', 0, 0)
    end

    local function OnColumnSelect(key, item)
        local descriptor = host._descriptor
        if not descriptor then return end
        host._itemMemory[ItemMemoryKey()] = key
        host._currentItem, host._currentItemData = key, item
        ClearPage()
        -- An outer sidebar's item may offer other tabs and picking one rebuilds the page
        -- So ApplyTabsForItem owns the build there
        if IsSidebarOuter(descriptor) then
            ApplyTabsForItem(descriptor, key, item)
        else
            BuildPage(descriptor, host._currentTab, key, item)
        end
        ResetScroll()
    end

    local columns = {} -- [sd.create or "default"] = column, each built once

    -- The left column a sidebar descriptor asks for, made the active one
    ---@param sd table
    local function EnsureMiniSidebar(sd)
        local slot = sd.create or 'default'
        local column = columns[slot]
        if not column then
            local columnOpts = { onSelect = OnColumnSelect, onBack = opts.onBack }
            column = sd.create and sd.create(gui, frame, columnOpts) or gui:CreateMiniSidebar(frame, columnOpts)
            columns[slot] = column
        end

        if miniSidebar and miniSidebar ~= column then
            miniSidebar.frame:Hide()
        end
        miniSidebar = column
        host.miniSidebar = column
        return column
    end

    -- The per-tab sidebar (tabs) or the page-level one (clean / sidebar-outer)
    local function ResolveSidebar(descriptor, tabId)
        if descriptor.sidebar then
            return descriptor.sidebar
        end
        if tabId then
            for _, t in ipairs(descriptor.tabs or {}) do
                if t.id == tabId then
                    return t.sidebar
                end
            end
        end
        return nil
    end

    -- The item to pick, a search target's, else the remembered one, the default or the first
    local function ResolveInitialItem(items, preferred, remembered, default)
        local first, rem, def
        for _, data in ipairs(items or {}) do
            if preferred ~= nil and data.key == preferred then
                return data.key, data
            end
            if data.key == remembered then
                rem = rem or data
            end
            if data.key == default then
                def = data
            end
            if data.type ~= 'label' then
                first = first or data
            end
        end
        if rem then
            return rem.key, rem
        end
        if def then
            return def.key, def
        end
        if first then
            return first.key, first
        end
    end

    -- Shows a page's content or one of its tabs, with the mini sidebar when it asks for one
    local function ShowContent(descriptor, tabId)
        -- The search target is used once, here at the last builder
        -- So a later tab click that reaches ShowContent doesn't reuse a stale pick
        local target = host._pendingTarget
        host._pendingTarget = nil
        host._currentTab = tabId
        local sd = ResolveSidebar(descriptor, tabId)
        local stripFrame = tabId and tabStrip and tabStrip.frame or nil
        if sd then
            local ms = EnsureMiniSidebar(sd)
            local items = ms:SetConfig(sd)
            ms.frame:Show()
            sidebarInset = sd.width or 192
            AnchorMiniSidebar()
            if stripFrame then
                -- Strip sits right of the sidebar, so the scroll region below it is already clear of both
                tabStrip:SetLeftInset(sidebarInset)
                AnchorScrollBelow(stripFrame)
            else
                AnchorScrollBeside(ms.frame)
            end
            local key, item = ResolveInitialItem(items, target and target.itemKey, host._itemMemory[ItemMemoryKey()], sd.default)
            ms:SetSelected(key)
            -- A targeted item (a new or duplicated row, a search hit) is the one to come back to
            host._itemMemory[ItemMemoryKey()] = key
            host._currentItem, host._currentItemData = key, item
            BuildPage(descriptor, tabId, key, item)
        else
            if miniSidebar then
                miniSidebar.frame:Hide()
            end
            sidebarInset = 0
            host._currentItem, host._currentItemData = nil, nil
            if stripFrame then
                tabStrip:SetLeftInset(0)
                AnchorScrollBelow(stripFrame)
            else
                AnchorScrollTop()
            end
            BuildPage(descriptor, tabId)
        end
    end

    -- Tabs mode, a wrapping strip over content built per tab with ShowContent
    local function EnsureTabStrip()
        if tabStrip then
            return tabStrip
        end
        tabStrip = gui:CreateTabStrip(frame, {
            rightReserve = 0,
            onSelect = function(tabId)
                local descriptor = host._descriptor
                if not descriptor then return end
                host._currentTab = tabId
                host._tabMemory[TabMemoryKey()] = tabId
                ClearPage()
                -- An outer sidebar stays as it is, only the content below changes
                if IsSidebarOuter(descriptor) then
                    BuildPage(descriptor, tabId, host._currentItem, host._currentItemData)
                else
                    ShowContent(descriptor, tabId)
                end
                ResetScroll()
            end,
        })
        host.tabStrip = tabStrip
        return tabStrip
    end

    -- The tab to open, a search target's, else the one remembered or the first enabled
    local function ResolveInitialTab(tabs, preferred, remembered)
        local first, rem
        for _, t in ipairs(tabs) do
            if not t.disabled then
                if preferred ~= nil and t.id == preferred then
                    return t.id
                end
                if t.id == remembered then
                    rem = rem or t.id
                end
                first = first or t.id
            end
        end
        return rem or first
    end

    -- An outer sidebar rebuilds the strip for the item, keeping the tab if it's still there
    -- Picking a tab runs onSelect, which builds the page
    function ApplyTabsForItem(descriptor, itemKey, item)
        -- The search target's tab is used here, the last step of an outer sidebar's show
        -- A later item click comes through here too, with no target
        local target = host._pendingTarget
        host._pendingTarget = nil
        local tabs = ResolveTabs(descriptor, itemKey, item)

        -- An item with no tabs gets no strip, its content fills the space beside the sidebar
        -- Handled before the strip shows, so no empty strip hangs above the page
        if #tabs == 0 then
            if tabStrip then
                tabStrip.frame:Hide()
            end
            host._currentTab = nil
            AnchorScrollBeside(miniSidebar.frame)
            BuildPage(descriptor, nil, itemKey, item)
            return
        end

        local strip = EnsureTabStrip()
        strip.frame:Show()
        strip:SetLeftInset(sidebarInset)
        strip:SetTabs(tabs)
        AnchorScrollBelow(strip.frame)

        local initial = ResolveInitialTab(tabs, target and target.tabId, host._currentTab or host._tabMemory[TabMemoryKey()])
        if initial then
            strip:Select(initial)
        else
            host._currentTab = nil
            BuildPage(descriptor, nil, itemKey, item)
        end
    end

    local function ShowSidebarOuter(descriptor)
        -- Read first, as ApplyTabsForItem clears it
        local target = host._pendingTarget
        local sd = descriptor.sidebar
        local ms = EnsureMiniSidebar(sd)
        local items = ms:SetConfig(sd)
        ms.frame:Show()
        sidebarInset = sd.width or 192
        AnchorMiniSidebar()

        local key, item = ResolveInitialItem(items, target and target.itemKey, host._itemMemory[ItemMemoryKey()], sd.default)
        ms:SetSelected(key)
        -- A targeted item (a new or duplicated row, a search hit) is the one to come back to
        host._itemMemory[ItemMemoryKey()] = key
        host._currentItem, host._currentItemData = key, item
        host._currentTab = host._tabMemory[TabMemoryKey()]
        ApplyTabsForItem(descriptor, key, item)
    end

    local function ShowTabs(descriptor)
        if IsSidebarOuter(descriptor) then
            ShowSidebarOuter(descriptor)
            return
        end

        local strip = EnsureTabStrip()
        strip.frame:Show()
        local tabs = descriptor.tabs or {}
        -- Peek the search target's tab (ShowContent, fired by strip:Select below, clears it)
        local target = host._pendingTarget
        local initial = ResolveInitialTab(tabs, target and target.tabId, host._tabMemory[TabMemoryKey()])
        -- Apply the initial tab's sidebar inset before SetTabs measures the strip,
        -- so the first layout already packs against the narrowed width
        local sd = initial and ResolveSidebar(descriptor, initial) or nil
        strip:SetLeftInset(sd and (sd.width or 192) or 0)
        strip:SetTabs(tabs)
        if initial then
            strip:Select(initial)
        end
    end

    ---Builds and shows the page registered under id
    ---@param id string
    ---@param target? KajiGUIPageTarget
    function host:ShowPage(id, target)
        local descriptor = gui._pages and gui._pages[id]

        -- OnLeave fires only on a page change and onEnter on every show, so both must be idempotent
        local previous = host._descriptor
        local previousId = host.currentId
        if previous and previous ~= descriptor and previous.onLeave then
            Core:SafeCall(previous.onLeave, host.currentId)
        end

        -- The same view again (the window reopening, a page rebuilt after an edit) keeps its place
        local sameView = id == previousId and (not target
            or ((target.itemKey == nil or target.itemKey == host._currentItem) and (target.tabId == nil or target.tabId == host._currentTab)))
        local keepScroll = sameView and scrollFrame:GetVerticalScroll() or 0

        -- Before anything builds, as a page taking the window has the window's full width
        if opts.onTakeWindow then
            local takes = descriptor ~= nil and descriptor.window == true
            local left = takes and previousId and not (previous and previous.window)
                and { id = previousId, itemKey = host._currentItem, tabId = host._currentTab } or nil
            opts.onTakeWindow(takes, left)
        end

        ClearPage()
        host.currentId = id
        host._descriptor = descriptor
        host._pendingTarget = target

        if descriptor and descriptor.onEnter then
            Core:SafeCall(descriptor.onEnter, id)
        end

        -- For hosts following the open page across all pages instead of page by page
        -- Runs after the descriptor's onEnter, also for pages without a descriptor
        if host.onPageChanged then
            Core:SafeCall(host.onPageChanged, id, previousId)
        end

        local mode = descriptor and (descriptor.mode or 'clean')
        if mode == 'tabs' then
            ShowTabs(descriptor)
            RestoreScroll(id, keepScroll)
            return
        end

        if tabStrip then
            tabStrip.frame:Hide()
        end
        if descriptor then
            ShowContent(descriptor, nil)
            RestoreScroll(id, keepScroll)
        else
            host._pendingTarget = nil
            host._currentTab = nil
            if miniSidebar then
                miniSidebar.frame:Hide()
            end
            sidebarInset = 0
            AnchorScrollTop()
            UpdateScrollbar()
        end
    end

    ---A frame across the top of the host over the mini sidebar, strip and scroll region
    ---Stays on every page until replaced and nil removes it. Set it from onPageChanged
    ---@param headerFrame? Frame parented to host.frame
    ---@param height? number
    function host:SetHeader(headerFrame, height)
        if header and header ~= headerFrame then
            header:Hide()
        end
        header = headerFrame
        headerHeight = headerFrame and height or 0
        if header then
            header:Show()
        end
    end

    ---A frame under the scroll region beside the mini sidebar, for actions that stay put
    ---Stays on every page until replaced and nil removes it
    ---@param footerFrame? Frame parented to host.frame
    ---@param height? number
    function host:SetFooter(footerFrame, height)
        if footer and footer ~= footerFrame then
            footer:Hide()
        end
        footer = footerFrame
        footerHeight = footerFrame and height or 0
        scrollFrame:NCSetPoint('BOTTOMRIGHT', frame, 'BOTTOMRIGHT', 0, footerHeight)
        if footer then
            footer:ClearAllPoints()
            footer:NCSetPoint('TOPLEFT', scrollFrame, 'BOTTOMLEFT', 0, 0)
            footer:NCSetPoint('BOTTOMRIGHT', frame, 'BOTTOMRIGHT', 0, 0)
            footer:Show()
        end
    end

    -- Briefly flashes a frame with an accent overlay (search result feedback)
    ---@param widget Frame
    function host:FlashWidget(widget)
        if not widget then return end
        local overlay = widget._kajiFlash
        if not overlay then
            overlay = CreateFrame('Frame', nil, widget)
            overlay:SetAllPoints()
            overlay:SetFrameLevel(widget:GetFrameLevel() + 10)
            overlay.tex = overlay:CreateTexture(nil, 'OVERLAY')
            overlay.tex:SetAllPoints()
            local ag = overlay:CreateAnimationGroup()
            local fade = ag:CreateAnimation('Alpha')
            fade:SetFromAlpha(1)
            fade:SetToAlpha(0)
            fade:SetDuration(1.5)
            fade:SetSmoothing('OUT')
            ag:SetScript('OnFinished', function() overlay:Hide() end)
            overlay._ag = ag
            widget._kajiFlash = overlay
        end
        overlay.tex:SetColorTexture(theme.accent[1], theme.accent[2], theme.accent[3], 0.3)
        overlay:Show()
        overlay:SetAlpha(1)
        overlay._ag:Stop()
        overlay._ag:Play()
    end

    -- Scrolls to the widget whose label matches and flashes it
    ---@param label string
    function host:ScrollToLabel(label)
        if not label or label == '' then return end
        After(0.05, function()
            local owner = FindOwnerByLabel(scrollChild, label)
            if not owner then return end
            local ownerTop, childTop = owner:GetTop(), scrollChild:GetTop()
            if not ownerTop or not childTop then return end
            local maxScroll = max(0, scrollChild:GetHeight() - scrollFrame:GetHeight())
            SetScroll(max(0, min(childTop - ownerTop - 50, maxScroll)))
            host:FlashWidget(owner)
        end)
    end

    return host
end

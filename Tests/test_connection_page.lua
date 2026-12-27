local Runner = require("runner")
local test, check, equal = Runner.test, Runner.check, Runner.equal
local Page = require("Game.ConnectionPage")
local Assets = require("Utils.Assets")
local MenuButton = require("Utils.MenuButton")

local function str(value) return { ToString = function() return value end } end

local addresses = 0
---A live widget that records its focus, state and navigation
local function widget(class, fields)
    addresses = addresses + 1
    local self = fields or {}
    local address = addresses
    self.nav = {}
    self.IsValid = function() return true end
    self.GetAddress = function() return address end
    self.GetClass = function() return { GetFName = function() return str(class) end } end
    self.SetIsEnabled = function(w, value) w.enabled = value end
    self.SetNavigationRuleExplicit = function(w, direction, to) w.nav[direction] = to end
    self.SetNavigationRuleBase = function(w, direction, rule) w.nav[direction] = rule end
    self.SetFocus = function(w) w.focused = (w.focused or 0) + 1 end
    return self
end

---Runs fn with a main menu holding the page, its delayed calls queued in `later`
local function with_page(host, fn)
    local menu = widget("WBP_MM_MainMenu_C", { shown = {}, returned = 0 })
    local function title_button(class, hides, opacity)
        return widget(class, { HideBackgroundWhenNotFocused = hides, ContentNegativeRetainer = {},
            Background = { opacity = opacity, GetRenderOpacity = function(b) return b.opacity end,
                SetRenderOpacity = function(b, value) b.opacity = value end } })
    end
    local settings, ours = title_button("WBP_BaseButton_C", true, 0), title_button("WBP_MainMenuArchipelago_C", false, 1)
    menu.ours = ours
    menu.TitleScreen = widget("WBP_MM_TitleScreen_C", { SettingsButton = settings, ButtonsBox = {
        GetChildrenCount = function() return 2 end, GetChildAt = function(_, i) return i == 0 and settings or ours end } })
    menu.SetActiveWidgetInSwitcher = function(m, w) m.active = w; table.insert(m.shown, w) end
    menu.BackToTitle = function(m) m.returned = m.returned + 1; m.active = m.TitleScreen end
    menu.active = menu.TitleScreen
    menu.MainMenuSwitcher = widget("CommonAnimatedSwitcher", {
        GetActiveWidget = function() return menu.active end, GetOuter = function() return menu end })

    local box = widget("VerticalBox", { children = {} })
    box.AddChild = function(b, w) table.insert(b.children, w); return nil end
    local page = widget("WBP_AP_ConnectionSettings_C", {
        GetParent = function() return menu.MainMenuSwitcher end,
        IsActivated = function(p) return p.active == true end,
        HasFocusedDescendants = function(p) return p.has_focus == true end,
        Button_Connect = widget("Button", { GetParent = function() return box end }),
        CB_DeathLink = widget("CheckBox", { on = false,
            IsChecked = function(c) return c.on end, SetIsChecked = function(c, value) c.on = value end }),
    })
    for name, text in pairs({ EditableTB_Host = host, EditableTB_Slot = "Mal", EditableTB_password = "" }) do
        page[name] = widget("EditableTextBox", { GetText = function() return str(text) end,
            SetIsReadOnly = function(f, value) f.locked = value end,
            HasFocusedDescendants = function(f) return f.has_focus == true end })
    end
    page["BndEvt__WBP_AP_Settings_Button_360_K2Node_ComponentBoundEvent_0_OnButtonClickedEvent__DelegateSignature"] =
        function(p) p.connects = (p.connects or 0) + 1 end

    local saved = { ExecuteWithDelay, RegisterHook, MenuButton.New, MenuButton.SetLabel, MenuButton.ReadSlot,
        Assets.Library, RegisterKeyBind, Key, ExecuteInGameThread, os.clock }
    local later, click = {}, nil
    -- The keyboard, and which input the game says is used
    local keys, input = {}, { type = 0, now = 100 }
    Key = { UP_ARROW = "up", DOWN_ARROW = "down", TAB = "tab" }
    RegisterKeyBind = function(key, f) keys[key] = f end
    os.clock = function() return input.now end
    ExecuteInGameThread = function(f) f() end
    local subsystem = widget("CommonInputSubsystem", { GetCurrentInputType = function() return input.type end })
    Assets.Library = function()
        return { GetLocalPlayerSubSystemFromPlayerController = function() return subsystem end }
    end
    page.GetOwningPlayer = function() return {} end
    ExecuteWithDelay = function(_, f) table.insert(later, f) end
    RegisterHook = function(_, f) click = function(w) f({ get = function() return w end }) end end
    MenuButton.New = function(_, label) return widget("WBP_BaseButton_C", { label = label }) end
    MenuButton.SetLabel = function(w, label) w.label = label end
    MenuButton.ReadSlot = function() return {} end
    Page.page, Page.buttons, Page.watching, Page.hooked, Page.gamepad, Page.controls, Page.settled, Page.leftAt =
        nil, {}, false, false, false, {}, nil, 0
    local ok, err = pcall(function()
        Page:Build(page)
        fn(page, menu, box, function(w) click(w) end, function()
            local due = later; later = {}
            for _, f in ipairs(due) do f() end
            return #due
        end, keys, input)
    end)
    ExecuteWithDelay, RegisterHook, MenuButton.New, MenuButton.SetLabel, MenuButton.ReadSlot,
        Assets.Library, RegisterKeyBind, Key, ExecuteInGameThread, os.clock = table.unpack(saved, 1, 10)
    Page.page, Page.buttons, Page.watching, Page.hooked, Page.gamepad, Page.controls, Page.settled, Page.leftAt =
        nil, {}, false, false, false, {}, nil, 0
    if not ok then error(err, 0) end
end

local EDITABLE = { button = "Connect", editable = true }
local CONNECTED = { button = "Disconnect", editable = false }

test("the page gets its buttons once", function()
    with_page("host", function(page, _, box)
        Page:Build(page)
        equal(#box.children, 3)
        equal(box.children[1].label, "Death Link: Off")
        equal(box.children[2].label, "Connect")
        equal(box.children[3].label, "Back")
    end)
end)

test("the main menu's Archipelago button opens the page as the game opens its own", function()
    with_page("host", function(page, menu, _, click, tick)
        click(widget("WBP_MainMenuArchipelago_C"))
        equal(menu.shown[1], page)
        Page:Apply(EDITABLE)
        tick()
        equal(Page.buttons.connect.focused, nil, "focused before the game activated the page")
        page.active = true
        tick()
        equal(Page.buttons.connect.focused, 1, "a controller has nowhere to start")
        page.has_focus = true
        tick()
        equal(Page.buttons.connect.focused, 1, "the focus was taken from where the player put it")
    end)
end)

test("without a server yet, the server field comes first", function()
    with_page("", function(page, _, _, click, tick)
        Page:Apply(EDITABLE)
        click(widget("WBP_MainMenuArchipelago_C"))
        page.active = true
        tick()
        equal(page.EditableTB_Host.focused, 1)
    end)
end)

test("up and down go through what can be used, and around", function()
    with_page("host", function(page)
        Page.gamepad = true
        Page:Apply(EDITABLE)
        local b = Page.buttons
        equal(page.EditableTB_Host.nav[3], page.EditableTB_Slot)
        equal(page.EditableTB_password.nav[3], b.deathlink)
        equal(b.deathlink.nav[3], b.connect)
        equal(b.back.nav[3], page.EditableTB_Host)
        equal(page.EditableTB_Host.nav[2], b.back)
        equal(page.EditableTB_Host.nav[0], 3, "left loses the focus")
        equal(b.connect.nav[1], 3, "right loses the focus")

        Page:Apply(CONNECTED)
        equal(b.connect.label, "Disconnect")
        equal(page.EditableTB_Host.enabled, false)
        equal(b.deathlink.enabled, false)
        equal(b.connect.nav[2], b.back, "up goes to a field that is off")
        equal(b.back.nav[3], b.connect, "down goes to a field that is off")
    end)
end)

test("the buttons work, and other buttons of the game are left alone", function()
    with_page("host", function(page, menu, _, click, tick)
        click(widget("WBP_BaseButton_C"))
        equal(#menu.shown, 0)
        click(Page.buttons.connect)
        equal(page.connects, 1)
        click(Page.buttons.deathlink)
        equal(page.CB_DeathLink.on, true)
        equal(Page.buttons.deathlink.label, "Death Link: On")
        click(widget("WBP_MainMenuArchipelago_C"))
        click(Page.buttons.back)
        equal(menu.returned, 1)
        tick()
        equal(tick(), 0, "still watching after the page closed")
    end)
end)

test("leaving with Escape or B gives the title screen its focus back, once", function()
    with_page("host", function(_, menu, _, click, tick)
        click(widget("WBP_MainMenuArchipelago_C"))
        tick()
        equal(menu.returned, 0)
        menu.active = menu.TitleScreen -- what the Blueprint's key does
        tick()
        tick()
        equal(menu.returned, 1)
    end)
end)

test("a field takes text only once the focus has settled in it", function()
    with_page("host", function(page, _, _, click, tick)
        equal(page.EditableTB_password.locked, true)
        click(widget("WBP_MainMenuArchipelago_C"))
        page.active, page.has_focus = true, true
        page.EditableTB_password.has_focus = true -- W was pressed on Death Link: its letter comes now
        equal(page.EditableTB_password.locked, true, "the W is typed into the password")
        tick()
        equal(page.EditableTB_password.locked, false)
        equal(page.EditableTB_password.focused, 1, "no text cursor after the first click")
        tick()
        equal(page.EditableTB_password.focused, 1, "the focus is given again and again")
        equal(page.EditableTB_Slot.locked, true)
        page.EditableTB_password.has_focus = false
        tick()
        equal(page.EditableTB_password.locked, true)
    end)
end)

test("the title screen's Archipelago button is framed only while selected, as the others", function()
    with_page("host", function(_, menu)
        equal(menu.ours.HideBackgroundWhenNotFocused, true)
        equal(menu.ours.Background.opacity, 0)
    end)
end)

test("the keyboard types in a field: only the arrows, Tab and a controller move out of it", function()
    with_page("host", function(page, _, _, click, tick, keys, input)
        Page:Apply(EDITABLE)
        click(widget("WBP_MainMenuArchipelago_C"))
        page.active, page.has_focus = true, true
        tick()
        equal(page.EditableTB_Slot.nav[2], 3, "W moves instead of typing")
        equal(page.EditableTB_Slot.nav[3], 3, "S moves instead of typing")
        equal(Page.buttons.deathlink.nav[2], page.EditableTB_password, "the fields can't be reached")

        page.EditableTB_password.has_focus = true
        keys.up()
        equal(page.EditableTB_Slot.focused, nil, "moved twice: the game's own move from Death Link came first")
        tick()
        keys.down()
        equal(Page.buttons.deathlink.focused, 1)
        tick()
        keys.down()
        equal(Page.buttons.deathlink.focused, 1, "one press moved twice")
        input.now = 101
        keys.up()
        equal(page.EditableTB_Slot.focused, 1)
        page.EditableTB_password.has_focus = false
        tick()
        input.now = 102
        keys.tab()
        equal(Page.buttons.deathlink.focused, 1, "moved from a button, which the game does itself")

        input.type = 1
        tick()
        equal(page.EditableTB_Slot.nav[3], page.EditableTB_password, "a controller is stuck in the field")
        input.type = 0
        tick()
        equal(page.EditableTB_Slot.nav[3], 3)
    end)
end)

test("connecting goes back to the main menu, if the page is open", function()
    with_page("host", function(_, menu, _, click, tick)
        Page:OnConnected()
        equal(menu.returned, 0, "the launch's own connection moved the main menu")
        click(widget("WBP_MainMenuArchipelago_C"))
        Page:OnConnected()
        equal(menu.returned, 1)
        tick()
        equal(menu.returned, 1)
    end)
end)

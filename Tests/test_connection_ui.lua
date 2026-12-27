local Runner = require("runner")
local test, check, equal = Runner.test, Runner.check, Runner.equal

local events = {}
local saved_register = RegisterCustomEvent
RegisterCustomEvent = function(name, fn) events[name] = fn end
package.loaded["Game.ConnectionUI"] = nil
local UI = require("Game.ConnectionUI")
local Page = require("Game.ConnectionPage")
RegisterCustomEvent = saved_register or function() end

local function str(value) return { ToString = function() return value end } end

---A live object: fields plus IsValid
local function object(fields)
    fields.IsValid = function() return true end
    return fields
end

---A widget that records what it is given
local function widget(text)
    return object({
        text = text,
        SetText = function(self, value) self.text = value end,
        GetText = function(self) return str(self.text) end,
        SetColorAndOpacity = function(self, value) self.color = value end,
        SetIsEnabled = function(self, value) self.enabled = value end,
        SetVisibility = function(self, value) self.visibility = value end,
    })
end

---Runs fn with a game that has the page and the given saved connection
local function with_menu(data, fn)
    local saved = { ClientBP, FText, ExecuteInGameThread, ArchipelagoSystem, CONSTANTS, UI.status, UI.problem }
    local build, apply, connected = Page.Build, Page.Apply, Page.OnConnected
    local page = object({})
    for _, name in ipairs({ "Text_isConnected", "TextVersion", "EditableTB_Slot",
        "EditableTB_password", "CB_DeathLink" }) do page[name] = widget("") end
    page.EditableTB_Host, page.EditableTB_Port = widget(data.last_host), widget(data.last_port)
    local info = widget("")
    info.CommonTextBlock_33 = widget("")
    local helper = {
        ConnectionInformationRef = info,
        ModActor = object({ Settings = page, SaveAPData = object({
            last_host = str(data.last_host), last_port = str(data.last_port), last_slot = str(data.last_slot),
            last_password = str(""), last_deathlink = data.last_deathlink,
        }) }),
    }
    ClientBP = { GetHelper = function() return helper end, CallHelper = function() end }
    FText = function(value) return value end
    ExecuteInGameThread = function(f) f() end
    CONSTANTS = { VERSION = "1.2.3" }
    Page.Build = function(_, built) page.built = built == page end
    Page.Apply = function(_, look) page.look = look end
    Page.OnConnected = function() page.returns = (page.returns or 0) + 1 end
    local ok, err = pcall(fn, page, info)
    Page.Build, Page.Apply, Page.OnConnected = build, apply, connected
    ClientBP, FText, ExecuteInGameThread, ArchipelagoSystem, CONSTANTS, UI.status, UI.problem = table.unpack(saved, 1, 7)
    if not ok then error(err, 0) end
end

local LAST = { last_host = "archipelago.gg", last_port = "52340", last_slot = "Mal", last_deathlink = true }

test("the server address accepts what the room page shows, and old settings", function()
    equal(UI.Address("archipelago.gg:52340", ""), "archipelago.gg:52340")
    equal(UI.Address(" /connect archipelago.gg:52340 ", ""), "archipelago.gg:52340")
    equal(UI.Address("archipelago.gg", "52340"), "archipelago.gg:52340")
    equal(UI.Address("archipelago.gg:1", "52340"), "archipelago.gg:1", "the port was added twice")
    equal(UI.Address("ws://localhost", "38281"), "ws://localhost:38281")
    equal(UI.Address("", "52340"), "")
end)

test("the last connection is read, unless it isn't complete", function()
    with_menu(LAST, function()
        local settings = UI:Saved()
        equal(settings.address, "archipelago.gg:52340")
        equal(settings.slot, "Mal")
        equal(settings.deathlink, true)
    end)
    with_menu({ last_host = "", last_port = "", last_slot = "" }, function()
        equal(UI:Saved(), nil, "a first launch has nothing to connect to")
    end)
end)

test("the page can be edited only while disconnected, and an attempt can be cancelled", function()
    with_menu(LAST, function(page, info)
        UI:Show("TRYING_TO_CONNECT")
        equal(page.look.button, "Cancel")
        equal(page.look.editable, false)
        equal(info.CommonTextBlock_33.text, "Connecting to Archipelago...")

        UI:Show("CONNECTED")
        equal(page.look.button, "Disconnect")
        equal(info.visibility, 1, "the indicator stayed while connected")

        UI:Show("DISCONNECTED", "Wrong password")
        equal(page.look.button, "Connect")
        equal(page.Text_isConnected.text, "Wrong password")
        equal(page.look.editable, true)
        equal(info.visibility, 3)
        equal(info.CommonTextBlock_33.text, "Archipelago: Wrong password")
    end)
end)

test("the page opens with one address, the version and the current status", function()
    with_menu(LAST, function(page)
        local ready = 0
        ArchipelagoSystem = { OnMenuReady = function() ready = ready + 1 end }
        UI.status = "CONNECTED"
        events.RefreshUIFromLua()
        equal(page.EditableTB_Host.text, "archipelago.gg:52340")
        equal(page.EditableTB_Port.text, "")
        equal(page.TextVersion.text, "1.2.3")
        equal(page.look.button, "Disconnect")
        check(page.built, "the page got no buttons")
        equal(ready, 1)
    end)
end)

test("the button hands over the page's fields", function()
    with_menu(LAST, function()
        local got
        ArchipelagoSystem = { OnConnectPressed = function(_, settings) got = settings end }
        events.ConnectButtonPressed(nil, { get = function() return {
            host_5_57D7FAAE4EE105D7FFBA43836D0EB068 = str("localhost:38281 "),
            port_6_667302EB4A0B1D65E7126FA80C5F37A9 = str(""),
            slot_8_F865C5C946B8CEFF2A3CBC95B903BC9C = str(" Mal "),
            password_9_29E90B5A490FB64EF37D899B7FE35702 = str("a b"),
            death_link_16_BD6444064CB7AF2080DA9F86599CD9A0 = false,
        } end })
        equal(got.address, "localhost:38281")
        equal(got.slot, "Mal")
        equal(got.password, "a b")
        equal(got.deathlink, false)
        check(UI.Missing(got) == nil)
    end)
end)

test("red is kept for problems", function()
    local red = UI.Look("DISCONNECTED", "Wrong password").color
    check(UI.Look("DISCONNECTED").color ~= red and UI.Look("TRYING_TO_CONNECT").color ~= red
        and UI.Look("CONNECTED").color ~= red, "shown without a problem")
end)

test("only a new connection leaves the page", function()
    with_menu(LAST, function(page)
        UI.status = "DISCONNECTED"
        UI:Show("TRYING_TO_CONNECT")
        UI:Show("DISCONNECTED", "Wrong password")
        equal(page.returns, nil, "left without a connection")
        UI:Show("CONNECTED")
        UI:Show("CONNECTED")
        equal(page.returns, 1)
    end)
end)

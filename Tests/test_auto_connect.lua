local Runner = require("runner")
local Assets = require("Utils.Assets")
local test, check, equal = Runner.test, Runner.check, Runner.equal

---Runs fn with a fresh ArchipelagoSystem whose client and saved connection are fakes
---@param saved_settings table|nil What the last connection left
---@param fn fun(system: table, client: table, tick: fun(), shown: table)
local function with_system(saved_settings, fn)
    local client = { wantToConnect = false, connects = 0, disconnects = 0 }
    function client:Connect() self.wantToConnect = true; self.connects = self.connects + 1; self.client = {} end
    function client:Disconnect() self.wantToConnect = false; self.disconnects = self.disconnects + 1; self.client = nil end
    function client:Poll() end
    function client:DrainPendingCalls() end
    local config = { Init = function() end, SetConnection = function(self, address, slot)
        self.address, self.slot = address, slot
    end }
    local stubs = {
        ["Archipelago.Core.Config"] = config,
        ["Archipelago.Core.APClient"] = { New = function() return client end },
        ["Archipelago.Core.EventDispatcher"] = { New = function() return { RegisterHandler = function() end } end },
        ["Archipelago.Inbound.index"] = {},
        ["Archipelago.Outbound.PositionSync"] = { Start = function() end },
    }
    local old, loops, shown, clock = {}, {}, {}, 100
    for name, stub in pairs(stubs) do old[name] = package.loaded[name]; package.loaded[name] = stub end
    local globals = { LoopInGameThreadWithDelay, package.loaded["Archipelago.Init"], os.clock, Archipelago, Storage,
        ConnectionUI, Logger.startSession, Assets.Warm }
    Assets.Warm = function() end
    LoopInGameThreadWithDelay = function(ms, f) loops[ms] = f end
    package.loaded["Archipelago.Init"] = nil
    os.clock = function() return clock end
    Archipelago = {}
    Storage = { Flush = function() end }
    Logger.startSession = function() end
    ConnectionUI = {
        Saved = function() return saved_settings end,
        Missing = function(settings) return settings.address == "" and "no address" or nil end,
        Show = function(_, status, problem) table.insert(shown, { status, problem }) end,
    }
    local ok, err = pcall(function()
        local system = require("Archipelago.Init")
        fn(system, client, function(seconds) clock = clock + (seconds or 0); loops[250]() end, shown, config)
    end)
    LoopInGameThreadWithDelay, package.loaded["Archipelago.Init"], os.clock, Archipelago, Storage, ConnectionUI,
        Logger.startSession, Assets.Warm = table.unpack(globals, 1, 8)
    for name in pairs(stubs) do package.loaded[name] = old[name] end
    if not ok then error(err, 0) end
end

local LAST = { address = "archipelago.gg:52340", slot = "Mal", password = "", deathlink = true }

test("launching connects to the last server, once the main menu is up", function()
    with_system(LAST, function(system, client, tick, _, config)
        tick(60)
        equal(client.connects, 0, "connected before the main menu")
        system:OnMenuReady()
        tick(0)
        equal(client.connects, 0, "didn't leave the menu time to load")
        tick(5)
        equal(client.connects, 1)
        equal(config.address, "archipelago.gg:52340")
        equal(Archipelago.death_link, true)
    end)
end)

test("a first launch doesn't try to connect", function()
    with_system(nil, function(system, client, tick)
        system:OnMenuReady(); tick(5)
        equal(client.connects, 0)
    end)
end)

test("after disconnecting, coming back to the main menu doesn't connect again", function()
    with_system(LAST, function(system, client, tick)
        system:OnMenuReady(); tick(5)
        system:OnConnectPressed(LAST); tick(1)
        equal(client.disconnects, 1)
        system:OnMenuReady(); tick(5); tick(5)
        equal(client.connects, 1, "connected again by itself")
    end)
end)

test("pressing Connect before the automatic connection connects only once", function()
    with_system(LAST, function(system, client, tick)
        system:OnMenuReady()
        system:OnConnectPressed(LAST)
        tick(1); tick(5)
        equal(client.connects, 1)
        equal(client.disconnects, 0)
    end)
end)

test("Connect without an address says so instead of connecting", function()
    with_system(nil, function(system, client, tick, shown)
        system:OnConnectPressed({ address = "", slot = "Mal" }); tick(1)
        equal(client.connects, 0)
        equal(shown[1][2], "no address")
        check(not client.wantToConnect)
    end)
end)

local Runner = require("runner")
local APClient = require("Archipelago.Core.APClient")

local test, check, equal = Runner.test, Runner.check, Runner.equal

---Builds a client without loading lua-apclientpp, recording the UI status and log lines
local function newClient(host)
    local logged = { info = {}, error = {}, binds = {} }
    local client = setmetatable({
        logger = {
            bindSeed = function(_, slot, seed) table.insert(logged.binds, { slot = slot, seed = seed }) end,
            info = function(_, msg) table.insert(logged.info, msg) end,
            error = function(_, msg) table.insert(logged.error, msg) end,
        },
        config = { Get = function(_, key)
            if key == "host" then return host end
            if key == "slot" then return "Slot" end
        end },
        isConnecting = true,
        wantToConnect = true,
    }, { __index = APClient })
    ClientBP = { UpdateConnectionUI = function(_, status) client.status = status end }
    return client, logged
end

test("a TLS failure on a host without a scheme is the ws:// fallback, not an error", function()
    local client, logged = newClient("localhost:38281")

    client:OnSocketError("TLS handshake failed")

    equal(#logged.error, 0, "the fallback was logged as an error")
    equal(#logged.info, 1, "the fallback was not logged")
    equal(client.status, "TRYING_TO_CONNECT", "the UI gave up while the library retries")
    check(client.wantToConnect, "the connection was abandoned")
end)

test("a TLS failure on an explicit wss:// host is an error", function()
    local client, logged = newClient("wss://archipelago.gg:38281")

    client:OnSocketError("TLS handshake failed")

    equal(#logged.error, 1, "a real TLS failure was hidden")
end)

test("a refused connection is an error but the UI keeps trying", function()
    local client, logged = newClient("localhost:38281")

    client:OnSocketError("No connection could be made because the target machine actively refused it.")

    equal(#logged.error, 1, "the refusal was not logged as an error")
    equal(client.status, "TRYING_TO_CONNECT", "the UI gave up while the library retries")
end)

test("errors show disconnected once we no longer want to connect", function()
    local client = newClient("localhost:38281")
    client.isConnecting = false

    client:OnSocketError("TLS handshake failed")

    check(not client.wantToConnect, "still wants to connect")
    equal(client.status, "DISCONNECTED", "the UI still says it is trying")
end)

test("a dropped socket shows trying while the library reconnects", function()
    local client = newClient("localhost:38281")

    client:OnSocketDisconnected()

    equal(client.status, "TRYING_TO_CONNECT", "the UI gave up while the library retries")
end)

test("the ws:// fallback doesn't name the log before the seed is known", function()
    local client, logged = newClient("localhost:38281")
    client:OnSocketError("TLS handshake failed")
    equal(#logged.binds, 0, "the log was named without a seed")
end)

test("a real socket error names the log without a seed", function()
    local client, logged = newClient("localhost:38281")
    client:OnSocketError("No connection could be made because the target machine actively refused it.")
    equal(#logged.binds, 1)
    equal(logged.binds[1].seed, nil)
    equal(logged.binds[1].slot, "Slot")
end)

test("a split location falls back to its old shared name on an older seed", function()
    local known = { ["Old shared name"] = 333306, ["New seed name"] = 333311 }
    local client = setmetatable({
        IsConnected = function() return true end,
        client = { get_location_id = function(_, name) return known[name] end },
    }, { __index = APClient })
    local saved = Data
    Data = { legacy_location_names = { ["Ancient Sanctuary: Entrance - Across bridge"] = "Old shared name" } }

    equal(client:GetLocationId("Ancient Sanctuary: Entrance - Across bridge"), 333306, "the old name was not tried")
    equal(client:GetLocationId("New seed name"), 333311, "a name the seed knows was not used")
    equal(client:GetLocationId("Unknown"), nil, "an unknown name found an id")

    Data = saved
end)

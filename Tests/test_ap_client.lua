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
        wantToConnect = true,
    }, { __index = APClient })
    ConnectionUI = { Show = function(_, status, problem) client.status, client.problem = status, problem end }
    return client, logged
end

test("a TLS failure on a host without a scheme is the ws:// fallback, not an error", function()
    local client, logged = newClient("localhost:38281")

    client:OnSocketError("TLS handshake failed")

    equal(#logged.error, 0, "the fallback was logged as an error")
    equal(#logged.info, 1, "the fallback was not logged")
    equal(client.status, nil, "the UI changed for a step of the connection")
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

test("a server that doesn't answer is named", function()
    local client = newClient("localhost:38281")
    client:OnSocketError("Connection timed out")
    equal(client.problem, "localhost:38281 isn't answering. Still trying...")
end)

test("a refused slot closes the connection, after the poll that brought the refusal", function()
    local client = newClient("localhost:38281")
    local saved, unhooked = Hooks, 0
    Hooks = { Unregister = function() unhooked = unhooked + 1 end }
    local during
    client.client = { poll = function()
        client:OnSlotRefused({ "InvalidSlot" })
        during = client.client
    end }

    client:Poll()

    Hooks = saved
    check(during ~= nil, "the client was dropped from inside its own callback")
    equal(client.client, nil, "the refused connection was kept")
    equal(client.wantToConnect, false, "the next press of Connect would disconnect")
    equal(client.status, "DISCONNECTED")
    equal(client.problem, "This server has no slot with that name")
    equal(unhooked, 1)
end)

test("refusals the mod doesn't know are shown as the server gave them", function()
    equal(APClient.RefusalText({ "InvalidPassword" }), "Wrong password")
    equal(APClient.RefusalText({ "Banned" }), "Refused by the server: Banned")
    equal(APClient.RefusalText({}), "Refused by the server")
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

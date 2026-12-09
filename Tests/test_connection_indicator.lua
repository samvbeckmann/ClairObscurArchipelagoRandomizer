local Runner = require("runner")

local test, check, equal = Runner.test, Runner.check, Runner.equal

RegisterCustomEvent = RegisterCustomEvent or function() end
local ClientBP = require("Game.ClientBP")

test("the indicator is hidden while connected", function()
    check(not ClientBP.ConnectionIndicator("CONNECTED").visible, "shown while connected")
end)

test("the indicator says it is connecting while the client retries", function()
    local look = ClientBP.ConnectionIndicator("TRYING_TO_CONNECT")

    check(look.visible, "hidden while connecting")
    equal(look.text, "Connecting to Archipelago...", "wrong text while connecting")
    check(look.color ~= nil, "no color while connecting")
end)

test("the indicator keeps the helper's disconnected text", function()
    local look = ClientBP.ConnectionIndicator("DISCONNECTED")

    check(look.visible, "hidden while disconnected")
    equal(look.text, nil, "the disconnected text was replaced")
end)

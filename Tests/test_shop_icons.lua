local Runner = require("runner")
local ClientBP = require("Game.ClientBP")

local test, equal = Runner.test, Runner.equal

test("icon key keeps the four keys IconAP has", function()
    equal(ClientBP.IconKey(0), 0)
    equal(ClientBP.IconKey(1), 1)
    equal(ClientBP.IconKey(2), 2)
    equal(ClientBP.IconKey(4), 4)
end)

test("icon key folds combined flags onto one IconAP has", function()
    -- 3 (progression + useful) crashed the game when a shop row showed it
    equal(ClientBP.IconKey(3), 1)
    equal(ClientBP.IconKey(5), 1)
    equal(ClientBP.IconKey(6), 2)
    equal(ClientBP.IconKey(7), 1)
    -- Server-side bits (skip balancing 8, deprioritized 16) if they ever come through
    equal(ClientBP.IconKey(9), 1)
    equal(ClientBP.IconKey(25), 1)
    equal(ClientBP.IconKey(16), 0)
end)

test("icon key without flags is filler", function()
    equal(ClientBP.IconKey(nil), 0)
    equal(ClientBP.IconKey("1"), 0)
end)

test("the AP icon is only ever looked up with a key IconAP has", function()
    local asked = {}
    local map = { [0] = "filler", [1] = "progression", [2] = "useful", [4] = "trap" }
    local helper = {
        IconAP = {
            Find = function(_, key)
                table.insert(asked, key)
                -- The real map crashes on a missing key; fail the test loudly instead
                assert(map[key] ~= nil, "IconAP has no key " .. tostring(key))
                return { get = function() return map[key] end }
            end,
        },
    }
    local bp = setmetatable({ GetHelper = function() return helper end }, { __index = ClientBP })

    for flags = 0, 7 do
        bp:GetAPIcon(flags)
    end
    equal(bp:GetAPIcon(3), "progression")
    equal(bp:GetAPIcon(6), "useful")
    equal(#asked, 10)
end)

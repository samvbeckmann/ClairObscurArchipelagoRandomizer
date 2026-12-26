local Runner = require("runner")
local AbilityPopups = require("Game.AbilityPopups")

local test, equal = Runner.test, Runner.equal

local function container(address)
    local c = { emptied = 0 }
    c.IsValid = function() return true end
    c.GetAddress = function() return address end
    c.WorldMapCapacitiesData = { Empty = function() c.emptied = c.emptied + 1 end }
    -- Only the ability table may be touched
    c.ItemUnlockData = { Empty = function() error("emptied the item popups") end }
    c.ObjectiveUnlockData = { Empty = function() error("emptied the quest popups") end }
    return c
end

test("ability popups are emptied once per notification widget", function()
    local old, GI = ClientBP, {}
    AbilityPopups.address, AbilityPopups.warned = nil, nil
    ClientBP = { GetGameInstance = function() return GI end }
    local ok, err = pcall(function()
        AbilityPopups:Disable() -- no widget yet
        local first, second = container(1), container(2)
        GI.WBP_FullScreenNotificationContainer = first
        AbilityPopups:Disable()
        AbilityPopups:Disable()
        equal(first.emptied, 1)
        GI.WBP_FullScreenNotificationContainer = second
        AbilityPopups:Disable()
        equal(second.emptied, 1, "a rebuilt widget kept its popups")
        equal(AbilityPopups.warned, nil, "reported a failure")
    end)
    ClientBP, AbilityPopups.address = old, nil
    if not ok then error(err, 0) end
end)

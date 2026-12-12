local Runner = require("runner")
local LocationManager = require("Archipelago.Outbound.LocationManager")

local test, check, equal = Runner.test, Runner.check, Runner.equal

test("scouts only ask about locations the seed has", function()
    local kept, dropped = LocationManager.InSeed({ 1, 2, 3, 4 }, { 2, 4, 9 })
    equal(#kept, 2)
    equal(kept[1], 2)
    equal(kept[2], 4)
    equal(dropped, 2)
end)

test("without the seed's list, every id is scouted", function()
    local kept, dropped = LocationManager.InSeed({ 1, 2 }, nil)
    equal(#kept, 2)
    equal(dropped, 0)
    kept = LocationManager.InSeed({ 1, 2 }, {})
    equal(#kept, 2)
end)

local Runner = require("runner")
local Data = require("Data")

local test, check, equal = Runner.test, Runner.check, Runner.equal

test("the chest in the boxes at Lumiere's entrance resolves to its location", function()
    local locations = JSON.read_file("data/locations.json")
    local entry = Data:FindEntry(locations, "Chest_Lumiere_45")
    check(entry ~= nil and entry.name ~= nil, "Chest_Lumiere_45 not found")
    equal(entry.name, "Lumiere (Act 3): Entrance - In boxes", "wrong location")
end)

test("names without an alias are looked up as they are", function()
    equal(Data.ResolveAlias("Chest_Lumiere_4"), "Chest_Lumiere_4", "a plain name was changed")
end)

test("every alias points at a location in the data", function()
    local names = {}
    for _, location in ipairs(JSON.read_file("data/locations.json")) do names[location.internal_name] = true end
    for game_name, data_name in pairs(Data.INTERNAL_NAME_ALIASES) do
        check(names[data_name], game_name .. " -> " .. data_name .. " is not in the data")
        check(not names[game_name], game_name .. " is already in the data")
    end
end)

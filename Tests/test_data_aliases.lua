local Runner = require("runner")
local Data = require("Data")

local test, check, equal = Runner.test, Runner.check, Runner.equal

test("both chests in the boxes at Lumiere's entrance have their own check", function()
    local locations = JSON.read_file("data/locations.json")
    local first = Data:FindEntry(locations, "Chest_Lumiere_4")
    local second = Data:FindEntry(locations, "Chest_Lumiere_45")
    equal(first and first.name, "Lumiere (Act 3): Entrance - In boxes")
    equal(second and second.name, "Lumiere (Act 3): Entrance - In boxes 2")
    -- Older seeds only know the first: the second sends it, as before
    equal(second.legacy_name, "Lumiere (Act 3): Entrance - In boxes")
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

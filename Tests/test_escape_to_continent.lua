local Runner = require("runner")
local Options = require("Archipelago.Options")
local Escape = require("Game.EscapeToContinent")

local test, check, equal = Runner.test, Runner.check, Runner.equal

test("the button shows anywhere but battle and the world map", function()
    check(Escape.Visible({ in_battle = false, level = "Level_Lumiere_Main_V2" }), "hidden in an area")
    check(not Escape.Visible({ in_battle = true, level = "Level_Lumiere_Main_V2" }), "shown in battle")
    check(not Escape.Visible({ in_battle = false, level = Escape.WORLD_MAP }), "shown on the world map")
    check(not Escape.Visible({ in_battle = false, level = nil }), "shown with no level")
end)

test("the spawn point is the current level's spot on the world map", function()
    local rows = {
        { level = "Level_Lumiere_Main_V2", spawn = "None" },
        { level = "Level_GoblusLair_Main", spawn = "Level.SpawnPoint.WorldMap.GobluExit" },
        { level = "Level_Lumiere_Main_V2", spawn = "Level.SpawnPoint.WorldMap.LumiereExit" },
    }
    equal(Escape.SpawnFor(rows, "Level_GoblusLair_Main"), "Level.SpawnPoint.WorldMap.GobluExit", "wrong spawn")
    equal(Escape.SpawnFor(rows, "Level_Lumiere_Main_V2"), "Level.SpawnPoint.WorldMap.LumiereExit",
          "a row without a spawn point was used")
    equal(Escape.SpawnFor(rows, "Level_Unknown"), nil, "a spawn point for an unknown level")
end)

test("the Endless Tower warp option is gone", function()
    Options:Load({ endless_tower_warp = 1 })
    equal(Options.values.endless_tower_warp, nil, "the old option is still read")
end)

local Runner = require("runner")
local Options = require("Archipelago.Options")
local Escape = require("Game.EscapeToContinent")

local test, check, equal = Runner.test, Runner.check, Runner.equal

test("the button shows anywhere but battle and the world map", function()
    check(Escape.Visible({ in_battle = false, level = "Level_Lumiere_Main_V2", left_start = true }), "hidden in an area")
    check(not Escape.Visible({ in_battle = true, level = "Level_Lumiere_Main_V2", left_start = true }), "shown in battle")
    check(Escape.Visible({ in_battle = false, level = Escape.WORLD_MAP, left_start = true }), "hidden on the world map")
    check(not Escape.Visible({ in_battle = false, level = nil, left_start = true }), "shown with no level")
end)

test("the button stays hidden until the run leaves Spring Meadows", function()
    check(not Escape.Visible({ in_battle = false, level = "Level_SpringMeadows_Main_V2", left_start = false }),
          "shown before leaving Spring Meadows")
    check(Escape.Visible({ in_battle = false, level = "Level_SpringMeadows_Main_V2", left_start = true }),
          "hidden in Spring Meadows after leaving it")
end)

test("only levels past the start mark the run as having left", function()
    check(not Escape.LeavesStart("Level_SpringMeadows_Main_V2"), "Spring Meadows counted")
    check(not Escape.LeavesStart("Level_Lumiere_Main_V2"), "the prologue counted")
    check(not Escape.LeavesStart("Level_MainMenu"), "the main menu counted")
    check(not Escape.LeavesStart(nil) and not Escape.LeavesStart(""), "no level counted")
    check(Escape.LeavesStart(Escape.WORLD_MAP), "the world map not counted")
    check(Escape.LeavesStart("Level_OldLumiere_Main"), "another area not counted")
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

test("on the world map it goes back to the last area's spot", function()
    equal(Escape.TargetLevel("Level_GoblusLair_Main", "Level_Lumiere_Main_V2"), "Level_GoblusLair_Main", "an area uses its own spot")
    equal(Escape.TargetLevel(Escape.WORLD_MAP, "Level_GoblusLair_Main"), "Level_GoblusLair_Main", "world map ignores the last area")
    equal(Escape.TargetLevel(Escape.WORLD_MAP, ""), nil, "a target with no last area")
end)

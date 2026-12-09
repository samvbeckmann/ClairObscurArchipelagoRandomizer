local Runner = require("runner")
local Options = require("Archipelago.Options")
local Warp = require("Game.EndlessTowerWarp")

local test, check, equal = Runner.test, Runner.check, Runner.equal

test("the warp option is off unless the slot data turns it on", function()
    Options:Load({})
    equal(Options.values.endless_tower_warp, false, "warp should default to off")
    Options:Load({ endless_tower_warp = 1 })
    equal(Options.values.endless_tower_warp, true, "warp was not read from the slot data")
end)

test("the button goes to the tower outside it and back from inside, never in battle", function()
    equal(Warp.Mode({ enabled = true, in_battle = false, in_tower = false }), "go", "outside the tower")
    equal(Warp.Mode({ enabled = true, in_battle = false, in_tower = true }), "back", "inside the tower")
    equal(Warp.Mode({ enabled = false, in_battle = false, in_tower = false }), nil, "option off")
    equal(Warp.Mode({ enabled = true, in_battle = true, in_tower = true }), nil, "in battle")
end)

test("the return point is the first known place outside the tower", function()
    local level, tag = Warp.ReturnPoint({
        { level = "Level_Lumiere", tag = "Flag.Lumiere" },
        { level = "Level_WorldMap", tag = "Flag.Map" },
    })
    equal(level, "Level_Lumiere", "first candidate level")
    equal(tag, "Flag.Lumiere", "first candidate spawn")
end)

test("unknown places and the tower itself are skipped", function()
    local level = Warp.ReturnPoint({
        { level = "None", tag = "None" },
        { level = "CleasTower_GroundFloorEntrance", tag = "Flag.Tower" },
        { level = "Level_SpringMeadows_Main_V2", tag = "Level.SpawnPoint.Generic.Dynamic" },
        { level = "Level_WorldMap", tag = "Flag.Map" },
    })
    equal(level, "Level_WorldMap", "skipped None, the tower and a saved-position spawn")
end)

test("with nowhere known, the return point is the start of the game", function()
    local level, tag = Warp.ReturnPoint({ { level = nil, tag = nil }, { level = "None", tag = "None" } })
    equal(level, Warp.START_POINT.level, "start level")
    equal(tag, Warp.START_POINT.tag, "start spawn")
end)

test("only the tower portal teaches the spawn point", function()
    Warp.spawnTag = nil
    local function portal(tag)
        return { DestinationSpawnPointTag = { TagName = { ToString = function() return tag end } } }
    end
    Warp:LearnPortal("SideLevel_Lumiere", portal("Level.SpawnPoint.Lumiere.Entry"))
    equal(Warp.spawnTag, nil, "another portal was learned")
    Warp:LearnPortal(Warp.LEVEL_DESTINATION, portal("Level.SpawnPoint.Tower.Entry"))
    equal(Warp.spawnTag, "Level.SpawnPoint.Tower.Entry", "tower portal was not learned")
end)

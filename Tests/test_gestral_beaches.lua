local Runner = require("runner")
local GestralBeaches = require("Game.GestralBeaches")

local test, check, equal = Runner.test, Runner.check, Runner.equal

local DONE = GestralBeaches.COMPLETED

---A status reader from { ["Quest/Objective"] = status }
local function statuses(map)
    return function(quest, objective) return map[quest .. "/" .. objective] end
end

test("every beach objective is recognised, other objectives are not", function()
    for _, objective in ipairs({ "BeatEasyMode", "GoldMedal", "ReachTheFinalGestral" }) do
        check(GestralBeaches.IsBeachObjective(objective), objective .. " not recognised")
    end
    check(not GestralBeaches.IsBeachObjective("FindLostGestral_1"), "a lost gestral counted as a beach")
end)

test("there are nine beach rewards, each with its own location", function()
    local seen, count = {}, 0
    for _, c in ipairs(GestralBeaches.CHECKS) do
        check(not seen[c.location], "duplicate location " .. c.location)
        seen[c.location] = true
        count = count + 1
    end
    for _, location in pairs(GestralBeaches.PRIZE_CHECKS) do
        check(not seen[location], "duplicate location " .. location)
        seen[location] = true
        count = count + 1
    end
    equal(count, 9, "wrong number of beach rewards")
end)

test("Only Up and Climb Wall are sent by their swimsuit", function()
    equal(GestralBeaches.PrizeCheck("SkinMonoco_Bikini", {}), "GestralBeach_OnlyUp", "Only Up not sent")
    equal(GestralBeaches.PrizeCheck("SkinMaelle_Bikini", {}), "GestralBeach_ClimbWall", "Climb Wall not sent")
    equal(GestralBeaches.PrizeCheck("SkinMaelle_Bikini", { GestralBeach_ClimbWall = true }), nil, "sent twice")
    equal(GestralBeaches.PrizeCheck("SkinLune_BikiniB", {}), nil, "an objective beach sent by its prize")
end)

test("a journal on a beach is never taken back", function()
    check(not GestralBeaches.IsVanillaReward("Level_GestralBeach_Day", 2, "Journal"), "journal taken")
    check(GestralBeaches.IsVanillaReward("Level_GestralBeach_Day", 2, "Outfit"), "prize kept")
end)

test("only completed rewards that were not sent yet are sent", function()
    local read = statuses({
        ["Gestralbeach_GestralRace/BronzeMedal"] = DONE,
        ["Gestralbeach_GestralRace/SilverMedal"] = DONE,
        ["Gestralbeach_GestralRace/GoldMedal"] = 1,
    })
    local sent = GestralBeaches.Completed(read, { GestralBeach_GestralRace_Bronze = true })
    equal(table.concat(sent, ","), "GestralBeach_GestralRace_Silver", "wrong rewards sent")
end)

test("the game's beach prizes are taken back only on a beach with the rewards shuffled", function()
    check(GestralBeaches.IsVanillaReward("Level_GestralBeach_Day", 2), "included: prize kept")
    check(GestralBeaches.IsVanillaReward("Level_GestralBeach_Day", 1), "filler: prize kept")
    check(not GestralBeaches.IsVanillaReward("Level_GestralBeach_Day", 0), "excluded: prize taken")
    check(not GestralBeaches.IsVanillaReward("Level_WorldMap_Main_V2", 2), "taken off the beach")
end)

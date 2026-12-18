local Runner = require("runner")
local PickupLooks = require("Game.PickupLooks")

local test, check, equal = Runner.test, Runner.check, Runner.equal

test("pickup tiers come from AP item flags", function()
    equal(PickupLooks.Tier(0), "filler", "0 is filler")
    equal(PickupLooks.Tier(1), "progression", "1 is progression")
    equal(PickupLooks.Tier(2), "useful", "2 is useful")
    equal(PickupLooks.Tier(3), "progression", "progression + useful is progression")
    equal(PickupLooks.Tier(4), "trap", "4 is a trap")
    equal(PickupLooks.Tier(5), "progression", "a progression trap is progression")
    equal(PickupLooks.Tier(nil), nil, "unknown flags have no tier")
end)

test("only unchecked chest locations are scouted, once each", function()
    local ids = { ["A: chest"] = 10, ["A: boss"] = 11, ["A: checked chest"] = 12, ["A: dup"] = 13 }
    local locations = {
        { type = "Chest", name = "A: chest" },
        { type = "Boss", name = "A: boss" },
        { type = "Chest", name = "A: checked chest" },
        { type = "Chest", name = "A: dup" },
        { type = "Chest", name = "A: dup" },
        { type = "Chest", name = "A: not in this seed" },
    }
    local result = PickupLooks.PickupLocationIds(locations, function(n) return ids[n] end, { 10, 11, 13 })
    table.sort(result)
    equal(table.concat(result, ","), "10,13", "wrong locations scouted")
end)

test("unchecked dive pickups are scouted with the chests", function()
    local ids = { ["Chest"] = 1, ["Dive"] = 2, ["Boss"] = 3 }
    local locations = { { type = "Chest", name = "Chest" }, { type = "Dive", name = "Dive" }, { type = "Boss", name = "Boss" } }
    local result = PickupLooks.PickupLocationIds(locations, function(n) return ids[n] end, { 1, 2, 3 })
    table.sort(result)
    equal(table.concat(result, ","), "1,2", "dives were not scouted with the chests")
end)

test("a dive pickup is matched to the dive nearest to it", function()
    local dives = {
        A = { X = 0, Y = 0, NAME_AP = "Dive A" },
        B = { X = 10000, Y = 5000, NAME_AP = "Dive B" },
    }
    equal(PickupLooks.NearestDive({ X = 9000, Y = 4000, Z = -300 }, dives), "Dive B", "wrong dive picked")
    equal(PickupLooks.NearestDive({ X = 100, Y = -50 }, dives), "Dive A", "wrong dive picked")
    equal(PickupLooks.NearestDive({ X = 0, Y = 0 }, {}), nil, "a dive was picked with none to pick from")
end)

test("scout replies for pickups are taken, others are left for the merchants", function()
    PickupLooks.scouting, PickupLooks.flags = { [10] = true }, {}
    check(PickupLooks:TakeScout({ location = 10, flags = 1 }), "a pickup reply was not taken")
    equal(PickupLooks.flags[10], 1, "the pickup's flags were not kept")
    check(not PickupLooks:TakeScout({ location = 99, flags = 2 }), "a merchant reply was taken")
    PickupLooks.scouting, PickupLooks.flags, PickupLooks.pendingRefresh = {}, {}, nil
end)

test("a pickup's look follows its tier, and a tier without a look keeps the green", function()
    local originalLooks, originalId = PickupLooks.TIER_LOOKS, PickupLooks.LocationId
    PickupLooks.TIER_LOOKS = { progression = "Weapon" }
    PickupLooks.LocationId = function(_, chest) return chest.id end
    PickupLooks.flags = { [1] = 1, [2] = 0 }

    equal(PickupLooks:RowFor({ id = 1 }), "Weapon", "progression did not get its look")
    equal(PickupLooks:RowFor({ id = 2 }), nil, "filler without a look did not keep the green")
    equal(PickupLooks:RowFor({ id = 3 }), nil, "an unscouted pickup did not keep the green")

    PickupLooks.TIER_LOOKS, PickupLooks.LocationId, PickupLooks.flags = originalLooks, originalId, {}
end)

test("every tier's look has a color to show", function()
    for tier, row in pairs(PickupLooks.TIER_LOOKS) do
        check(PickupLooks.ROW_COLORS[row] ~= nil, tier .. " uses " .. row .. ", which has no color")
    end
end)

local Runner = require("runner")
local GearLevels = require("Game.GearLevels")

local test, check, equal = Runner.test, Runner.check, Runner.equal

local NAMES = {
    [1] = "Progressive Weapon Upgrade",
    [2] = "Progressive Pictos Upgrade",
    [3] = "Chroma Pack",
}
local function name_of(id) return NAMES[id] end

local function curve(count, max_level)
    local levels = {}
    for received = 0, count do
        levels[#levels + 1] = 1 + math.ceil(received * (max_level - 1) / count)
    end
    return levels
end

test("gear starts at level 1 and each upgrade climbs the curve", function()
    GearLevels:Load(curve(32, 33))
    equal(GearLevels:Level(GearLevels.WEAPON), 1)
    equal(GearLevels:Level(GearLevels.PICTOS), 1)

    GearLevels:Observe({ { index = 0, item = 1 }, { index = 1, item = 1 }, { index = 2, item = 2 } }, name_of)
    equal(GearLevels:Level(GearLevels.WEAPON), 3)
    equal(GearLevels:Level(GearLevels.PICTOS), 2)
end)

test("the same item index is only counted once", function()
    GearLevels:Load(curve(32, 33))
    local items = { { index = 4, item = 1 }, { index = 5, item = 3 } }
    check(GearLevels:Observe(items, name_of), "a new upgrade was not reported")
    check(not GearLevels:Observe(items, name_of), "a resent item was counted again")
    equal(GearLevels:Count(GearLevels.WEAPON), 1)
    equal(GearLevels:Count(GearLevels.PICTOS), 0)
end)

test("a coarse curve jumps several levels and never passes the max", function()
    GearLevels:Load(curve(4, 33))
    local items = {}
    for index = 0, 9 do items[#items + 1] = { index = index, item = 2 } end
    GearLevels:Observe({ items[1] }, name_of)
    equal(GearLevels:Level(GearLevels.PICTOS), 9)
    GearLevels:Observe(items, name_of)
    equal(GearLevels:Level(GearLevels.PICTOS), 33, "more upgrades than the curve should stay at the max")
end)

test("no curve in the slot data turns the feature off", function()
    GearLevels:Load(nil)
    check(not GearLevels:IsEnabled())
    equal(GearLevels:Level(GearLevels.WEAPON), nil)
end)

test("item classes and types map to the right upgrade", function()
    equal(GearLevels:KindOfClass("BP_ItemInstance_Gear_Weapon_C"), GearLevels.WEAPON)
    equal(GearLevels:KindOfClass("BP_ItemInstance_Gear_Pictos_C"), GearLevels.PICTOS)
    equal(GearLevels:KindOfClass("BP_ItemInstance_Consumable_C"), nil)
    equal(GearLevels:KindOfType("Weapon"), GearLevels.WEAPON)
    equal(GearLevels:KindOfType("Picto"), GearLevels.PICTOS)
    equal(GearLevels:KindOfType("Journal"), nil)
end)

test("the upgrade items in the data match the names GearLevels expects", function()
    local found = 0
    for _, item in ipairs(JSON.read_file("data/items.json")) do
        if item.type == "Gear upgrade" then
            check(GearLevels.UPGRADE_KIND[item.name] ~= nil, item.name .. " is not known to GearLevels")
            found = found + 1
        end
        check(not GearLevels.CATALYSTS[item.internal_name] or item.name:find("Catalyst"),
            item.internal_name .. " is blocked as a catalyst")
    end
    equal(found, 2, "expected both upgrade items in data/items.json")
end)

test("only gear, or items the data does not know, can change gear levels", function()
    local types = { Lanceram = "Weapon", DoubleAP = "Picto", Consumable_LuminaPoint = "Upgrade material", LostGestral = "Other" }
    check(GearLevels:AffectsLevels("Lanceram", types), "a weapon should re-level")
    check(GearLevels:AffectsLevels("DoubleAP", types), "a picto should re-level")
    check(not GearLevels:AffectsLevels("Consumable_LuminaPoint", types), "a consumable should not re-level")
    check(not GearLevels:AffectsLevels("LostGestral", types), "a gestral should not re-level")
    check(GearLevels:AffectsLevels("SomethingNew", types), "an unknown item should re-level to be safe")
end)

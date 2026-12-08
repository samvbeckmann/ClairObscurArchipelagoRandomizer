local Runner = require("runner")
local Cosmetics = require("Game.Cosmetics")

local test, check, equal = Runner.test, Runner.check, Runner.equal

local function ItemsByAPName()
    local by_name = {}
    for _, item in ipairs(JSON.read_file("data/items.json")) do
        by_name[item.name] = item
    end
    return by_name
end

local ITEMS = ItemsByAPName()


test("every cosmetic item points at a game outfit or hairstyle id", function()
    local count = 0
    for _, item in pairs(ITEMS) do
        if item.type == "Outfit" then
            check(item.internal_name:match("^Skin%u%a+_"), item.name .. " -> " .. item.internal_name)
            count = count + 1
        elseif item.type == "Hairstyle" then
            check(item.internal_name:match("^Face%u%a+_"), item.name .. " -> " .. item.internal_name)
            count = count + 1
        end
    end
    check(count > 0, "no cosmetic in data/items.json")
end)

test("only the cosmetics from the slot data are shuffled", function()
    Cosmetics:Load({ "Maelle - Swimsuit Outfit", "Lune - Braid Hairstyle" }, ITEMS)

    equal(Cosmetics:Count(), 2)
    check(Cosmetics:IsShuffled("SkinMaelle_Bikini"))
    check(Cosmetics:IsShuffled("FaceLune_Braid"))
    check(not Cosmetics:IsShuffled("SkinVerso_Simple"), "not in the slot data")
    check(not Cosmetics:IsShuffled("SkinMaelle_Default"), "default looks are never shuffled")
end)

test("unknown or non cosmetic names in the slot data are ignored", function()
    Cosmetics:Load({ "Not an item", "Chroma Pack" }, ITEMS)
    equal(Cosmetics:Count(), 0)
end)

test("no slot data means nothing is shuffled", function()
    Cosmetics:Load(nil, ITEMS)
    equal(Cosmetics:Count(), 0)
    check(not Cosmetics:IsShuffled("SkinMaelle_Bikini"))
end)

test("merchants lose only the shuffled cosmetic rows", function()
    Cosmetics:Load({ "Maelle - Swimsuit Outfit" }, ITEMS)
    local to_remove = Cosmetics:MerchantRowsToRemove({
        { row_name = "Row_1", item = "SkinMaelle_Bikini" },
        { row_name = "Row_2", item = "SkinVerso_Simple" },
        { row_name = "Row_3", item = "Consumable_LuminaPoint" },
    })
    equal(#to_remove, 1)
    equal(to_remove[1], "Row_1")
end)

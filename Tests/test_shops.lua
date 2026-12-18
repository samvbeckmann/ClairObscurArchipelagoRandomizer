local Runner = require("runner")
local Archipelago = require("Scripts.Archipelago")

local test, check, equal = Runner.test, Runner.check, Runner.equal


test("a price missing from the slot data is reported, not crashed on", function()
    Archipelago.shop_data = {
        ["Klaudiso"] = { prices = { 100, 200 }, extra_prices = { 500 } },
    }

    equal(Archipelago:GetShopPrice("Klaudiso", false, 2), 200, "wrong price")
    equal(Archipelago:GetShopPrice("Klaudiso", true, 1), 500, "wrong extra price")
    equal(Archipelago:GetShopPrice("Klaudiso", false, 9), nil, "an out of range index returned something")
    equal(Archipelago:GetShopPrice("Inconnu", false, 1), nil, "an unknown shop returned something")
end)
test("each shop's size comes from its own price list", function()
    local shops = {
        ["Klaudiso"] = { prices = { 100, 200, 300 }, extra_prices = {} },
        ["Blabary"] = { prices = { 100 }, extra_prices = { 500, 600 } },
    }
    local options = { location_per_shop = 4, extra_location_per_shop = 4 }

    equal(Archipelago.ShopSlotCount(shops, options, "Klaudiso", false), 3, "wrong size for Klaudiso")
    equal(Archipelago.ShopSlotCount(shops, options, "Klaudiso", true), 0, "an empty extra list is not 0")
    equal(Archipelago.ShopSlotCount(shops, options, "Blabary", false), 1, "wrong size for Blabary")
    equal(Archipelago.ShopSlotCount(shops, options, "Blabary", true), 2, "wrong extra size for Blabary")
end)

test("a shop missing from the slot data falls back to the options", function()
    local options = { location_per_shop = 4, extra_location_per_shop = 2 }

    equal(Archipelago.ShopSlotCount({}, options, "Inconnu", false), 4, "no fallback to location_per_shop")
    equal(Archipelago.ShopSlotCount(nil, options, "Inconnu", true), 2, "no fallback to extra_location_per_shop")
    equal(Archipelago.ShopSlotCount(nil, {}, "Inconnu", false), 0, "no options should mean no slot")
end)

do
    local ShopHooks = require("Hooks.IndividualHooks.ShopHooks")
    Runner.test("shop hints: normal stock on opening, extra stock only once unlocked", function()
        Runner.check(ShopHooks.ShouldHint(true, false, true, false), "normal stock not hinted")
        Runner.check(not ShopHooks.ShouldHint(true, true, false, false), "locked extra stock hinted")
        Runner.check(ShopHooks.ShouldHint(true, true, true, false), "unlocked extra stock not hinted")
        Runner.check(not ShopHooks.ShouldHint(false, false, true, false), "hinted with the option off")
        Runner.check(not ShopHooks.ShouldHint(true, false, true, true), "hinted twice")
    end)
end

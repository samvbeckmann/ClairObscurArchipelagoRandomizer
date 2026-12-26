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

do
    local ShopHooks = require("Hooks.IndividualHooks.ShopHooks")
    local GLOBALS = { "Data", "Regions", "ClientBP", "Storage", "MerchantLocations", "Archipelago",
                      "Options", "FName", "FText" }

    Runner.test("shop icons stay on their own items after buying some and coming back", function()
        local saved = {}
        for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end
        local ICON = "Item_Icon_95_4D742A7E46F761161F9173969C69F468"
        local function param(value) return { get = function() return value end } end
        local function name(text) return { ToString = function() return text end } end

        local shop = { name = "Klaudiso", region = "R", datatable = "DT_K.DT_K" }
        local scouted, rows = {}, {}
        for i = 1, 5 do scouted["row " .. i] = { classification = "icon " .. i, found = false } end
        local datatable = {
            IsValid = function() return true end,
            GetFName = function() return name("DT_K") end,
            EmptyTable = function() rows = {} end,
            AddRow = function(_, row) table.insert(rows, row) end,
        }
        Data = { shops = { shop } }
        Regions = { DATATABLES_BY_LEVEL_ASSET = { L = { shop.datatable } } }
        ClientBP = { GetLevelName = function() return "L" end, GetAPIcon = function(_, class) return class end }
        local assets = require("Utils.Assets")
        local find = assets.Find
        assets.Find = function() return datatable end
        Storage = { Get = function() return scouted end }
        MerchantLocations = { ITEM = "Item", EXTRA = "Extra", Build = function(_, _, i) return "row " .. i end }
        _G.Archipelago = { GetShopSlotCount = function() return 5 end }
        Options = { IsEnabled = function() return true end }
        FName, FText = name, function(text) return text end

        local state = { rows_by_datatable = {} }
        local talk, fill_row = ShopHooks:ModifyDatatable(state), ShopHooks:ChangeShopRowData(state)
        local merchant = param({ Items = datatable })
        local ok, err = pcall(function()
            local function visit(when)
                talk()
                for _, row in ipairs(rows) do
                    local item = {}
                    fill_row(merchant, param(name("Consumable_LuminaPoint")), param(item))
                    Runner.equal(item[ICON], scouted[row].classification, when .. ", " .. row)
                end
            end
            visit("first visit")
            scouted["row 1"].found, scouted["row 2"].found = true, true
            visit("after buying two")
            Runner.equal(#rows, 3)
            scouted["row 4"].found = true
            talk()  -- a line of dialogue before the shop opens
            visit("after buying another")
        end)
        assets.Find = find
        for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end
        if not ok then error(err, 0) end
    end)
end

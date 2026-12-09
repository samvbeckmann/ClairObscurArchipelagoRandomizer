local Runner = require("runner")
local Characters = require("Game.Characters")
local ItemReceiver = require("Archipelago.Effects.ItemReceiver")

local test, check, equal = Runner.test, Runner.check, Runner.equal

local KNOWN = { Frey = true, Maelle = true, Verso = true }

local function character(id, points, valid)
    return {
        HardcodedNameID = { ToString = function() return id end },
        LuminaMaxPointsFromConsumables = points or 0,
        IsValid = function() return valid ~= false end,
    }
end

test("every known character gets the lumina points, received or not", function()
    local frey, maelle, verso = character("Frey", 3), character("Maelle"), character("Verso", 10)
    local raised = Characters.AddLuminaPointsTo({ frey, maelle, verso }, 5, KNOWN)

    equal(frey.LuminaMaxPointsFromConsumables, 8)
    equal(maelle.LuminaMaxPointsFromConsumables, 5)
    equal(verso.LuminaMaxPointsFromConsumables, 15)
    equal(table.concat(raised, ","), "Frey,Maelle,Verso")
end)

test("unknown and invalid character data is left alone", function()
    local stranger, gone = character("Clea", 2), character("Maelle", 1, false)
    local raised = Characters.AddLuminaPointsTo({ stranger, gone }, 5, KNOWN)

    equal(stranger.LuminaMaxPointsFromConsumables, 2)
    equal(gone.LuminaMaxPointsFromConsumables, 1)
    equal(#raised, 0)
end)

test("a character with two data objects is listed once", function()
    local raised = Characters.AddLuminaPointsTo({ character("Frey"), character("Frey") }, 1, KNOWN)
    equal(#raised, 1)
end)

local LUMINA = { name = "Colour of Lumina", internal_name = "Consumable_LuminaPoint", type = "Upgrade material", quantity = 1 }

local function with_receiver(shared, raised, fn)
    local names = { "Options", "Characters", "Inventory", "Data", "Archipelago", "Cosmetics", "GearLevels" }
    local saved = {}
    for _, k in ipairs(names) do saved[k] = _G[k] end
    local log = { lumina = nil, inventory = nil }
    _G.Options = { values = { shared_lumina = shared } }
    _G.Characters = { AddLuminaPoints = function(_, amount) log.lumina = amount; return raised end }
    _G.Inventory = { AddItem = function(_, name, quantity) log.inventory = { name, quantity }; return true end }
    _G.Data = { items_by_AP_name = { [LUMINA.name] = LUMINA } }
    _G.Archipelago = { consumables = { [LUMINA.name] = { 4, 4 } }, max_level_gear = 33 }
    _G.Cosmetics = { TYPES = {} }
    _G.GearLevels = { KindOfType = function() return nil end }
    local ok, err = pcall(fn, log)
    for _, k in ipairs(names) do _G[k] = saved[k] end
    if not ok then error(err, 0) end
end

test("shared lumina raises the characters and adds nothing to the inventory", function()
    with_receiver(true, { "Frey" }, function(log)
        check(ItemReceiver:ReceiveItem({ name = LUMINA.name }))
        equal(log.lumina, 4)
        equal(log.inventory, nil)
    end)
end)

test("without shared lumina the colour goes to the inventory", function()
    with_receiver(false, { "Frey" }, function(log)
        check(ItemReceiver:ReceiveItem({ name = LUMINA.name }))
        equal(log.lumina, nil)
        equal(log.inventory[1], LUMINA.internal_name)
        equal(log.inventory[2], 4)
    end)
end)

test("shared lumina with no character found keeps the item in the inventory", function()
    with_receiver(true, {}, function(log)
        check(ItemReceiver:ReceiveItem({ name = LUMINA.name }))
        equal(log.lumina, 4)
        equal(log.inventory[2], 4)
    end)
end)

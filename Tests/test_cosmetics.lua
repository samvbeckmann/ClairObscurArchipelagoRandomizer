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
    check(not Cosmetics:IsShuffled("SkinMaelle_Default"), "not in the slot data either")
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


local CHARACTERS = require("Constants.CharacterConstants").ALL

test("default and story looks are cosmetic items too", function()
    for _, name in ipairs({ "Gustave - Expedition Outfit", "Verso - No Armband Outfit",
                            "Maelle - Real Maelle Hairstyle", "Lune - Default Hairstyle" }) do
        check(ITEMS[name] ~= nil and Cosmetics.TYPES[ITEMS[name].type], name)
    end
end)

test("vanilla copies of shuffled cosmetics are taken back, received ones are kept", function()
    Cosmetics:Load({ "Gustave - Expedition Outfit", "Gustave - Default Hairstyle", "Lune - Braid Hairstyle" }, ITEMS)
    Cosmetics.received = {}
    Cosmetics:MarkReceived("FaceGustave_Default")

    local inventory = { SkinGustave_Default = 1, FaceGustave_Default = 2, SkinVerso_Simple = 1 }
    local extras = Cosmetics:ExtrasToRemove(function(name) return inventory[name] or 0 end)

    equal(extras.SkinGustave_Default, 1)
    equal(extras.FaceGustave_Default, 1, "one copy came from Archipelago")
    equal(extras.FaceLune_Braid, nil, "not in the inventory")
    equal(extras.SkinVerso_Simple, nil, "not shuffled")
end)

test("received cosmetics are never taken back", function()
    Cosmetics:Load({ "Lune - Braid Hairstyle" }, ITEMS)
    Cosmetics.received = {}
    Cosmetics:MarkReceived("FaceLune_Braid")
    local extras = Cosmetics:ExtrasToRemove(function() return 1 end)
    equal(next(extras), nil)
end)

test("starting looks map AP names to game ids and internal names", function()
    Cosmetics:LoadStartingLooks({
        Gustave = { outfit = "Gustave - Expedition Outfit", hairstyle = "Gustave - Default Hairstyle" },
        Lune = { outfit = "Lune - Expedition Outfit", hairstyle = "Lune - Braid Hairstyle" },
    }, ITEMS, CHARACTERS)

    equal(Cosmetics.starting_looks.Frey.outfit, "SkinGustave_Default")
    equal(Cosmetics.starting_looks.Frey.hairstyle, "FaceGustave_Default")
    equal(Cosmetics.starting_looks.Lune.hairstyle, "FaceLune_Braid")
    equal(Cosmetics.starting_looks.Maelle, nil, "not in the slot data")
end)

test("a starting look with an unknown or swapped item is skipped", function()
    Cosmetics:LoadStartingLooks({
        Lune = { outfit = "Lune - Braid Hairstyle", hairstyle = "Lune - Braid Hairstyle" },
        Sciel = { outfit = "Not an item", hairstyle = "Sciel - Default Hairstyle" },
    }, ITEMS, CHARACTERS)
    equal(next(Cosmetics.starting_looks), nil)
end)

test("no starting looks in the slot data", function()
    Cosmetics:LoadStartingLooks(nil, ITEMS, CHARACTERS)
    equal(next(Cosmetics.starting_looks), nil)
end)

test("Deluxe Edition cosmetics are recognised by their suffix", function()
    for _, name in ipairs({ "SkinGustave_Gommage", "FaceMonoco_Flowers", "SkinLune_FlowerSuit",
                            "SkinMaelle_Clair", "SkinVerso_Obscur" }) do
        check(Cosmetics:IsDeluxe(name), name)
    end
    for _, name in ipairs({ "SkinGustave_Default", "FaceLune_Braid", "SkinMaelle_Bikini", "Consumable_Obscur" }) do
        check(not Cosmetics:IsDeluxe(name), name)
    end
end)

test("exactly the 24 Deluxe Edition cosmetics are items", function()
    local count = 0
    for _, item in pairs(ITEMS) do
        if Cosmetics.TYPES[item.type] and Cosmetics:IsDeluxe(item.internal_name) then count = count + 1 end
    end
    equal(count, 24)
end)

test("the Deluxe Edition entitlement is found in the applied list", function()
    check(Cosmetics:IsDeluxeEntitlementIn({ "Something", "DeluxeEdition" }))
    check(not Cosmetics:IsDeluxeEntitlementIn({}))
end)

test("starting pieces are the outfits and hairstyles of the starting looks only", function()
    Cosmetics:LoadStartingLooks({
        Gustave = { outfit = "Gustave - Expedition Outfit", hairstyle = "Gustave - Default Hairstyle" },
    }, ITEMS, CHARACTERS)
    check(Cosmetics:IsStartingPiece("SkinGustave_Default"))
    check(Cosmetics:IsStartingPiece("FaceGustave_Default"))
    check(not Cosmetics:IsStartingPiece("SkinLune_Default"))
end)

test("auto-equip: every cosmetic belongs to a party member", function()
    local CHARS = require("Constants.CharacterConstants").ALL
    for _, item in pairs(ITEMS) do
        if Cosmetics.TYPES[item.type] then
            check(Cosmetics:CharacterIdFor(item.internal_name, CHARS) ~= nil, item.internal_name)
        end
    end
    equal(Cosmetics:CharacterIdFor("SkinGustave_Pure", CHARS), "Frey")
end)

test("auto-equip: the last outfit and hairstyle received per character win", function()
    local CHARS = require("Constants.CharacterConstants").ALL
    local by_id = Cosmetics:GroupPending({ "SkinLune_A", "FaceLune_B", "SkinLune_C", "SkinFrey_X", "SkinGustave_D" }, CHARS)
    equal(table.concat(by_id.Lune, ","), "SkinLune_C,FaceLune_B")
    equal(table.concat(by_id.Frey, ","), "SkinGustave_D")
end)

test("auto-equip: waits out battles, retries characters with no data", function()
    local saved = { Battle = Battle, CONSTANTS = CONSTANTS, Dress = Cosmetics.Dress }
    CONSTANTS = { CHARACTERS = { ALL = require("Constants.CharacterConstants").ALL } }
    local in_battle, dressed = true, {}
    Battle = { InBattle = function() return in_battle end }
    Cosmetics.Dress = function(_, by_id)
        for id, pieces in pairs(by_id) do dressed[id] = pieces end
        return { Sciel = by_id.Sciel }
    end
    Cosmetics.pending, Cosmetics.retry_at = {}, nil
    local q = Cosmetics.QUIET_S

    Cosmetics:QueueEquip("SkinLune_A", 0)
    Cosmetics:QueueEquip("FaceSciel_B", 0)
    Cosmetics:Tick(q)
    equal(next(dressed), nil, "dressed during a battle")

    in_battle = false
    Cosmetics:Tick(q + 1)
    equal(dressed.Lune[1], "SkinLune_A")
    equal(table.concat(Cosmetics.pending, ","), "FaceSciel_B", "Sciel's piece not kept for later")

    dressed = {}
    Cosmetics:Tick(q + 2)
    equal(next(dressed), nil, "retried too soon")
    Cosmetics:Tick(q + 1 + Cosmetics.RETRY_S)
    equal(dressed.Sciel[1], "FaceSciel_B")

    Battle, CONSTANTS, Cosmetics.Dress = saved.Battle, saved.CONSTANTS, saved.Dress
    Cosmetics.pending, Cosmetics.retry_at, Cosmetics.last_queued = {}, nil, nil
end)

test("auto-equip: waits until the character can be rebuilt", function()
    local World = require("Utils.World")
    local saved = { Battle = Battle, CONSTANTS = CONSTANTS, Dress = Cosmetics.Dress, Busy = World.CharacterBusy }
    CONSTANTS = { CHARACTERS = { ALL = require("Constants.CharacterConstants").ALL } }
    Battle = { InBattle = function() return false end }
    local busy, calls = true, 0
    World.CharacterBusy = function() return busy end
    Cosmetics.Dress = function() calls = calls + 1; return {} end
    Cosmetics.pending, Cosmetics.retry_at = {}, nil

    Cosmetics:QueueEquip("SkinLune_A", 0)
    Cosmetics:Tick(Cosmetics.QUIET_S)
    equal(calls, 0, "dressed while climbing")
    equal(#Cosmetics.pending, 1, "piece lost")
    busy = false
    Cosmetics:Tick(Cosmetics.QUIET_S + 0.1)
    equal(calls, 1, "not dressed right after the climb")

    Battle, CONSTANTS, Cosmetics.Dress, World.CharacterBusy = saved.Battle, saved.CONSTANTS, saved.Dress, saved.Busy
    Cosmetics.pending, Cosmetics.retry_at, Cosmetics.last_queued = {}, nil, nil
end)

test("auto-equip: dresses once, after a burst of cosmetics is over", function()
    local saved = { Battle = Battle, CONSTANTS = CONSTANTS, Dress = Cosmetics.Dress }
    CONSTANTS = { CHARACTERS = { ALL = require("Constants.CharacterConstants").ALL } }
    Battle = { InBattle = function() return false end }
    local calls = 0
    Cosmetics.Dress = function() calls = calls + 1; return {} end
    Cosmetics.pending, Cosmetics.retry_at, Cosmetics.last_queued = {}, nil, nil

    for t = 0, 5, 0.1 do  -- a release: a new cosmetic on every item tick for 5 s
        Cosmetics:QueueEquip("SkinLune_A", t)
        Cosmetics:Tick(t)
    end
    equal(calls, 0, "dressed during the burst")
    Cosmetics:Tick(5 + Cosmetics.QUIET_S)
    equal(calls, 1, "not dressed once after it")

    Battle, CONSTANTS, Cosmetics.Dress = saved.Battle, saved.CONSTANTS, saved.Dress
    Cosmetics.pending, Cosmetics.retry_at, Cosmetics.last_queued = {}, nil, nil
end)

test("dressing a character also sets the look the game saves, one piece at a time", function()
    local saved = { FName = FName, Characters = Characters, CONSTANTS = CONSTANTS, FindFirstOf = FindFirstOf,
        callMethod = Logger.callMethod }
    local function name(text) return { ToString = function() return text end } end
    FName = name
    FindFirstOf = function() return nil end
    Logger.callMethod = function(_, object, method, ...) return object[method](object, ...) end
    CONSTANTS = { BLUEPRINT = { CHARACTER_WORLD = "BP_jRPG_Character_World_C" } }
    local SKIN, FACE = Cosmetics.SAVED_FIELDS.Skin, Cosmetics.SAVED_FIELDS.Face
    local shown = {}
    local lune = {
        HardcodedNameID = name("Lune"),
        CharacterCustomizationItemData = { [SKIN] = name("SkinLune_Default"), [FACE] = name("FaceLune_Flowers") },
        ApplyCharacterCustomizationItem = function(_, item) table.insert(shown, item:ToString()) end,
    }
    Characters = { GetAllData = function() return { lune } end }

    local missing = Cosmetics:Dress({ Lune = { "SkinLune_Sirene" }, Sciel = { "FaceSciel_Short" } })
    local look = lune.CharacterCustomizationItemData
    equal(table.concat(shown, ","), "SkinLune_Sirene", "look on screen")
    equal(look[SKIN]:ToString(), "SkinLune_Sirene", "saved outfit")
    equal(look[FACE]:ToString(), "FaceLune_Flowers", "saved hairstyle changed by an outfit")
    equal(missing.Sciel[1], "FaceSciel_Short")

    Cosmetics:Dress({ Lune = { "FaceLune_Clea" } })
    equal(look[SKIN]:ToString(), "SkinLune_Sirene", "saved outfit changed by a hairstyle")
    equal(look[FACE]:ToString(), "FaceLune_Clea", "saved hairstyle")

    Logger.callMethod = saved.callMethod
    FName, Characters, CONSTANTS, FindFirstOf = saved.FName, saved.Characters, saved.CONSTANTS, saved.FindFirstOf
end)

local Runner = require("runner")
local SharedChests = require("Game.SharedChests")
local LocationManager = require("Archipelago.Outbound.LocationManager")

local test, check, equal = Runner.test, Runner.check, Runner.equal

local NEST_CHECK = "Esquies Nest: Get Outta My Way! - Go right from Sunniso"
local MONOLITH_CHECK = "Monolith: Tainted Lumiere - Left before Expedition Flag"
local CHEST = "ObjectID_5AD6589943A910E3997FCEBF9E7925A6"

---Runs fn(flags, sent): the game's opened flags by object id, and the checks sent, by name
local function in_game(fn)
    local saved = { FName, ClientBP, Archipelago, LocationManager.IsIdChecked, Logger }
    local flags, sent = {}, {}
    FName = function(text) return text end
    Logger = { info = function() end, error = function(_, text) error(text) end }
    ClientBP = { GetGameInstance = function()
        return { IsValid = function() return true end, InteractedObjects = {
            Find = function(_, key)
                if flags[key] == nil then error("not in the map") end
                return { get = function() return flags[key] end }
            end,
            Add = function(_, key, value) flags[key] = value end,
        } }
    end }
    local ids, names = {}, {}
    for _, checks in pairs(SharedChests.CHECKS) do
        for _, name in pairs(checks) do
            if not ids[name] then table.insert(names, name); ids[name] = #names end
        end
    end
    Archipelago = {
        IsInitialized = function() return true end,
        GetClient = function() return { GetLocationId = function(_, name) return ids[name] end } end,
    }
    LocationManager.IsIdChecked = function(_, id) return sent[names[id]] == true end
    local ok, err = pcall(fn, flags, sent)
    FName, ClientBP, Archipelago, LocationManager.IsIdChecked, Logger = table.unpack(saved, 1, 5)
    if not ok then error(err, 0) end
end

test("shared chest: opening one leaves the other to open, and each stays opened in its own area", function()
    in_game(function(flags, sent)
        SharedChests:Sync("LevelMain_EsquieNest")
        equal(flags[CHEST], nil, "wrote a flag nothing needed")
        flags[CHEST], sent[NEST_CHECK] = true, true  -- opened there

        SharedChests:Sync("Level_Monolith_Interior_Climb_Main")
        equal(flags[CHEST], false, "gone from the Monolith")
        SharedChests:Sync("LevelMain_EsquieNest")
        equal(flags[CHEST], true, "back in Esquie's Nest")

        SharedChests:Sync("Monolith_Interior_Climb")
        flags[CHEST], sent[MONOLITH_CHECK] = true, true
        SharedChests:Sync("Level_Monolith_Interior_Climb_Main")
        equal(flags[CHEST], true, "back in the Monolith")
    end)
end)

test("shared chest: other areas, and playing without Archipelago, change nothing", function()
    in_game(function(flags)
        flags[CHEST] = true
        SharedChests:Sync("Level_WorldMap_Main_V2")
        SharedChests:Sync("None")
        Archipelago.IsInitialized = function() return false end
        SharedChests:Sync("Level_Monolith_Interior_Climb_Main")
        equal(flags[CHEST], true)
    end)
end)

test("shared chest: a chest whose check the seed doesn't have is left alone", function()
    in_game(function(flags)
        local CROWS = "ObjectID_F1CCF57E4E046E698A420D92F7802628"
        flags[CROWS] = true
        Archipelago.GetClient = function() return { GetLocationId = function() return -1 end } end
        SharedChests:Sync("SmallLevel_MF_Zone_01")
        equal(flags[CROWS], true)
    end)
end)

test("shared chest: every check named is in the data", function()
    local known = {}
    for _, location in ipairs(JSON.read_file("data/locations.json")) do known[location.name] = true end
    for _, checks in pairs(SharedChests.CHECKS) do
        for _, name in pairs(checks) do check(known[name], "no location named " .. name) end
    end
end)

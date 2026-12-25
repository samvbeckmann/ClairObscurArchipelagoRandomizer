local Runner = require("runner")
local ClientBP = require("Game.ClientBP")
local Characters = require("Game.Characters")

local test, check, equal = Runner.test, Runner.check, Runner.equal

---A fake UObject; set .valid = false to "destroy" it
local function object(fields)
    local o = fields or {}
    o.valid = true
    o.IsValid = function(self) return self.valid end
    return o
end

---Runs fn with FindFirstOf returning objects[class], counting the lookups (each one walks every object)
local function withObjects(objects, fn)
    local lookups = {}
    CONSTANTS = { BLUEPRINT = { GI_CUSTOM = "GI", CHARACTER_WORLD = "Char" } }
    FindFirstOf = function(class)
        lookups[class] = (lookups[class] or 0) + 1
        return objects[class]
    end
    fn(lookups)
    FindFirstOf, CONSTANTS = nil, nil
end

test("the game instance is looked up once while it stays valid", function()
    local gi = object()
    withObjects({ GI = gi }, function(lookups)
        ClientBP:GetGameInstance()
        equal(ClientBP:GetGameInstance(), gi)
        equal(lookups.GI, 1)
        gi.valid = false
        local fresh = object()
        FindFirstOf = function(class) lookups[class] = lookups[class] + 1; return fresh end
        equal(ClientBP:GetGameInstance(), fresh)
        equal(lookups.GI, 2)
        fresh.valid = false -- leave nothing cached for the next test
    end)
end)

test("the level name comes from the game instance's world, without a player controller search", function()
    local world = object({ GetFName = function() return { ToString = function() return "Level_WorldMap_Main_V2" end } end })
    local gi = object({ GetWorld = function() return world end })
    withObjects({ GI = gi }, function()
        UEHelpers = { GetWorld = function() error("searched every object") end }
        equal(ClientBP:GetLevelName(), "Level_WorldMap_Main_V2")
        UEHelpers = nil
        gi.valid = false
    end)
end)

test("the exploration character is looked up again only once it is gone", function()
    local function at(x) return object({ K2_GetActorLocation = function() return { X = x, Y = 0, Z = 0 } end }) end
    local first, second = at(1), at(2)
    local current = first
    withObjects({}, function(lookups)
        FindFirstOf = function(class) lookups[class] = (lookups[class] or 0) + 1; return current end
        equal(Characters:GetPosition().X, 1)
        equal(Characters:GetPosition().X, 1)
        equal(lookups.Char, 1)
        first.valid, current = false, second
        equal(Characters:GetPosition().X, 2)
        equal(lookups.Char, 2)
        check(true)
    end)
end)

test("character data is read from the game instance, without searching every object", function()
    local frey, gone, maelle = object(), object(), object()
    gone.valid = false
    local gi = object({ CharactersCollection = { ForEach = function(_, fn)
        for _, data in ipairs({ frey, gone, maelle }) do fn(nil, { get = function() return data end }) end
    end } })
    local saved = _G.ClientBP
    _G.ClientBP = { GetGameInstance = function() return gi end }
    FindAllOf = function() error("searched every object") end
    local list = Characters:GetAllData()
    _G.ClientBP = { GetGameInstance = function() return nil end }
    local none = Characters:GetAllData()
    _G.ClientBP, FindAllOf = saved, nil

    equal(#list, 2, "kept a destroyed character")
    equal(list[1], frey)
    equal(list[2], maelle)
    equal(#none, 0)
end)

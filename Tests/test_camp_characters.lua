local Runner = require("runner")
local CampCharacters = require("Game.CampCharacters")
local Assets = require("Utils.Assets")

local test, check, equal = Runner.test, Runner.check, Runner.equal

---Runs fn in a camp whose layer states are `states` (by layer name)
local function in_camp(states, level, fn)
    local old_find, old_client = Assets.Find, ClientBP
    CampCharacters.address, CampCharacters.missing = nil, nil
    local function object(fields)
        fields.IsValid = function() return true end
        return fields
    end
    local manager = object({
        GetAddress = function() return 1 end,
        GetDataLayerInstanceFromAsset = function(_, asset) return object({ name = asset.name }) end,
        GetDataLayerInstanceRuntimeState = function(_, instance) return states[instance.name] or 0 end,
        SetDataLayerInstanceRuntimeState = function(_, instance, state)
            states[instance.name] = state
            return true
        end,
    })
    Assets.Find = function(path) return object({ name = path:match("[^.]+$") }) end
    ClientBP = {
        GetGameInstance = function()
            -- As in the engine, only the world knows the manager
            return object({ GetWorld = function()
                return object({ GetDataLayerManager = function() return manager end })
            end })
        end,
        GetLevelName = function() return level end,
    }
    local ok, err = pcall(fn)
    Assets.Find, ClientBP = old_find, old_client
    if not ok then error(err, 0) end
end

---The layers the game shows for completed main story steps, by its own rules: step N shows the set of the next
---step and hides its own
local function game_layers(completed)
    local by_step, states = {}, {}
    for _, set in ipairs(CampCharacters.SETS) do
        local name = set:match("[^/]+$")
        local step = tonumber(name:match("Characters_(%d+)_"))
        if step then by_step[step] = name end
    end
    for step = 2, 12 do
        if completed[step] then
            states[by_step[step + 1]] = 2
            if by_step[step] then states[by_step[step]] = 0 end
        end
    end
    return states
end

local function shown(states)
    local names = {}
    for name, state in pairs(states) do if state == 2 then names[#names + 1] = name end end
    table.sort(names)
    return names
end

test("story steps done out of order leave one set of camp characters", function()
    -- Spring Meadows, Ancient Sanctuary, Esquie's Nest, Sea Cliff, Forgotten Battlefield, Axon 2
    local states = game_layers({ [2] = true, [4] = true, [6] = true, [7] = true, [8] = true, [12] = true })
    equal(#shown(states), 4, "the game's own rules should leave four sets here")
    in_camp(states, CampCharacters.LEVEL, function() CampCharacters:Tick() end)
    local left = shown(states)
    equal(#left, 1, "wrong number of sets left")
    equal(left[1], "DataLayer_Camp_Characters_13_EnterTheMonolith", "not the furthest set")
end)

test("a story played in order is left alone, and so is every other level", function()
    local states = game_layers({ [2] = true, [3] = true, [4] = true })
    in_camp(states, CampCharacters.LEVEL, function() CampCharacters:Tick() end)
    equal(#shown(states), 1, "the only set was hidden")

    states = game_layers({ [2] = true, [12] = true })
    in_camp(states, "Level_WorldMap_Main_V2", function() CampCharacters:Tick() end)
    equal(#shown(states), 2, "layers changed outside the camp")
end)

test("the aftermath set wins over earlier sets, the last one over it", function()
    local states = { DataLayer_Camp_Characters_3_Goblu = 2, DataLayer_Camp_DS_Aftermath = 2, DataLayer_Camp_Curator = 2 }
    in_camp(states, CampCharacters.LEVEL, function() CampCharacters:Tick() end)
    equal(states.DataLayer_Camp_Characters_3_Goblu, 0, "early set kept")
    equal(states.DataLayer_Camp_DS_Aftermath, 2, "aftermath hidden")
    equal(states.DataLayer_Camp_Curator, 2, "a layer that isn't a set was touched")
end)

test("layers that can't be found yet are looked for again", function()
    local states = game_layers({ [2] = true, [12] = true })
    in_camp(states, CampCharacters.LEVEL, function()
        local find = Assets.Find
        Assets.Find = function() return nil end
        CampCharacters:Tick()
        equal(#shown(states), 2, "layers changed without being found")
        Assets.Find = find
        CampCharacters:Tick()
    end)
    equal(#shown(states), 1, "an empty first lookup was kept")
end)

test("asset paths name the asset inside its package", function()
    equal(CampCharacters.AssetPath("DataLayer_Camp_DS_Aftermath"),
        "/Game/Levels/WorldMap/Camps/DataLayers/DataLayer_Camp_DS_Aftermath.DataLayer_Camp_DS_Aftermath", "wrong path")
end)

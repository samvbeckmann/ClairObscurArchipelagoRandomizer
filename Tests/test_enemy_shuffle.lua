local Runner = require("runner")
local Options = require("Archipelago.Options")
local EnemyShuffle = require("Game.EnemyShuffle")

local test, check, equal = Runner.test, Runner.check, Runner.equal
local MODE = Options.ENEMY_SHUFFLE
local encounters = JSON.read_file("data/encounters.json")

---How often each enemy appears in the battles of a pool, bosses and others apart when asked
local function count(pool, name_of)
    local counts = {}
    for _, encounter in ipairs(encounters) do
        if encounter.pool == pool then
            for _, enemy in ipairs(encounter.enemies) do
                local name = name_of(encounter, enemy)
                counts[name] = (counts[name] or 0) + 1
            end
        end
    end
    return counts
end

local function same(a, b)
    for name, n in pairs(a) do if b[name] ~= n then return false, name end end
    for name, n in pairs(b) do if a[name] ~= n then return false, name end end
    return true
end

test("the shuffle keeps every enemy, in the world and in the tower", function()
    for _, mode in ipairs({ MODE.SEPARATE, MODE.FULL }) do
        local plan = EnemyShuffle.Deal(encounters, "seed/Mal", mode)
        for _, pool in ipairs({ "world", "tower" }) do
            local ok, name = same(count(pool, function(_, e) return e.name end),
                count(pool, function(battle, e) return plan[battle.name:lower()][e.slot] end))
            check(ok, ("mode %d, %s: %s was lost or added"):format(mode, pool, tostring(name)))
        end
    end
end)

test("separate only trades bosses with bosses, full mixes them", function()
    local is_boss = {}
    for _, encounter in ipairs(encounters) do
        for _, enemy in ipairs(encounter.enemies) do is_boss[enemy.name] = enemy.boss end
    end
    local function mixed(mode)
        local plan, n = EnemyShuffle.Deal(encounters, "seed/Mal", mode), 0
        for _, encounter in ipairs(encounters) do
            for _, enemy in ipairs(encounter.enemies) do
                if is_boss[plan[encounter.name:lower()][enemy.slot]] ~= enemy.boss then n = n + 1 end
            end
        end
        return n
    end
    equal(mixed(MODE.SEPARATE), 0, "a boss traded places with another enemy")
    check(mixed(MODE.FULL) > 50, "bosses hardly moved")
end)

test("the shuffle depends on the seed and nothing else", function()
    local function text(seed)
        local plan, lines = EnemyShuffle.Deal(encounters, seed, MODE.FULL), {}
        for _, encounter in ipairs(encounters) do
            for _, enemy in ipairs(encounter.enemies) do
                table.insert(lines, plan[encounter.name:lower()][enemy.slot])
            end
        end
        return table.concat(lines, ",")
    end
    local first = text("1/Mal")
    math.random()
    equal(text("1/Mal"), first, "the same seed gave another shuffle")
    check(text("2/Mal") ~= first and text("1/Other") ~= first, "another seed or slot gave the same shuffle")
    check(next(EnemyShuffle.Deal(encounters, "1/Mal", MODE.OFF)) == nil, "off still shuffles")
end)

test("fights that can't change are left out of the data", function()
    for _, encounter in ipairs(encounters) do
        for _, prefix in ipairs({ "Merchant_", "QUEST_", "L_Boss_", "SM_First", "SI_Axon", "MF_Axon", "Boss_Simon", "Petank" }) do
            check(encounter.name:sub(1, #prefix) ~= prefix, encounter.name .. " is shuffled")
        end
    end
end)

---A battle manager with the calls the mod makes on it
local function manager(encounter, enemies)
    local function param(value) return { get = function() return value end } end
    local function name(text) return { ToString = function() return text end } end
    return {
        EncounterName = name(encounter),
        CurrentBattleEnemies = {
            ForEach = function(_, fn) for slot, enemy in pairs(enemies) do fn(param(slot), param(name(enemy))) end end,
            Add = function(_, slot, enemy) enemies[slot] = enemy end,
        },
    }
end

test("a battle gets its planned enemies, and an unknown one keeps its own", function()
    local savedFName = FName
    FName = function(text) return text end
    EnemyShuffle.plan = { ["sm_volester*2"] = { [0] = "MM_Gargant", [1] = "SM_Volester" } }

    local enemies = { [0] = "SM_Volester", [1] = "SM_Volester", [2] = "SM_Portier" }
    for _ = 1, 2 do EnemyShuffle:Apply(manager("SM_Volester*2", enemies)) end -- both hooks may run
    equal(enemies[0], "MM_Gargant")
    equal(enemies[1], "SM_Volester")
    equal(enemies[2], "SM_Portier", "a spot the plan doesn't know changed")

    local merchant = { [0] = "Merchant" }
    EnemyShuffle:Apply(manager("Merchant_SeaCliff", merchant))
    equal(merchant[0], "Merchant", "a battle outside the shuffle changed")
    FName, EnemyShuffle.plan = savedFName, {}
end)

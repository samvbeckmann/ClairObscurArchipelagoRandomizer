local Options = require("Archipelago.Options")
---Shuffles which enemies and bosses the battles hold (shuffle_enemies).
---data/encounters.json lists the battles that take part, taken from the game's encounter table: only those placed in
---the world, so no enemy ends up in a battle that is never fought. Left out, and so unchanged: tutorials, merchants,
---duels and quest fights with their own rules, summoned helpers, Petanks (they run away), and the bosses whose fight
---is tied to its arena or cutscenes (Paintress, Curator, Axons, Renoir, Simon, Osquio, the final duel). Goblu, the
---Lampmaster and the Dualliste travel as their Endless Tower versions, which work in any arena.
---It is a pure shuffle: the same enemies, dealt out to the same spots. The Endless Tower is dealt on its own, so
---nothing found in the world (Monoco's feet) moves into the tower.
---The game keeps the encounter's name, which the checks use, and scales stats to the encounter's level.
---@class EnemyShuffle
local EnemyShuffle = {}

EnemyShuffle.DATA_PATH = "ue4ss/Mods/COE33AP/data/encounters.json"

---@alias Encounter { name: string, pool: string, enemies: { slot: integer, name: string, boss: boolean }[] }

---The enemies of each battle, by lower case encounter name (the game's names ignore case), then by spot
---@type table<string, table<integer, string>>
EnemyShuffle.plan = {}

---A number from 0 to 2^31 - 1 for a text, the same on every computer
---@param text string
---@return integer
local function hash(text)
    local h = 5381
    for i = 1, #text do h = (h * 33 + text:byte(i)) % 2147483648 end
    return h
end

---Random whole numbers from 1 to n that depend on the seed only: math.random is shared with the whole mod
---@param seed string
---@return fun(n: integer): integer
function EnemyShuffle.Dice(seed)
    local state = hash(seed)
    local function step()
        state = (state * 1103515245 + 12345) % 2147483648
        return state
    end
    for _ = 1, 10 do step() end
    return function(n) return (step() // 65536) % n + 1 end -- the low bits of this generator repeat
end

---Deals the enemies of the battles out again
---@param encounters Encounter[]
---@param seed string
---@param mode integer Options.ENEMY_SHUFFLE
---@return table<string, table<integer, string>>
function EnemyShuffle.Deal(encounters, seed, mode)
    local plan = {}
    if mode == Options.ENEMY_SHUFFLE.OFF then return plan end

    local spots = {} -- group -> { encounter, slot, name }[]
    for _, encounter in ipairs(encounters) do
        local key = encounter.name:lower()
        plan[key] = {}
        for _, enemy in ipairs(encounter.enemies) do
            local group = encounter.pool
            if mode == Options.ENEMY_SHUFFLE.SEPARATE then group = group .. (enemy.boss and " boss" or " regular") end
            spots[group] = spots[group] or {}
            table.insert(spots[group], { encounter = key, slot = enemy.slot, name = enemy.name })
        end
    end

    for group, list in pairs(spots) do
        local roll = EnemyShuffle.Dice(seed .. "/" .. group) -- its own dice: pairs has no fixed order
        local names = {}
        for i, spot in ipairs(list) do names[i] = spot.name end
        for i = #names, 2, -1 do
            local j = roll(i)
            names[i], names[j] = names[j], names[i]
        end
        for i, spot in ipairs(list) do plan[spot.encounter][spot.slot] = names[i] end
    end
    return plan
end

---Prepares the shuffle of the connected seed
---@param seed any
---@param slot any
function EnemyShuffle:Load(seed, slot)
    self.plan = {}
    local mode = Options.values.shuffle_enemies
    if mode == Options.ENEMY_SHUFFLE.OFF then return end

    local ok, encounters = pcall(JSON.read_file, self.DATA_PATH)
    if not ok or type(encounters) ~= "table" then
        Logger:error("Enemy shuffle: could not read " .. self.DATA_PATH .. ", enemies stay as they are")
        return
    end
    self.plan = self.Deal(encounters, ("%s/%s"):format(tostring(seed), tostring(slot)), mode)
    Logger:info(("Enemy shuffle: %d battles shuffled"):format(#encounters))
end

---Puts the shuffled enemies in the battle being set up. Safe to repeat: the result only depends on the battle.
---@param battle_manager UAC_jRPG_BattleManager_C
function EnemyShuffle:Apply(battle_manager)
    local encounter = battle_manager.EncounterName:ToString()
    local planned = self.plan[encounter:lower()]
    if planned == nil then return end

    -- Read first, write after: the map can't change while it is walked through
    local enemies = battle_manager.CurrentBattleEnemies
    local changes = {}
    enemies:ForEach(function(key, value)
        local slot, current = key:get(), value:get():ToString()
        local wanted = planned[slot]
        if wanted ~= nil and wanted:lower() ~= current:lower() then
            table.insert(changes, { slot = slot, from = current, to = wanted })
        end
    end)
    for _, change in ipairs(changes) do
        enemies:Add(change.slot, FName(change.to))
        Logger:info(("Enemy shuffle: %s spot %d: %s -> %s"):format(encounter, change.slot, change.from, change.to))
    end
end

return EnemyShuffle

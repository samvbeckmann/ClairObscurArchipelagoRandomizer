---@class Battle
local Battle = {}

---Return the Battle manager
---@return UAC_jRPG_BattleManager_C | nil
function Battle:GetManager()
    local manager = FindFirstOf(CONSTANTS.BLUEPRINT.BATTLE_MANAGER) ---@cast manager UAC_jRPG_BattleManager_C
    
    if manager ~= nil and manager:IsValid() then
        Logger:info("Retrieving Battle manager succeeds")
        return manager
    else
        Logger:error("Retrieving Battle manager fails")
        return nil
    end
end

---Return true if the encounter defeated is the goal
---@param encounter_name string
---@return boolean
function Battle:IsEncounterGoal(encounter_name)
    local goal = CONSTANTS.GOAL[Options.values.goal]

    return goal ~= nil and goal.encounter == encounter_name
end

--- Return true if the encounter is a boss or a tower fight
---@param encounter_name string
---@return boolean
function Battle:IsBoss(encounter_name)
    local row = Data:FindEntry(Data.locations, encounter_name) ---@cast row LocationData | table<LocationData> | nil

    if row == nil then 
        Logger:warn("This encounter in IsBoss is nil: " .. encounter_name)
        return false 
    end

    if type(row) == "table" then
        for _, r in ipairs(row) do
            if (r.type == "Boss" or r.type == "Tower") then
                return true
            end
        end
    end

    if (row.type == "Boss" or row.type == "Tower") then
        return true
    end
    
    return false
end

function Battle:GetMerchantLocationName(encounter_name)
    if not Utils.StringHelper.StartsWith(encounter_name, "Merchant") then
        return nil
    end

    for _, shop in pairs(Data.shops) do
        if not shop.has_fight then
            goto continue
        end

        -- Merchant's name is DT_'Merchant_SMTH'
        local _, _, current_merchant_name = string.find(shop.datatable, ".*%.DT_(.*)", 1, false)
        if encounter_name == current_merchant_name then
            return MerchantLocations.Build(shop, MerchantLocations.FIGHT)
        end 

        ::continue::
    end

    return nil
end

---Return true if we are currently in a battle
---@return boolean
function Battle:InBattle()
    local battle_manager = self:GetManager() ---@cast battle_manager UAC_jRPG_BattleManager_C | nil
    if battle_manager == nil then return false end

    if not battle_manager:IsValid() then
        return false
    end

    if battle_manager.EncounterName == nil or battle_manager.EncounterName:ToString() == "None" then
        return false
    end

    return true
end

---Where a battle stands, from the battle manager's flags
---"none": no battle. "loading": the encounter is set but the battle hasn't started
---(map loading, spawning, transition). "ready": started and playable. "ending": the end flow runs.
---@param state { encounter: string|nil, initialized: boolean, heroes: boolean, enemies: boolean, ending: boolean }
---@return "none"|"loading"|"ready"|"ending"
function Battle.PhaseOf(state)
    if state.encounter == nil or state.encounter == "None" then return "none" end
    if state.ending then return "ending" end
    if state.initialized and state.heroes and state.enemies then return "ready" end
    return "loading"
end

local cachedManager = nil

---The battle manager, kept while it stays valid so polling doesn't walk every object each time
---@return UAC_jRPG_BattleManager_C|nil
function Battle:CachedManager()
    if cachedManager ~= nil and cachedManager:IsValid() then return cachedManager end
    cachedManager = Profiler.Track("search battle manager", FindFirstOf, CONSTANTS.BLUEPRINT.BATTLE_MANAGER)
    if cachedManager ~= nil and not cachedManager:IsValid() then cachedManager = nil end
    return cachedManager
end

---The current battle's phase (see PhaseOf). Doesn't log, so it can be polled.
---@return "none"|"loading"|"ready"|"ending"
function Battle:Phase()
    local bm = self:CachedManager() ---@cast bm UAC_jRPG_BattleManager_C
    if bm == nil or not bm:IsValid() then return "none" end

    local ok, phase = pcall(function()
        local encounter = bm.EncounterName
        Battle.lastState = {
            encounter = encounter and encounter:ToString() or nil,
            initialized = bm.IsBattleInitialized,
            heroes = bm.HasSpawnedHeroes,
            enemies = bm.HasSpawnedEnemies,
            ending = bm.HasBattleStartedEndFlow or bm.AbandonRequested or bm:IsBattleEnding(),
        }
        return Battle.PhaseOf(Battle.lastState)
    end)
    if not ok then
        Logger:warn("Battle phase unreadable: " .. tostring(phase))
        return "loading"
    end
    return phase
end

---Battle stats of every party member in the current battle, dead ones included
---@return UAC_jRPG_CharacterBattleStats_C[]
function Battle:PartyStats()
    local stats = {}
    local bm = FindFirstOf(CONSTANTS.BLUEPRINT.BATTLE_MANAGER) ---@cast bm UAC_jRPG_BattleManager_C
    if bm == nil or not bm:IsValid() then return stats end

    bm.PlayerCharacters:ForEach(function(_, element)
        local character = element:get()
        if character ~= nil and character:IsValid() then
            local stat = character.AC_jRPG_CharacterStats
            if stat ~= nil and stat:IsValid() then
                table.insert(stats, stat)
            end
        end
    end)
    return stats
end

--- Check if the battle can unlock a character
---@param encounter_name string
function Battle:IsBattleCanUnlockCharacter(encounter_name)

    -- Lune
    if encounter_name == "SM_FirstPortier_NoTuto*1" or encounter_name == "SM_FirstPortier*1" then
        return true, "Lune"
    end

    -- Maelle
    if encounter_name == "GO_Curator_JumpTutorial*1" or encounter_name == "GO_Curator_JumpTutorial_NoTuto*1" then
        return true, "Maelle"
    end


    -- Sciel
    if encounter_name == "GV_Sciel*1" then
        return true, "Sciel"
    end

    -- Monoco
    if encounter_name == "MS_Monoco" then
        return true, "Monoco"
    end

    -- Verso
    if encounter_name == "SC_LampMaster" then
        return true, "Verso"
    end

    -- if encounter == Renoir just kill Gustave because he's so weak.

    return false, nil

end

return Battle
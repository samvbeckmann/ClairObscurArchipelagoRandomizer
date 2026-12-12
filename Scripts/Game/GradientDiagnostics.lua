---Temporary logging to learn how gradient attacks and the gradient bar are unlocked.
---Writes one report per session (after the first won battle), and again after the game
---grants an item the mod has no data for, which is how skill unlock items would show up.
---@class GradientDiagnostics
local GradientDiagnostics = {}

GradientDiagnostics.reported = false
GradientDiagnostics.unknown_items = {}

local function valid(object)
    return object ~= nil and object.IsValid ~= nil and object:IsValid()
end

---Remember an item the game granted that the mod's data does not know
---@param item string
---@param known table<string, string> internal name to type
function GradientDiagnostics:OnItemAdded(item, known)
    if known[item] ~= nil or self.unknown_items[item] then return end
    self.unknown_items[item] = true
    self.reported = false
    Logger:info("Gradient diagnostics: game granted unknown item " .. item)
end

local function skill_names(array)
    local names = {}
    pcall(function()
        array:ForEach(function(_, element)
            local skill = element:get()
            if valid(skill) then table.insert(names, skill.NameID:ToString()) end
        end)
    end)
    return names
end

local function unlock_items(graph)
    local found = {}
    pcall(function()
        graph.Nodes:ForEach(function(_, element)
            pcall(function()
                local unlock = element:get().SkillUnlock_3_15FA1C06433ACE049603919CDF6155FF
                local row = unlock.RequiresUnlockItem_18_D9EBC20F41097DD7517E428E4A57655E.RowName:ToString()
                if row ~= "None" and row ~= "" then
                    table.insert(found, unlock.Skill_2_9E4FC5804778258FBAA04BBF7F68F799.NameID:ToString() .. " <- " .. row)
                end
            end)
        end)
    end)
    return found
end

---Log what decides gradient attacks and the gradient bar
---@param battle_manager UAC_jRPG_BattleManager_C|nil
function GradientDiagnostics:Report(battle_manager)
    if self.reported then return end
    self.reported = true

    if valid(battle_manager) then
        local ok, unlocked = pcall(function() return battle_manager:IsGradientChargeUnlocked() end)
        Logger:info("Gradient diagnostics: IsGradientChargeUnlocked = " .. tostring(ok and unlocked))
    end

    local characters = FindAllOf(CONSTANTS.BLUEPRINT.CHARACTERS_DATA) or {}
    for _, character in ipairs(characters) do
        if valid(character) then
            local name = character.HardcodedNameID:ToString()
            local system = character.SkillGraphSystem
            if valid(system) then
                local ok, attacks = pcall(function() return system:GetAvailableGradientAttacks() end)
                Logger:info(("Gradient diagnostics: %s gradient attacks: %s"):format(
                    name, ok and table.concat(skill_names(attacks), ", ") or "call failed"))
            end
            local graph = character.SkillGraph
            if valid(graph) then
                local items = unlock_items(graph)
                Logger:info(("Gradient diagnostics: %s skills needing an item: %s"):format(
                    name, #items > 0 and table.concat(items, "; ") or "none"))
            end
        end
    end
end

return GradientDiagnostics

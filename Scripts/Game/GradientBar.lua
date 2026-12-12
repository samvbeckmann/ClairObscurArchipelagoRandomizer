---Shows the gradient bar in every battle.
---The game only shows it once the scripted Stalact fight at Monoco's Station is done, which
---would leave shuffled gradient attacks unusable until then.
---@class GradientBar
local GradientBar = {}

GradientBar.FUNCTION = "/Game/jRPGTemplate/Blueprints/Components/AC_jRPG_BattleManager.AC_jRPG_BattleManager_C:IsGradientChargeUnlocked"

GradientBar.logged = false

---The answer the game gets when it asks whether the bar is unlocked
---@param connected boolean
---@return boolean|nil unlocked nil leaves the game's own answer
function GradientBar.Answer(connected)
    if connected then return true end
    return nil
end

---@param hookManager HookManager
function GradientBar:Register(hookManager)
    hookManager:Register(self.FUNCTION, function()
        local answer = GradientBar.Answer(Archipelago:IsInitialized())
        if answer and not self.logged then
            self.logged = true
            Logger:info("Gradient bar: shown in every battle")
        end
        return answer
    end, "Gradient bar - always unlocked", true)
end

return GradientBar

local Cached = require("Utils.Cached")
---Gestral beaches
---The five beach minigames are tracked by the game as quest objectives. With the gestral_beach_rewards option on,
---completing one of those objectives sends its location check.
---
---Climb Wall and Only Up have no objective the game ever completes ("ReachTheTop" is never reported, and Only Up
---has no quest at all), so those two are sent when their prize, a swimsuit, is taken back.

local Options = require("Archipelago.Options")

---@class GestralBeaches
local GestralBeaches = {}

GestralBeaches.COMPLETED = 3

---Every beach reward: the quest objective that grants it and the location it sends
GestralBeaches.CHECKS = {
    { quest = "Gestralbeach_BeachVolley",  objective = "BeatEasyMode",         location = "GestralBeach_BeachVolley_Easy" },
    { quest = "Gestralbeach_BeachVolley",  objective = "BeatMediumMode",       location = "GestralBeach_BeachVolley_Medium" },
    { quest = "Gestralbeach_BeachVolley",  objective = "BeatHardMode",         location = "GestralBeach_BeachVolley_Hard" },
    { quest = "Gestralbeach_GestralRace",  objective = "BronzeMedal",          location = "GestralBeach_GestralRace_Bronze" },
    { quest = "Gestralbeach_GestralRace",  objective = "SilverMedal",          location = "GestralBeach_GestralRace_Silver" },
    { quest = "Gestralbeach_GestralRace",  objective = "GoldMedal",            location = "GestralBeach_GestralRace_Gold" },
    { quest = "Gestralbeach_Wipeout",      objective = "ReachTheFinalGestral", location = "GestralBeach_Wipeout" },
}

---The beaches found by their prize instead: the item the game grants on reaching the top
GestralBeaches.PRIZE_CHECKS = {
    SkinMonoco_Bikini = "GestralBeach_OnlyUp",
    SkinMaelle_Bikini = "GestralBeach_ClimbWall",
}

---True when an objective name belongs to a beach reward
---@param objective string
---@return boolean
function GestralBeaches.IsBeachObjective(objective)
    for _, check in ipairs(GestralBeaches.CHECKS) do
        if check.objective == objective then return true end
    end
    return false
end

---The locations to send, given a reader of objective statuses and the locations already sent
---@param statusOf fun(quest: string, objective: string): integer|nil
---@param sent table<string, boolean>
---@return string[]
function GestralBeaches.Completed(statusOf, sent)
    local result = {}
    for _, check in ipairs(GestralBeaches.CHECKS) do
        if not sent[check.location] and statusOf(check.quest, check.objective) == GestralBeaches.COMPLETED then
            table.insert(result, check.location)
        end
    end
    return result
end

---The status of a quest objective, or nil when the quest was never started; quiet, unlike Quests:GetObjectiveStatus
---@return integer|nil
function GestralBeaches.ReadStatus(quest, objective)
    local ok, status = pcall(function()
        local system = Cached.First(CONSTANTS.BLUEPRINT.QUEST_SYSTEM)
        if system == nil or not system:IsValid() then return nil end
        local data = system.QuestStatuses:Find(FName(quest))
        if data == nil then return nil end
        local value = data:get().ObjectivesStatus_8_EA1232C14DA1F6DDA84EBA9185000F56:Find(FName(objective))
        return value and value:get() or nil
    end)
    return ok and status or nil
end

---The level every beach minigame runs in
GestralBeaches.LEVEL = "Level_GestralBeach_Day"

---True when an item the game is adding should be taken back: with beach rewards shuffled, the game's own
---minigame prizes are replaced by the checks. The prize is added a moment before its objective completes,
---so it's caught by level rather than by objective. Journals are never prizes: one lies on a beach.
---@param level string|nil the current level
---@param option integer the gestral_beach_rewards value
---@param item_type string|nil the item's type
---@return boolean
function GestralBeaches.IsVanillaReward(level, option, item_type)
    return level == GestralBeaches.LEVEL and option ~= Options.EXCLUSION.EXCLUDED and item_type ~= "Journal"
end

---The location a prize sends, if it's one of the beaches found by prize and not sent yet
---@param item string
---@param sent table<string, boolean>
---@return string|nil
function GestralBeaches.PrizeCheck(item, sent)
    local location = GestralBeaches.PRIZE_CHECKS[item]
    if location and not sent[location] then return location end
    return nil
end

---Takes a vanilla prize back and hides its loot card. The add-item hook runs before the item is in the
---inventory, so removing it there does nothing: it's removed a moment later instead.
---@param item string
---@param amount integer
function GestralBeaches:TakeBack(item, amount)
    Logger:info(string.format("Blocking vanilla beach reward: %s x%d", item, amount))
    LootCards:Suppress(item)

    local location = self.PrizeCheck(item, self.sent)
    if location and Archipelago:IsConnected() then
        self.sent[location] = true
        Archipelago:SendLocationCheck(location)
    end

    ExecuteWithDelay(200, function()
        ExecuteInGameThread(function()
            Inventory:RemoveItem(item, amount)
            Logger:info(string.format("Vanilla beach reward %s taken back, %s left", item,
                tostring(Inventory:GetAmountOfItem(item))))
        end)
    end)
end

---Locations sent this session, so a sync doesn't resend them
GestralBeaches.sent = {}

---Sends every completed beach reward that wasn't sent yet
function GestralBeaches:Sync()
    if not Archipelago:IsConnected() then return end
    if Options.values.gestral_beach_rewards == Options.EXCLUSION.EXCLUDED then return end

    for _, location in ipairs(self.Completed(self.ReadStatus, self.sent)) do
        self.sent[location] = true
        Archipelago:SendLocationCheck(location)
    end
end

---Called when the game changes a quest objective
---@param objective string
---@param status integer
function GestralBeaches:OnObjective(objective, status)
    if status ~= self.COMPLETED or not self.IsBeachObjective(objective) then return end
    -- The hook runs before the status is stored: read it a moment later
    ExecuteWithDelay(500, function()
        ExecuteInGameThread(function() self:Sync() end)
    end)
end

return GestralBeaches

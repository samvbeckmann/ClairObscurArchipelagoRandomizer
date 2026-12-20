---Rewards for handing a quest item to a friendly Nevron or Gestral
---Each hand-in is a check: when its quest step completes the mod sends it, and the vanilla reward the game gives
---around the same time is taken back. The game may give the reward just before or just after the step updates,
---so both orders are matched inside a short window. Seeds made before these checks existed keep the vanilla reward.

local LocationManager = require("Archipelago.Outbound.LocationManager")

---@class QuestRewards
local QuestRewards = {}

QuestRewards.WINDOW_S = 15

---Quest step -> the check it sends and the vanilla reward to take back
QuestRewards.BY_OBJECTIVE = {
    GiveMine                         = { location = "QuestReward_Demineur", item = "Deminerim" },
    GiveWoodBoards                   = { location = "QuestReward_Portier",  item = "ProtectingHeal" },
    GiveResin                        = { location = "QuestReward_Jar",      item = "HealingTint_Shard" },
    LightJarLamp                     = { location = "QuestReward_Jar",      item = "HealingTint_Shard" },
    DefeatUltimateSakapatateUpgraded = { location = "QuestReward_Karatom",  item = "SkinGustave_Pure" },
}

---Items the game hands out at a fixed spot, which is a check: item -> the check it sends
QuestRewards.PICKUPS = {
    Quest_ManorFamilyCanvas = "Pickup_FamilyPortrait", -- the family portrait in The Canvas
}

QuestRewards.WATCHED = {}
for _, reward in pairs(QuestRewards.BY_OBJECTIVE) do QuestRewards.WATCHED[reward.item] = true end

---reward item -> when its quest step completed, waiting for the game to give it
---@type table<string, number>
QuestRewards.armed = {}
---reward item -> a grant from the game that no quest step has claimed yet
---@type table<string, {at: number, amount: number}>
QuestRewards.recent = {}

---@param location string internal name
---@return boolean
function QuestRewards:InSeed(location)
    return LocationManager:IsInSeed(location)
end

function QuestRewards:Send(location)
    Archipelago:SendLocationCheck(location)
end

function QuestRewards:TakeBack(item, amount)
    Logger:info("Taking back vanilla quest reward: " .. item)
    LootCards:Suppress(item)
    -- The item is not in the inventory yet while the inventory hook runs
    ExecuteWithDelay(200, function()
        ExecuteInGameThread(function()
            if Inventory:HasItem(item) then Inventory:RemoveItem(item, amount) end
        end)
    end)
end

---Takes back what the game just added, leaving any copy the player already had (one received from
---Archipelago, say). The hook runs before the game adds the item, so the count now is the count before.
---@param item string
---@param amount number
function QuestRewards:TakeBackNew(item, amount)
    local before = Inventory:GetAmountOfItem(item) or 0
    LootCards:Suppress(item)
    ExecuteWithDelay(200, function()
        ExecuteInGameThread(function()
            local extra = math.min(amount, (Inventory:GetAmountOfItem(item) or 0) - before)
            if extra > 0 then
                Logger:info("Taking back vanilla pickup: " .. item)
                Inventory:RemoveItem(item, extra)
            end
        end)
    end)
end

---A quest step changed
---@param objective string
---@param completed boolean
---@param now number|nil seconds
function QuestRewards:OnObjective(objective, completed, now)
    local reward = self.BY_OBJECTIVE[objective]
    if reward == nil or not completed then return end
    if not self:InSeed(reward.location) then return end
    now = now or os.time()

    Logger:info("Quest reward check: " .. objective .. " -> " .. reward.location)
    self:Send(reward.location)

    local grant = self.recent[reward.item]
    self.recent[reward.item] = nil
    if grant ~= nil and now - grant.at <= self.WINDOW_S then
        self:TakeBack(reward.item, grant.amount)
    else
        self.armed[reward.item] = now
    end
end

---The game gave an item
---@param item string
---@param amount number
---@param now number|nil seconds
---@return boolean taken true when the item is a claimed quest reward and is taken back
function QuestRewards:OnGameGrant(item, amount, now)
    local pickup = self.PICKUPS[item]
    if pickup ~= nil then
        if not self:InSeed(pickup) then return false end
        Logger:info("Pickup check: " .. item .. " -> " .. pickup)
        self:Send(pickup)
        self:TakeBackNew(item, amount)
        return true
    end
    if not self.WATCHED[item] then return false end
    now = now or os.time()

    local armed_at = self.armed[item]
    if armed_at ~= nil and now - armed_at <= self.WINDOW_S then
        self.armed[item] = nil
        self:TakeBack(item, amount)
        return true
    end

    self.recent[item] = { at = now, amount = amount }
    return false
end

return QuestRewards

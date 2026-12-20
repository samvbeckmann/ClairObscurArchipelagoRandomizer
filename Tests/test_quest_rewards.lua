local Runner = require("runner")
local QuestRewards = require("Game.QuestRewards")

local test, check, equal = Runner.test, Runner.check, Runner.equal

local sent, taken, in_seed
local originalInSeed, originalSend, originalTakeBack = QuestRewards.InSeed, QuestRewards.Send, QuestRewards.TakeBack
local originalTakeBackNew = QuestRewards.TakeBackNew

local function fresh(seed_has)
    QuestRewards.armed, QuestRewards.recent = {}, {}
    sent, taken, in_seed = {}, {}, seed_has ~= false
    QuestRewards.InSeed = function() return in_seed end
    QuestRewards.Send = function(_, location) table.insert(sent, location) end
    QuestRewards.TakeBack = function(_, item, amount) table.insert(taken, item .. "x" .. amount) end
    QuestRewards.TakeBackNew = function(_, item, amount) table.insert(taken, "new:" .. item .. "x" .. amount) end
end

test("a hand-in sends its check and takes back the reward given after it", function()
    fresh()
    QuestRewards:OnObjective("GiveMine", true, 100)
    equal(table.concat(sent, ","), "QuestReward_Demineur", "check not sent")
    check(QuestRewards:OnGameGrant("Deminerim", 1, 103), "reward not taken back")
    equal(table.concat(taken, ","), "Deminerimx1", "wrong take-back")
end)

test("a reward given just before its quest step is taken back too", function()
    fresh()
    check(not QuestRewards:OnGameGrant("ProtectingHeal", 1, 100), "unclaimed reward taken back")
    QuestRewards:OnObjective("GiveWoodBoards", true, 102)
    equal(table.concat(taken, ","), "ProtectingHealx1", "earlier reward not taken back")
end)

test("rewards outside the window, or other items, are left alone", function()
    fresh()
    QuestRewards:OnObjective("GiveResin", true, 100)
    check(not QuestRewards:OnGameGrant("HealingTint_Shard", 1, 200), "late grant taken back")
    check(not QuestRewards:OnGameGrant("Consumable_LuminaPoint", 1, 101), "unrelated item taken back")
    QuestRewards:OnObjective("GiveMine", false, 100)
    equal(#sent, 1, "a step that didn't complete sent a check")
end)

test("a seed without the check keeps the vanilla reward", function()
    fresh(false)
    QuestRewards:OnObjective("DefeatUltimateSakapatateUpgraded", true, 100)
    equal(#sent, 0, "check sent for a seed without it")
    check(not QuestRewards:OnGameGrant("SkinGustave_Pure", 1, 101), "reward taken back on an old seed")
end)

test("every quest reward check is in the location data", function()
    local names = {}
    for _, location in ipairs(JSON.read_file("data/locations.json")) do names[location.internal_name] = location.type end
    for objective, reward in pairs(QuestRewards.BY_OBJECTIVE) do
        equal(names[reward.location], "Quest Reward", objective .. " has no location")
    end
end)

test("the game's family portrait sends its check and only the new copy is taken back", function()
    fresh()
    check(QuestRewards:OnGameGrant("Quest_ManorFamilyCanvas", 1, 100), "portrait not claimed")
    equal(table.concat(sent, ","), "Pickup_FamilyPortrait", "check not sent")
    equal(table.concat(taken, ","), "new:Quest_ManorFamilyCanvasx1", "wrong take-back")
    fresh(false)
    check(not QuestRewards:OnGameGrant("Quest_ManorFamilyCanvas", 1, 100), "portrait taken on a seed without the check")
end)

test("every pickup check is in the location data", function()
    local names = {}
    for _, location in ipairs(JSON.read_file("data/locations.json")) do names[location.internal_name] = location.type end
    for item, location in pairs(QuestRewards.PICKUPS) do
        equal(names[location], "Quest Pickup", item .. " has no location")
    end
end)

test("TakeBackNew leaves a copy the player already had", function()
    local removed, count = nil, 1
    local savedInv, savedDelay, savedThread, savedCards = Inventory, ExecuteWithDelay, ExecuteInGameThread, LootCards
    Inventory = { GetAmountOfItem = function() return count end, RemoveItem = function(_, _, n) removed = n end }
    ExecuteWithDelay = function(_, fn) count = 1; fn() end -- the game's add didn't raise the count
    ExecuteInGameThread = function(fn) fn() end
    LootCards = { Suppress = function() end }
    originalTakeBackNew(QuestRewards, "Quest_ManorFamilyCanvas", 1)
    check(removed == nil, "removed the player's own copy")
    ExecuteWithDelay = function(_, fn) count = 2; fn() end
    count = 1
    originalTakeBackNew(QuestRewards, "Quest_ManorFamilyCanvas", 1)
    equal(removed, 1, "the new copy stayed")
    Inventory, ExecuteWithDelay, ExecuteInGameThread, LootCards = savedInv, savedDelay, savedThread, savedCards
end)

QuestRewards.TakeBackNew = originalTakeBackNew
QuestRewards.InSeed, QuestRewards.Send, QuestRewards.TakeBack = originalInSeed, originalSend, originalTakeBack

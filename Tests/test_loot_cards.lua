local Runner = require("runner")
local LootCards = require("Game.LootCards")

local test, check, equal = Runner.test, Runner.check, Runner.equal

local function fresh()
    LootCards.pending = {}
    return LootCards
end

test("a suppressed item's next card is hidden, and only that one", function()
    local cards = fresh()
    cards:Suppress("SkinLune_BikiniB", 1, 100)
    check(cards:Claim("SkinLune_BikiniB", 101), "the vanilla prize's card was shown")
    check(not cards:Claim("SkinLune_BikiniB", 102), "the Archipelago copy's card was hidden too")
end)

test("other items' cards are left alone", function()
    local cards = fresh()
    cards:Suppress("LastStandCritical", 1, 100)
    check(not cards:Claim("SoloFighter", 101), "another item's card was hidden")
    check(not cards:Claim(nil, 101), "a card without an item id was hidden")
    check(cards:Claim("LastStandCritical", 101), "the suppressed card was shown")
end)

test("each suppression hides one card", function()
    local cards = fresh()
    cards:Suppress("UpgradeMaterial_Level3", 2, 100)
    check(cards:Claim("UpgradeMaterial_Level3", 101), "first card shown")
    check(cards:Claim("UpgradeMaterial_Level3", 101), "second card shown")
    check(not cards:Claim("UpgradeMaterial_Level3", 101), "a third card was hidden")
end)

test("a suppression no card claimed expires", function()
    local cards = fresh()
    cards:Suppress("SkinSciel_BikiniB", 1, 100)
    check(not cards:Claim("SkinSciel_BikiniB", 100 + cards.EXPIRY_S + 1), "a stale suppression hid a card")
    equal(cards.pending["SkinSciel_BikiniB"], nil, "the stale suppression was kept")
end)

test("only the item card classes are hooked", function()
    local cards = fresh()
    check(cards.IsCardClass("/Game/UI/Widgets/HUD_Exploration/Loot/WBP_Loot_Customization.WBP_Loot_Customization_C"),
          "customization card not hooked")
    check(cards.IsCardClass("/Game/Anywhere/WBP_Loot_Generic.WBP_Loot_Generic_C"), "generic card not hooked")
    check(not cards.IsCardClass("/Game/UI/Widgets/HUD_Exploration/Loot/WBP_Loot_PassiveEffect.WBP_Loot_PassiveEffect_C"),
          "passive effect card hooked")
    check(not cards.IsCardClass("/Game/UI/Widgets/HUD_Exploration/Loot/WBP_HUD_LootQueue.WBP_HUD_LootQueue_C"),
          "the queue itself counted as a card")
end)

test("pending suppressions are reported until claimed", function()
    local cards = fresh()
    check(not cards:HasPending(), "pending with nothing suppressed")
    cards:Suppress("SkinMaelle_Bikini", 1, 100)
    check(cards:HasPending(), "a suppression was not reported")
    cards:Claim("SkinMaelle_Bikini", 101)
    check(not cards:HasPending(), "still pending after its card was claimed")
end)

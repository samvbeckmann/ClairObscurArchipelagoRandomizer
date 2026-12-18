local GestralBeaches = require("Game.GestralBeaches")
---Inventory-related hooks
---@class InventoryHooks
local InventoryHooks = {}

local MONOCO_FOOT_TYPE = "Monoco Foot"
local GRADIENT_ATTACK_TYPE = "Gradient Attack"
local SKILL_UNLOCK_TYPE = "Skill Unlock"
local BARRIER_BREAKER = "Chainebum"

local LAST_STAND_ITEMS = {
    LastStandCritical = true, LastStandSpeed = true, LastStandPowerful = true,
    LastStandShell = true, SoloFighter = true,
}

---Register all inventory hooks
---@param hookManager HookManager
function InventoryHooks:Register(hookManager)

    hookManager:Register(
        "/Game/jRPGTemplate/Blueprints/Components/AC_jRPG_InventoryManager.AC_jRPG_InventoryManager_C:AddItemToInventory",
        function(context, ItemHardcodedName, Amount, _, _)
            if not Archipelago:IsInitialized() then return end

            local itemName = ItemHardcodedName:get():ToString()

            local is_lost_gestral = itemName == "LostGestral"
            local is_shop_item = Options:IsEnabled("shopsanity") and Utils.StringHelper.StartsWith(itemName, "Merchant (")
            local is_game_using_this_function = not RuntimeState:IsModCall("AddItemToInventory")
            local is_shuffled_cosmetic = Cosmetics:IsShuffled(itemName)

            if is_game_using_this_function then
                GradientDiagnostics:OnItemAdded(itemName, Data.type_by_internal_name)
            end

            -- Gear levels follow the progressive upgrades only: re-level when gear comes in
            -- (a pass over the whole inventory costs ~10 ms, too much for every consumable)
            if GearLevels:AffectsLevels(itemName, Data.type_by_internal_name) then
                GearLevels.dirty = true
            end
            if GearLevels:IsEnabled() and GearLevels.CATALYSTS[itemName] then
                Logger:info("Removing Chroma Catalyst: " .. itemName)
                LootCards:Suppress(itemName)
                context:get():RemoveItemFromInventory(FName(itemName), Amount:get(), false)
                return
            end

            -- A friendly Nevron's or Gestral's reward for a quest item is a check: the vanilla reward goes back
            if is_game_using_this_function and QuestRewards:OnGameGrant(itemName, Amount:get()) then
                return
            end

            -- Barrier Breaker is a normal weapon in the pool: the camp scene that gives it is undone
            if is_game_using_this_function and itemName == BARRIER_BREAKER then
                Logger:info("Blocking vanilla Barrier Breaker")
                LootCards:Suppress(itemName)
                local amount = Amount:get()
                ExecuteWithDelay(200, function()
                    ExecuteInGameThread(function() Inventory:RemoveItem(itemName, amount) end)
                end)
                return
            end

            -- Journals are kept: picking one up sends its check (and a journal on a beach is no beach prize)
            if is_game_using_this_function and
               Journals.IsCheck(itemName, Data.type_by_internal_name, Options:IsEnabled("journal_locations")) then
                Journals:OnPickup(itemName)
                return
            end

            -- Shuffled feet only come from Archipelago: battle drops are stripped, this catches any other grant
            local is_foot = Options:IsEnabled("shuffle_monoco_feet") and
                            Data.type_by_internal_name[itemName] == MONOCO_FOOT_TYPE
            -- Shuffled gradient attacks only come from Archipelago: the story and relationship levels grant them too
            local is_gradient = Options:IsEnabled("shuffle_gradient_attacks") and
                                Data.type_by_internal_name[itemName] == GRADIENT_ATTACK_TYPE
            -- Shuffled painter skills and Gustave's Memoire only come from Archipelago: the story grants them too
            local is_skill_unlock = Options:IsEnabled("shuffle_painter_skills") and
                                    Data.type_by_internal_name[itemName] == SKILL_UNLOCK_TYPE
            if is_game_using_this_function and (is_foot or is_gradient or is_skill_unlock) then
                local amount = Amount:get()
                Logger:info("Blocking vanilla " .. (is_foot and "Monoco foot" or is_gradient and "gradient attack"
                            or "skill unlock") .. ": " .. itemName)
                LootCards:Suppress(itemName)
                -- The item is not in the inventory yet while this hook runs
                ExecuteWithDelay(200, function()
                    ExecuteInGameThread(function() Inventory:RemoveItem(itemName, amount) end)
                end)
                return
            end

            if is_game_using_this_function and
               GestralBeaches.IsVanillaReward(ClientBP:GetLevelName(), Options.values.gestral_beach_rewards,
                                              Data.type_by_internal_name[itemName]) then
                GestralBeaches:TakeBack(itemName, Amount:get())
                return
            end

            if not is_lost_gestral and not LAST_STAND_ITEMS[itemName] and not is_shop_item and not is_shuffled_cosmetic then
                return
            end


            local invManager = context:get() ---@cast invManager UAC_jRPG_InventoryManager_C

            if is_shuffled_cosmetic then
                -- Shuffled outfits and hairstyles only come from Archipelago
                if is_game_using_this_function then
                    Logger:info("Blocking vanilla cosmetic: " .. itemName)
                    LootCards:Suppress(itemName)
                    invManager:RemoveItemFromInventory(FName(itemName), 1, false)
                end

            elseif is_lost_gestral then
                if Options:IsEnabled("gestral_shuffle") then
                    -- Remove gestral if shuffled
                    if is_game_using_this_function then
                        invManager:RemoveItemFromInventory(FName(itemName), 1, true)
                    else
                        Storage:Increment("gestral_found")
                    end
                else
                    Storage:Increment("gestral_found")
                end

                Storage:Update("InventoryHooks:AddItemToInventory - LostGestral")

            
            elseif is_shop_item then
                Archipelago:ForceSendLocationCheck(itemName)
                Storage:CheckMerchant(itemName, true)
                Storage:Update("Hook - AC_jRPG_InventoryManager_C:AddItemToInventory")

            --- Hidden Gestral Arena
            elseif is_game_using_this_function then
                Logger:info("Blocking vanilla arena reward: " .. itemName)
                LootCards:Suppress(itemName)
                invManager:RemoveItemFromInventory(FName(itemName), 1, false)
            end
        end,
        "Inventory - Add Item"
    )

    Logger:info("Inventory hooks registered")
end

return InventoryHooks
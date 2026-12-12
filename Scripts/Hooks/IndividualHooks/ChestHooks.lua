---Chest-related hooks
local PickupLooks = require("Game.PickupLooks")

---@class ChestHooks
local ChestHooks = {}


---Register all chest hooks
---@param hookManager HookManager Hook manager instance
function ChestHooks:Register(hookManager)

    -- When items are added from chest to inventory
    hookManager:Register(
        "/Game/Gameplay/GPE/Chests/BP_Chest_Regular.BP_Chest_Regular_C:AddItemsFromChestToInventory",
        self:OnItemAddedFromChestToInventory(),
        "Chest - Item Collection"
    )

    -- Set chest contents to zero (remove vanilla loot)
    hookManager:Register(
        "/Game/Gameplay/GPE/Chests/BP_Chest_Regular.BP_Chest_Regular_C:RollChestItems",
        self:OnRollItemsToRemove(),
        "Chest - Remove Vanilla Loot"
    )

    -- Update chest visual feedback
    hookManager:Register(
        "/Game/Gameplay/GPE/Chests/BP_Chest_Regular.BP_Chest_Regular_C:UpdateFeedbackParametersFromLoot",
        self:UpdateVisualFeedback(),
        "Chest - Update Visual Feedback"
    )

    Logger:info("Chest hooks registered")
end

function ChestHooks:OnItemAddedFromChestToInventory()
    return function(Context)
        if not Archipelago:IsInitialized() then return end

        local chest = Context:get() ---@type ABP_Chest_Regular_C
        local chestName = chest.ChestSetupHandle["RowName"]:ToString()

        
        if not Archipelago:IsInitialized() then
            Logger:warn("Loot checked while the mod is not Initialized, check lost (or in checked stuff in Storage): " .. chestName)
            return
        end


        Archipelago:SendLocationCheck(chestName)
    end
end

function ChestHooks:OnRollItemsToRemove()
    return function(_, _, itemsToLoot)
        if not Profiler.Track("chest roll: IsInitialized", Archipelago.IsInitialized, Archipelago) then return end

        local map = Profiler.Track("chest roll: get map", function() return itemsToLoot:get() end) ---@type TMap<FName, int32>
        Profiler.Track("chest roll: empty map", map.Empty, map)
    end
end

function ChestHooks:UpdateVisualFeedback()
    return function(self)
        if not Profiler.Track("chest look: IsConnected", Archipelago.IsConnected, Archipelago) then return end

        local chest = self:get() ---@type ABP_Chest_Regular_C

        -- Set right here, like the old green marker: nothing touches the pickup later, while a level may be loading
        Profiler.Track("chest look: Apply", PickupLooks.Apply, PickupLooks, chest)
    end
end

return ChestHooks
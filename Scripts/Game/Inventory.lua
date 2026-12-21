local Cached = require("Utils.Cached")
---@class Inventory
local Inventory = {}

local cachedManager = nil

---@return UAC_jRPG_InventoryManager_C | nil
function Inventory:GetInventoryManager()
    if cachedManager ~= nil and cachedManager:IsValid() then
        return cachedManager
    end
    
    local playerInventory = FindFirstOf(CONSTANTS.BLUEPRINT.INVENTORY_MANAGER) ---@cast playerInventory UAC_jRPG_InventoryManager_C

    if playerInventory ~= nil and playerInventory:IsValid() then
        cachedManager = playerInventory
        return playerInventory
    else
        Logger:error("Retrieving Inventory manager fails")
        return nil
    end
end

function Inventory:AddGold(amount)
    local playerInventory = self:GetInventoryManager()
    local reason = "Archipelago"
    
    local t0 = os.clock()
    Logger:callMethod(playerInventory, "ReceiveGold", amount, reason)
    Profiler.Report("UE ReceiveGold", t0)
end

---Current Chroma
---@return integer | nil
function Inventory:GetGold()
    local GI = Cached.First(CONSTANTS.BLUEPRINT.GI_CUSTOM) ---@cast GI UBP_jRPG_GI_Custom_C
    if GI == nil or not GI:IsValid() then
        Logger:error("Retrieving the game instance for gold fails")
        return nil
    end
    return GI.Gold
end

---Take `amount` Chroma away (the game refuses if there isn't enough)
---@param amount integer
function Inventory:SpendGold(amount)
    local playerInventory = self:GetInventoryManager()
    if playerInventory == nil then return end
    Logger:callMethod(playerInventory, "TrySpendGold", amount, "Archipelago", {})
end

--- TODO: Modify lootcontext
function Inventory:AddItem(itemName, amount, item_level)
    --- @class UAC_jRPG_InventoryManager_C
    local playerInventory = Inventory:GetInventoryManager()
    local level = item_level or 45
    if playerInventory == nil then
        return false
    end

    local name = FName(itemName)

    ---@class FS_LootContext
    --- It's the default level of pictos/weapon when looting. 99 is level 32 for example which is the max
    local lootContext = {
        EncounterLevel_3_FF609CBA4F19C630FF9FF0B543BB3BAB = level * 3
    }
    local returned = {}

    -- Logger:callMethod(playerInventory, "AddItemToInventory", name, amount, lootContext, returned)
    -- playerInventory:AddItemToInventory(name, amount, lootContext, returned)
    Logger:info("Adding item to inventory: " .. itemName .. " x" .. amount .. " with level " .. level .. "...")

    local t0 = os.clock()
    RuntimeState:AsModCall("AddItemToInventory", function()
        Logger:callMethod(playerInventory, "AddItemToInventory", name, amount, lootContext, returned)
    end)
    Profiler.Report("UE AddItemToInventory " .. itemName, t0)


    Logger:info("Item " .. itemName .. " added !")

    return true
end

function Inventory:RemoveItem(itemName, amount)
    --- @class UAC_jRPG_InventoryManager_C
    local playerInventory = Inventory:GetInventoryManager()
    if playerInventory ~= nil then
        local name = FName(itemName)
        -- playerInventory:RemoveItemFromInventory(name, amount, false)
        Logger:callMethod(playerInventory, "RemoveItemFromInventory", name, amount, false)
    end
end

function Inventory:HasItem(itemName)
    local GI = ClientBP:GetGameInstance()
    if GI == nil then return false end

    return GI:GetItemQuantityInInventory(FName(itemName)) > 0
end

function Inventory:GetAmountOfItem(itemName)
    local GI = ClientBP:GetGameInstance()
    if GI == nil then return false end

    return GI:GetItemQuantityInInventory(FName(itemName))
end

function Inventory:Adding999Recoat()
    Inventory:AddItem("Consumable_Respec", 999)
end

function Inventory:SetItemQuantity(item_name, amount)
    local current_amount = Inventory:GetAmountOfItem(item_name)
    if current_amount < 0 then
        return
    end

    if current_amount < amount then
        Inventory:AddItem(item_name, amount - current_amount)
    elseif current_amount > amount then
        Inventory:RemoveItem(item_name, current_amount - amount)
    end
end

function Inventory:RemoveConsumable()
    for _, consumable in ipairs(CONSTANTS.GAME.CONSUMABLE_ITEM) do
        Inventory:SetItemQuantity(consumable, 0)
    end
end

return Inventory
local Dump = require("Utils.TableHelpers").Dump
---Item Receiver
---Handles reception and processing of items from Archipelago
local CapacityHandler = require("Archipelago.Effects.CapacityHandler")
local TrapHandler = require("Archipelago.Effects.TrapHandler")

---@class ItemReceiver
local ItemReceiver = {}

ItemReceiver.HANDLERS_BY_TYPE = {
    ["Area"]                   = function(item) return ItemReceiver:HandleAreaItem(item) end,
    ["Character"]              = function(item) return ItemReceiver:HandleCharacterItem(item) end,
    ["Other"]                  = function(item) return ItemReceiver:HandleOtherItem(item) end,
    ["Exploration capacities"] = function(item) return CapacityHandler:Handle(item) end,
    ["Trap"]                   = function(item, index) return TrapHandler:Handle(item, index) end,
    ["Gear upgrade"]           = function(item) return ItemReceiver:HandleGearUpgrade(item) end,
}

ItemReceiver.INVENTORY_TYPES = {
    ["Picto"] = true, ["Weapon"] = true, ["Journal"] = true,
    ["Merchant Unlock"] = true, ["Quest item"] = true, ["Upgrade material"] = true,
    ["Outfit"] = true, ["Hairstyle"] = true, ["Monoco Foot"] = true,
    ["Gradient Attack"] = true, ["Skill Unlock"] = true,
}

ItemReceiver.LUMINA_ITEM = "Consumable_LuminaPoint"

---Receive and process an item from Archipelago
---@param item_data table Item data from AP
---@return boolean success True if item was processed successfully
function ItemReceiver:ReceiveItem(item_data)
    local local_item_data = Data.items_by_AP_name[item_data["name"]] ---@type ItemData

    if local_item_data == nil then
        Logger:error("Item data nil when receiving item: " .. Dump(item_data))
        return false
    end

    if local_item_data.internal_name == self.LUMINA_ITEM and Options.values.shared_lumina then
        return self:ShareLumina(local_item_data)
    end

    local handler_fn = self.HANDLERS_BY_TYPE[local_item_data.type]
    if handler_fn ~= nil then
        return handler_fn(local_item_data, item_data.index)
    end

    if Cosmetics.TYPES[local_item_data.type] then
        -- Deluxe Edition cosmetics need the Deluxe Edition: without it they are worth a Chroma Pack
        if Cosmetics:IsDeluxe(local_item_data.internal_name) and not Cosmetics:HasDeluxeEdition() then
            Logger:info(("No Deluxe Edition: %s received as a Chroma Pack"):format(local_item_data.name))
            return self:HandleOtherItem({ name = "Chroma Pack" })
        end
        Cosmetics:MarkReceived(local_item_data.internal_name)

        -- The starting looks come at once when a save starts: no "new outfit" popup for each of them
        if Cosmetics:IsStartingPiece(local_item_data.internal_name) then
            return Cosmetics:WithoutPopups(function()
                return self:AddToInventory(local_item_data)
            end)
        end

        local added = self:AddToInventory(local_item_data)
        if added and Options:IsEnabled("auto_equip_cosmetics") then
            Cosmetics:QueueEquip(local_item_data.internal_name)
        end
        return added
    end

    -- Anything else goes straight to the inventory
    return self:AddToInventory(local_item_data)
end

---@param local_item_data ItemData
---@return boolean success
function ItemReceiver:AddToInventory(local_item_data)
    local level = self:GetLevelItem(local_item_data.type)
    local quantity = self:GetQuantity(local_item_data)
    Logger:debug(("Item %q (type %s) sent to inventory as %s (x %s)")
        :format(local_item_data.name, local_item_data.type, local_item_data.internal_name, quantity))

    return Inventory:AddItem(local_item_data.internal_name, quantity, level)
end

---How much of an item to give
---@param local_item_data ItemData
---@return integer
function ItemReceiver:GetQuantity(local_item_data)
    local range = Archipelago.consumables[local_item_data.name]
    if range == nil then
        return local_item_data.quantity
    end

    return math.random(range[1], range[2])
end

---Shared Colours of Lumina: every character gets the points, nothing goes to the inventory
---@param local_item_data ItemData
---@return boolean success
function ItemReceiver:ShareLumina(local_item_data)
    local amount = self:GetQuantity(local_item_data)
    local raised = Characters:AddLuminaPoints(amount)

    if #raised == 0 then
        -- No character data to raise: keep the item rather than lose it
        Logger:warn(("Shared lumina: no character found, %d %s sent to the inventory instead")
            :format(amount, local_item_data.name))
        return Inventory:AddItem(local_item_data.internal_name, amount, self:GetLevelItem(local_item_data.type))
    end

    Logger:info(("Shared lumina: +%d Lumina points for %s"):format(amount, table.concat(raised, ", ")))
    return true
end

function ItemReceiver:HandleOtherItem(item_data)
    if item_data.name == "Chroma Pack" then
        local how_much_chroma = 0
        if Options.values.chroma_pack_type == 0 then
            how_much_chroma = Archipelago.chroma
        else
            local min = math.min(Options.values.min_chroma_pack, Options.values.max_chroma_pack)
            local max = math.max(Options.values.min_chroma_pack, Options.values.max_chroma_pack)
            how_much_chroma = math.random(min, max)
        end
        Inventory:AddGold(how_much_chroma)
    end

    return true
end

---Handle Area items (tickets)
---@param item_data ItemData
---@return boolean success
function ItemReceiver:HandleAreaItem(item_data)
    Storage:UnlockArea(item_data.internal_name)

    -- Handle specific area unlocks
    if item_data.name == "Area - Esquie's Nest" then
        Quests:SetObjectiveStatus("Main_GoldenPath", "6_EsquieNest", QUEST_STATUS.STARTED)
        Quests:SetObjectiveStatus("Main_ForcedCamps", "1_ForcedCamp_PostSpringMeadows", QUEST_STATUS.COMPLETED)
    elseif item_data.name == "Area - Stone Wave Cliffs" then
        Quests:SetObjectiveStatus("Main_ForcedCamps", "4_ForcedCamp_PostEsquieNest", QUEST_STATUS.COMPLETED)
    elseif item_data.name == "Area - Old Lumiere" then
        Quests:SetObjectiveStatus("Main_GoldenPath", "10_OldLumiere", QUEST_STATUS.STARTED)
    elseif item_data.name == "Area - The Monolith" then
        local axon_2__quest_status_completed = Quests:GetObjectiveStatus(CONSTANTS.QUEST.GOLDEN_PATH.QUEST_NAME, CONSTANTS.QUEST.GOLDEN_PATH.AXON_2) == QUEST_STATUS.COMPLETED
        local monolith_quest_status_not_started = Quests:GetObjectiveStatus(CONSTANTS.QUEST.GOLDEN_PATH.QUEST_NAME, CONSTANTS.QUEST.GOLDEN_PATH.ENTER_MONOLITH) == QUEST_STATUS.NOT_STARTED

        -- Debugging logs showed regression of quest 13 from completed to started if an axon was defeated after the paintress.
        -- Ensure quest status is correct when receiving monolith ticket
        if not axon_2__quest_status_completed or monolith_quest_status_not_started then
            Logger:info("Monolith ticket received: attempting to complete quest 12 and start quest 13")
            Quests:SetObjectiveStatus(CONSTANTS.QUEST.GOLDEN_PATH.QUEST_NAME, CONSTANTS.QUEST.GOLDEN_PATH.AXON_2, QUEST_STATUS.COMPLETED)
            Quests:SetObjectiveStatus(CONSTANTS.QUEST.GOLDEN_PATH.QUEST_NAME, CONSTANTS.QUEST.GOLDEN_PATH.ENTER_MONOLITH, QUEST_STATUS.STARTED)
        end
    elseif item_data.name == "Area - The Reacher" then
        Save:WriteFlagByName(CONSTANTS.NID.REACHER_LVL6_MAELLE, true)
    elseif item_data.name == "Area - Lumiere" then
        Quests:SetObjectiveStatus("Main_GoldenPath", "16_GoBackToLumiereAndDefeatRenoir", QUEST_STATUS.STARTED)
    end

    return true
end

---Handle Character items
---@param item_data ItemData
---@return boolean success
function ItemReceiver:HandleCharacterItem(item_data)
    local internal_name = item_data.internal_name
    Characters:EnableCharacter(internal_name)
    local ok = Storage:UnlockCharacter(internal_name)

    if not ok then Logger:error("ItemReceiver:HandleCharacterItem when trying to unlock " .. internal_name) end

    return true
end

---Progressive Weapon/Pictos Upgrade: the count is already known (ItemsHandler observes every received item)
---@param item_data ItemData
---@return boolean success
function ItemReceiver:HandleGearUpgrade(item_data)
    Logger:info(("%s received: weapons level %s, pictos level %s"):format(item_data.name,
        tostring(GearLevels:Level(GearLevels.WEAPON)), tostring(GearLevels:Level(GearLevels.PICTOS))))
    GearLevels.dirty = true
    return true
end

---Level a received weapon or picto is created at
---@param gear_type string items.json type
---@return integer level
function ItemReceiver:GetLevelItem(gear_type)
    local kind = GearLevels:KindOfType(gear_type)
    if kind == nil then return Archipelago.max_level_gear end
    -- Snapped again by GearLevels once it is in the inventory: the loot level is only approximate
    GearLevels.dirty = true
    return GearLevels:Level(kind) or Archipelago.max_level_gear
end

return ItemReceiver

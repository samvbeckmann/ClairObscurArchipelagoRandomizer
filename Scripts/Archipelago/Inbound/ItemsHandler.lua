---@class ItemDataInternal
---@field name string Human-readable item name
---@field id number Archipelago item ID

---@class ItemsHandler
---@field queue table<NetworkItem>
local ItemsHandler = {}

ItemsHandler.queue = {}

local ITEMS_PER_TICK = 5

---Handle a batch of items received from the AP server
---This is the main entry point called by the EventDispatcher
---Filters and processes each item, ensuring they haven't been received before
---@param items NetworkItem[] Array of items received from server
function ItemsHandler:Handle(items)
    -- Upgrade counts come from every received item, even ones the game save already holds
    Profiler.Measure(("GearLevels:Observe (%d items)"):format(#items), GearLevels.Observe, GearLevels, items,
        function(id) return ArchipelagoSystem:GetClient():GetItemName(id, self:GameName()) end)

    -- Don't process if player is in a state where they can't receive items
    if not Archipelago:CanReceiveItems() then
        Logger:info(("%d pending items (CanReceiveItems false)"):format(#items))
        Archipelago.waitingForSync = true
        return
    end

    self:Enqueue(items)
end

---Queue items, skipping any index already waiting: a resync resends every item, and an item queued
---twice would be given twice (new-game setup syncs again while the first batch is still queued)
---@param items NetworkItem[]
---@return integer added
function ItemsHandler:Enqueue(items)
    local queued = {}
    for _, item in ipairs(self.queue) do
        if item.index ~= nil then queued[item.index] = true end
    end

    local added = 0
    for _, item in ipairs(items) do
        if item.index == nil or not queued[item.index] then
            self.queue[#self.queue+1] = item
            added = added + 1
            if item.index ~= nil then queued[item.index] = true end
        end
    end
    return added
end
ItemsHandler.BATTLE_HOLD_MAX_S = 120

function ItemsHandler:Drain()
    -- A new save gets its setup first (it resets characters, takes back vanilla cosmetics...):
    -- items wait for it, so it cannot undo them
    if #self.queue == 0 or RuntimeState.needs_new_game_setup or not Archipelago:CanReceiveItems() then
        return  -- on garde la file, on réessaiera au tick suivant
    end

    -- Items granted mid-cutscene can lock it up (a gradient attack froze the intro): wait for its end
    if ClientBP:IsPlayingCinematic() then
        if not self.held_for_cutscene then
            self.held_for_cutscene = true
            Logger:info(("Holding %d received items until the cutscene ends"):format(#self.queue))
        end
        return
    end
    self.held_for_cutscene = false

    -- Items granted while a battle loads crashed UE4SS (Dec 12): they wait out a battle's start and end.
    -- A battle in progress takes them as before, however long it lasts. A transition reported for longer
    -- than BATTLE_HOLD_MAX_S is taken as stuck, and the items go through.
    local phase = Battle:Phase()
    local transition = phase == "loading" or phase == "ending"
    if transition and os.time() - (self.held_for_battle or os.time()) < self.BATTLE_HOLD_MAX_S then
        if not self.held_for_battle then
            self.held_for_battle = os.time()
            Logger:info(("Holding %d received items while the battle %s"):format(#self.queue,
                phase == "loading" and "loads" or "ends"))
        end
        return
    end
    if self.held_for_battle and transition then
        Logger:warn(("Battle still %s after %d s: granting the held items"):format(phase, self.BATTLE_HOLD_MAX_S))
    end
    self.held_for_battle = nil

    local t0 = os.clock()
    local io0, writes0 = Logger.io_ms, Logger.io_writes
    local names = {}

    for _ = 1, math.min(ITEMS_PER_TICK, #self.queue) do
        local item = table.remove(self.queue, 1)
        names[#names + 1] = tostring(item.item)
        self:ProcessItem(item)
    end

    -- No storage write here: the save hook writes it with lastSavedItemIndex, so the file stays
    -- in step with the game save (and a ~5-10 ms JSON write is skipped after every item)

    local ms = (os.clock() - t0) * 1000
    if ms >= Profiler.THRESHOLD_MS then
        Logger:warn(("[PERF] Drain: %.1f ms (log io %.1f ms in %d writes), items %s")
            :format(ms, Logger.io_ms - io0, Logger.io_writes - writes0, table.concat(names, ",")))
    end
end

---Process a single item from the server
---Validates the item hasn't been processed before, gets item data, and passes to Archipelago
---@param item NetworkItem The item to process
---@private
function ItemsHandler:ProcessItem(item)
    if not item.index or item.index <= Storage:Get("lastReceivedItemIndex") then
        return false
    end

    local itemData = Profiler.Measure("GetItemData", self.GetItemData, self, item.item)
    if not itemData then
        Logger:error("Item data is nil for item: " .. item.item)
        return false
    end
    itemData.index = item.index

    local received = Archipelago and Profiler.Measure("ReceiveItem " .. itemData.name, Archipelago.ReceiveItem, Archipelago, itemData)
    if received then
        Logger:info(string.format(
            "Received item: %s (%d) at index: %d for player: %d",
            itemData.name, item.item, item.index, item.player
        ))

        Storage:Set("lastReceivedItemIndex", item.index)
        return true
    end

    return false
end

---Convert an Archipelago item ID to internal item data
---Queries the AP server for the item name based on current game
---@param itemId number Archipelago item ID
---@return ItemDataInternal|nil itemData Item data with name and ID, or nil if not found
---@private
function ItemsHandler:GetItemData(itemId)
    local itemName = ArchipelagoSystem:GetClient():GetItemName(itemId, self:GameName())

    if not itemName then
        return nil
    end

    return {
        name = itemName,
        id = itemId
    }
end

---@return string
---@private
function ItemsHandler:GameName()
    self.gameName = self.gameName or ArchipelagoSystem:GetClient():GetPlayerInfo().game
    return self.gameName
end

---Forget items given since the last save the next sync will give them back (hopefully)
function ItemsHandler:RollbackToLastSave()
    self.queue = {}
    Storage:Set("lastReceivedItemIndex", Storage:Get("lastSavedItemIndex"))
    Storage:Update("ItemsHandler:RollbackToLastSave")
end

return ItemsHandler
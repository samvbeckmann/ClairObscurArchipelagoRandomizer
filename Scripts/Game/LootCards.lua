---Loot cards: the cards the HUD queues at the bottom of the screen for every item added.
---When the mod takes an item back (a vanilla minigame prize, a Chroma Catalyst...), the HUD still queues its
---card, sometimes long after the item was added (the beach minigames hold it until their results are done).
---Suppress marks the item, and its next card is removed as soon as the HUD queues it.

---@class LootCards
local LootCards = {}

LootCards.CLASS = "WBP_HUD_LootQueue_C"
LootCards.FUNCTION = "OnItemAdded"
---A suppression not claimed by a card within this many seconds is dropped
LootCards.EXPIRY_S = 120
LootCards.INSTALL_RETRY_MS = 5000
LootCards.HIDE_STEP_MS = 50
LootCards.HIDE_TRIES = 20

---Item name -> expiry times of its suppressions, oldest first
---@type table<string, number[]>
LootCards.pending = {}

---@param item string
---@param count integer|nil
---@param now number|nil seconds
function LootCards:Suppress(item, count, now)
    now = now or os.time()
    local list = self.pending[item] or {}
    for _ = 1, count or 1 do
        table.insert(list, now + self.EXPIRY_S)
    end
    self.pending[item] = list
end

---True, and the suppression used up, when the card of this item should be hidden
---@param item string|nil
---@param now number|nil seconds
---@return boolean
function LootCards:Claim(item, now)
    if item == nil then return false end
    local list = self.pending[item]
    if list == nil then return false end
    now = now or os.time()
    while list[1] ~= nil and list[1] < now do table.remove(list, 1) end
    local claimed = table.remove(list, 1) ~= nil
    if #list == 0 then self.pending[item] = nil end
    return claimed
end

---The item id of a generated item info, nil for the ones without (Chroma)
---@param info UBP_GeneratedItemInfo_Base_C
---@return string|nil
local function ItemIdOf(info)
    local ok, id = pcall(function() return info.ItemId:ToString() end)
    return ok and id or nil
end

---Cards waiting in the queue, by full name
---@param queue UWBP_HUD_LootQueue_C
---@return table<string, UCommonActivatableWidget>
local function QueuedCards(queue)
    local cards = {}
    queue.LootQueue.WidgetList:ForEach(function(_, element)
        local card = element:get()
        if card:IsValid() then cards[card:GetFullName()] = card end
    end)
    return cards
end

---Removes the card the queue adds after the snapshot; the hook runs before OnItemAdded builds it
---@param queue UWBP_HUD_LootQueue_C
---@param item string
function LootCards:HideNextCard(queue, item)
    local ok, before = pcall(QueuedCards, queue)
    if not ok then return end
    local tries = 0
    local function look()
        ExecuteInGameThread(function()
            if not queue:IsValid() then return end
            local listed, cards = pcall(QueuedCards, queue)
            for name, card in pairs(listed and cards or {}) do
                if not before[name] then
                    Logger:info("Hiding loot card of taken-back item: " .. item)
                    Logger:callMethod(queue.LootQueue, "RemoveWidget", card)
                    return
                end
            end
            tries = tries + 1
            if tries >= self.HIDE_TRIES then
                Logger:warn("Loot card of taken-back item " .. item .. " not found")
                return
            end
            ExecuteWithDelay(self.HIDE_STEP_MS, look)
        end)
    end
    ExecuteWithDelay(self.HIDE_STEP_MS, look)
end

---Hooks the loot queue once its class is loaded (it has no fixed path to hook at start)
---@param hookManager HookManager
function LootCards:Register(hookManager)
    local function install()
        local found, path = pcall(function()
            local queue = FindFirstOf(self.CLASS)
            if queue == nil or not queue:IsValid() then return nil end
            return queue:GetClass():GetFullName():match("(%S+)$")
        end)
        if not found or path == nil then
            ExecuteWithDelay(self.INSTALL_RETRY_MS, install)
            return
        end
        local ok, err = pcall(hookManager.Register, hookManager, path .. ":" .. self.FUNCTION,
            function(queue, info)
                local item = ItemIdOf(info:get())
                if self:Claim(item) then self:HideNextCard(queue:get(), item) end
            end,
            "LootCards - hide cards of taken-back items")
        if ok then
            Logger:info("Loot card hook installed on " .. path)
        else
            Logger:error("Loot card hook failed: " .. tostring(err))
        end
    end
    ExecuteWithDelay(self.INSTALL_RETRY_MS, install)
end

return LootCards

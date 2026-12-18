---Loot cards: the cards the HUD queues at the bottom of the screen for every item added.
---When the mod takes an item back (a vanilla minigame prize, a Chroma Catalyst...), the HUD still queues its
---card, sometimes long after the item was added (the beach minigames hold it until their results are done).
---Suppress marks the item, and its next card is hidden when it's filled in: every card class's SetItemData is
---hooked, so the card is caught however late it's built (the queue's own OnItemAdded hook never caught one).
---The game often fills the card in before the mod takes the item back (the inventory hook runs after the HUD
---has queued it), so the last card filled in for each item is kept a few seconds, and Suppress hides that one.

---@class LootCards
local LootCards = {}

LootCards.CLASS = "WBP_HUD_LootQueue_C"
LootCards.QUEUE_PATH = "/Game/UI/Widgets/HUD_Exploration/Loot/WBP_HUD_LootQueue.WBP_HUD_LootQueue_C"
LootCards.FUNCTION = "OnItemAdded"
LootCards.CARD_FUNCTION = "SetItemData"
---The card classes the HUD builds for an added item (WBP_Loot_PassiveEffect has no item)
LootCards.CARD_CLASSES = {
    "WBP_Loot_Customization", "WBP_Loot_Generic", "WBP_Loot_Currency", "WBP_Loot_Picto", "WBP_Loot_PictoCurrency",
    "WBP_Loot_PictoUpgrade", "WBP_Loot_Weapon", "WBP_Loot_WeaponCurrency", "WBP_Loot_WeaponUpgrade",
}
LootCards.COLLAPSED = 1
---A suppression not claimed by a card within this many seconds is dropped
LootCards.EXPIRY_S = 120
LootCards.INSTALL_RETRY_MS = 5000
LootCards.HIDE_STEP_MS = 50
LootCards.HIDE_TRIES = 20

---Item name -> expiry times of its suppressions, oldest first
---@type table<string, number[]>
LootCards.pending = {}
---Item name -> the last card filled in for it, while no suppression claimed it
---@type table<string, {card: any, at: number}>
LootCards.recent = {}
---A card filled in this many seconds before its item is taken back is still hidden
LootCards.RECENT_S = 5

---@param item string
---@param count integer|nil
---@param now number|nil seconds
function LootCards:Suppress(item, count, now)
    now = now or os.time()
    count = count or 1

    -- Its card may already be filled in: hide that one now
    local seen = self.recent[item]
    self.recent[item] = nil
    if seen and now - seen.at <= self.RECENT_S and self.IsLive(seen.card) then
        self:Hide(seen.card, item)
        count = count - 1
    end
    if count <= 0 then return end

    local list = self.pending[item] or {}
    for _ = 1, count do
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

---Called with each card as it's filled in: hides it if its item was taken back already, else keeps it a few
---seconds in case its item is taken back right after
---@param card any
---@param item string|nil
---@param now number|nil seconds
---@return boolean hidden
function LootCards:OnCardFilled(card, item, now)
    if item == nil then return false end
    if self:Claim(item, now) then
        self:Hide(card, item)
        return true
    end
    self.recent[item] = { card = card, at = now or os.time() }
    return false
end

---@param card any
---@return boolean
function LootCards.IsLive(card)
    local ok, valid = pcall(function() return card:IsValid() end)
    return ok and valid == true
end

---True when anything waits to be hidden
---@return boolean
function LootCards:HasPending()
    return next(self.pending) ~= nil
end

---Live HUD loot queues
---@return UWBP_HUD_LootQueue_C[]
local function LootQueues()
    local queues = {}
    for _, widget in ipairs(FindAllOf(LootCards.CLASS) or {}) do
        if widget:IsValid() and not widget:GetFullName():find("Default__", 1, true) then
            table.insert(queues, widget)
        end
    end
    return queues
end

---Removes a card from whichever queue holds it
---@param card UCommonActivatableWidget
---@return boolean removed
local function RemoveFromQueues(card)
    local name = card:GetFullName()
    for _, queue in ipairs(LootQueues()) do
        local found = nil
        pcall(function()
            queue.LootQueue.WidgetList:ForEach(function(_, element)
                local listed = element:get()
                if listed:IsValid() and listed:GetFullName() == name then found = listed end
            end)
        end)
        if found then
            Logger:callMethod(queue.LootQueue, "RemoveWidget", found)
            return true
        end
    end
    return false
end

---Hides a card: collapsed at once, then taken out of its queue so it doesn't hold the queue up
---@param card UCommonActivatableWidget
---@param item string
function LootCards:Hide(card, item)
    Logger:info("Hiding loot card of taken-back item: " .. item)
    pcall(function() card:SetVisibility(self.COLLAPSED) end)
    local tries = 0
    local function remove()
        ExecuteInGameThread(function()
            if not card:IsValid() then return end
            pcall(function() card:SetVisibility(self.COLLAPSED) end)
            local ok, removed = pcall(RemoveFromQueues, card)
            if ok and removed then return end
            tries = tries + 1
            if tries < self.HIDE_TRIES then ExecuteWithDelay(self.HIDE_STEP_MS, remove) end
        end)
    end
    ExecuteWithDelay(self.HIDE_STEP_MS, remove)
end

---The class path of a live widget, as RegisterHook wants it
---@param widget UObject
---@return string|nil
local function ClassPathOf(widget)
    local ok, path = pcall(function() return widget:GetClass():GetFullName():match("(%S+)$") end)
    return ok and path or nil
end

---True for the card classes whose SetItemData carries an item
---@param class_path string
---@return boolean
function LootCards.IsCardClass(class_path)
    local name = class_path:match("([^./]+)_C$")
    if name == nil then return false end
    for _, card in ipairs(LootCards.CARD_CLASSES) do
        if card == name then return true end
    end
    return false
end

---Hooks the loot queue, then each card class as soon as a card of it is seen in the queue.
---Card classes load only when their first card is built and their paths aren't known up front, so they
---are learned from live cards rather than searched for: polling for them crashed UE4SS on level changes.
---@param hookManager HookManager
function LootCards:Register(hookManager)
    local hooked = {}

    local function hide_if_claimed(widget, info)
        local item = ItemIdOf(info:get())
        Logger:debug("Loot card filled in for: " .. tostring(item))
        self:OnCardFilled(widget:get(), item)
    end

    local function learn(queue)
        if not (queue and queue:IsValid()) then return end
        pcall(function()
            queue.LootQueue.WidgetList:ForEach(function(_, element)
                local path = ClassPathOf(element:get())
                if path and not hooked[path] and self.IsCardClass(path) then
                    hooked[path] = true
                    if pcall(hookManager.Register, hookManager, path .. ":" .. self.CARD_FUNCTION, hide_if_claimed,
                             "LootCards - hide " .. path:match("([^.]+)$")) then
                        Logger:info("Loot card hook installed on " .. path)
                    end
                end
            end)
        end)
    end

    local function on_item_added(queue, info)
        if self:HasPending() then
            Logger:info("Loot card queued for: " .. tostring(ItemIdOf(info:get())))
        end
        -- The card is built after this call: look at the queue once it's there
        local widget = queue:get()
        ExecuteWithDelay(100, function() ExecuteInGameThread(function() learn(widget) end) end)
    end

    -- Registering only resolves the queue's function (no walk over every object); retried until the HUD has loaded
    local function install()
        local ok = pcall(hookManager.Register, hookManager, self.QUEUE_PATH .. ":" .. self.FUNCTION, on_item_added,
                         "LootCards - queued cards")
        if not ok or not hookManager.registeredHooks[self.QUEUE_PATH .. ":" .. self.FUNCTION] then
            ExecuteWithDelay(self.INSTALL_RETRY_MS, function() ExecuteInGameThread(install) end)
        end
    end
    ExecuteWithDelay(self.INSTALL_RETRY_MS, function() ExecuteInGameThread(install) end)
end

return LootCards

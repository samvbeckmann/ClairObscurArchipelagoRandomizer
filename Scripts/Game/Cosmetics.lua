local Dump = require("Utils.TableHelpers").Dump
local Cached = require("Utils.Cached")
---Outfits and hairstyles shuffled into the item pool (cosmetic_shuffle option)
---Only the cosmetics listed in the slot data are shuffled: the game must not give those on its own
---@class Cosmetics
---@field shuffled table<string, boolean> Internal names (SkinX_Y / FaceX_Y) shuffled in this seed
---@field received table<string, integer> Shuffled cosmetics received from Archipelago this session
---@field starting_looks table<string, {outfit: string, hairstyle: string}> Internal names, by game character id
local Cosmetics = {
    shuffled = {},
    received = {},
    starting_looks = {},
    pending = {},
}

---Seconds between tries to dress a character whose data isn't loaded yet
Cosmetics.RETRY_S = 30

---Seconds without a new cosmetic before dressing: a release sends hundreds of items, and dressing plus refreshing
---the party on every item tick crashed UE4SS (the next search for character data ran while the party was rebuilt)
Cosmetics.QUIET_S = 2

Cosmetics.TYPES = { ["Outfit"] = true, ["Hairstyle"] = true }

---Entitlement the game applies for the Deluxe Edition (EntitlementManager.AddedEntitlements in the save)
Cosmetics.DELUXE_ENTITLEMENT = "DeluxeEdition"
---Suffixes of the Deluxe Edition cosmetics (SkinX_Gommage, FaceX_Flowers...)
Cosmetics.DELUXE_SUFFIXES = { "_Flowers", "_FlowerSuit", "_Gommage", "_Clair", "_Obscur" }

---@type boolean|nil Cached once the Deluxe Edition is found (never cached as missing: it may not be loaded yet)
Cosmetics.has_deluxe = nil

---True for the paid Deluxe Edition cosmetics
---@param internal_name string
---@return boolean
function Cosmetics:IsDeluxe(internal_name)
    if not internal_name:match("^Skin") and not internal_name:match("^Face") then return false end
    for _, suffix in ipairs(self.DELUXE_SUFFIXES) do
        if internal_name:sub(-#suffix) == suffix then return true end
    end
    return false
end

---True if one of these entitlement names is the Deluxe Edition
---@param names string[]
---@return boolean
function Cosmetics:IsDeluxeEntitlementIn(names)
    for _, name in ipairs(names) do
        if name == self.DELUXE_ENTITLEMENT then return true end
    end
    return false
end

---Does the game have the Deluxe Edition? Asks the game's entitlement manager, then the entitlements it applied
---@return boolean
function Cosmetics:HasDeluxeEdition()
    if self.has_deluxe then return true end

    local GI = ClientBP:GetGameInstance()
    local manager = GI and GI.EntitlementManager
    if manager == nil or not manager:IsValid() then
        Logger:warn("Deluxe Edition check: no entitlement manager")
        return false
    end

    local ok, asked = pcall(function()
        return manager:HasAnyEntitlement({ FName(self.DELUXE_ENTITLEMENT) })
    end)

    local added = {}
    pcall(function()
        manager.AddedEntitlements:ForEach(function(_, element)
            table.insert(added, element:get():ToString())
        end)
    end)

    local found = (ok and asked == true) or self:IsDeluxeEntitlementIn(added)
    Logger:info(("Deluxe Edition check: HasAnyEntitlement=%s, applied=[%s] -> %s")
        :format(ok and tostring(asked) or ("error: " .. tostring(asked)), table.concat(added, ", "), tostring(found)))

    if found then self.has_deluxe = true end
    return found
end

---Build the set of shuffled cosmetics from the AP item names sent in the slot data
---@param ap_names string[]|nil `shuffled_cosmetics` from the slot data
---@param items_by_AP_name table<string, ItemData> Data.items_by_AP_name
function Cosmetics:Load(ap_names, items_by_AP_name)
    self.shuffled = {}

    for _, name in ipairs(ap_names or {}) do
        local item = items_by_AP_name[name]
        if item ~= nil and self.TYPES[item.type] then
            self.shuffled[item.internal_name] = true
        else
            Logger:warn("Unknown shuffled cosmetic in slot data: " .. tostring(name))
        end
    end
end

---True if the game must not give this item itself (it comes from Archipelago)
---@param internal_name string
---@return boolean
function Cosmetics:IsShuffled(internal_name)
    return self.shuffled[internal_name] == true
end

---Merchant rows that sell a shuffled cosmetic, so they can be removed from the shop
---@param rows table<integer, {row_name: string, item: string}> Rows of a merchant datatable
---@return string[] row_names
function Cosmetics:MerchantRowsToRemove(rows)
    local to_remove = {}
    for _, row in ipairs(rows) do
        if self:IsShuffled(row.item) then
            table.insert(to_remove, row.row_name)
        end
    end
    return to_remove
end

---Remember a cosmetic that came from Archipelago, so it is never taken back as a vanilla one
---@param internal_name string
function Cosmetics:MarkReceived(internal_name)
    self.received[internal_name] = (self.received[internal_name] or 0) + 1
end

---Shuffled cosmetics the game gave on its own (a new save starts with every default look), minus what
---Archipelago sent: how many of each to take back
---@param amount_of fun(internal_name: string): integer Quantity in the inventory
---@return table<string, integer> extras
function Cosmetics:ExtrasToRemove(amount_of)
    local extras = {}
    for internal_name in pairs(self.shuffled) do
        local extra = (amount_of(internal_name) or 0) - (self.received[internal_name] or 0)
        if extra > 0 then
            extras[internal_name] = extra
        end
    end
    return extras
end

---Build the starting look of each party member from the slot data
---@param looks table<string, {outfit: string, hairstyle: string}>|nil `starting_looks`, by AP character name and item name
---@param items_by_AP_name table<string, ItemData> Data.items_by_AP_name
---@param characters CharacterEntry[] CONSTANTS.CHARACTERS.ALL
function Cosmetics:LoadStartingLooks(looks, items_by_AP_name, characters)
    self.starting_looks = {}

    for _, character in ipairs(characters) do
        local look = (looks or {})[character.ap]
        if look ~= nil then
            local outfit = items_by_AP_name[look.outfit or ""]
            local hairstyle = items_by_AP_name[look.hairstyle or ""]
            if outfit ~= nil and hairstyle ~= nil and outfit.type == "Outfit" and hairstyle.type == "Hairstyle" then
                self.starting_looks[character.id] = { outfit = outfit.internal_name, hairstyle = hairstyle.internal_name }
            else
                Logger:warn("Unknown starting look for " .. character.ap .. ": " .. Dump(look))
            end
        end
    end
end

---True if this cosmetic is part of a party member's starting look
---@param internal_name string
---@return boolean
function Cosmetics:IsStartingPiece(internal_name)
    for _, look in pairs(self.starting_looks) do
        if look.outfit == internal_name or look.hairstyle == internal_name then return true end
    end
    return false
end

---Live HUD loot queues (the cards at the bottom of the screen for every item added)
---@return UWBP_HUD_LootQueue_C[]
local function LootQueues()
    local queues = {}
    for _, widget in ipairs(FindAllOf("WBP_HUD_LootQueue_C") or {}) do
        if widget:IsValid() and not widget:GetFullName():find("Default__", 1, true) then
            table.insert(queues, widget)
        end
    end
    return queues
end

---Cards waiting in a loot queue, by full name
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

---The names of the loot cards queued now, in every queue, to hide the ones added after it with HideNewPopups
---@return table<string, boolean>
function Cosmetics:SnapshotPopups()
    local snapshot = {}
    for _, queue in ipairs(LootQueues()) do
        local ok, cards = pcall(QueuedCards, queue)
        for name in pairs(ok and cards or {}) do snapshot[name] = true end
    end
    return snapshot
end

---Removes the loot cards queued since the snapshot, in every queue (a queue may be created after it)
---(the HUD queues a card as soon as an item is added, and cannot be told to skip one)
---@param snapshot table<string, boolean> from SnapshotPopups
---@param limit integer|nil hide at most this many
---@return integer hidden
function Cosmetics:HideNewPopups(snapshot, limit)
    local hidden = 0
    for _, queue in ipairs(LootQueues()) do
        local ok, cards = pcall(QueuedCards, queue)
        for name, card in pairs(ok and cards or {}) do
            if limit ~= nil and hidden >= limit then return hidden end
            if not snapshot[name] then
                Logger:info("Hiding loot card: " .. name)
                Logger:callMethod(queue.LootQueue, "RemoveWidget", card)
                snapshot[name] = true
                hidden = hidden + 1
            end
        end
    end
    return hidden
end

---Run fn without the loot cards of the items it adds
---@generic T
---@param fn fun(): T
---@return T
function Cosmetics:WithoutPopups(fn)
    local snapshot = self:SnapshotPopups()
    local ok, result = pcall(fn)
    self:HideNewPopups(snapshot)
    if not ok then error(result) end
    return result
end

---New save: take back the shuffled cosmetics the game handed out, then dress the party in their starting looks
function Cosmetics:SetUpNewGame()
    local extras = self:ExtrasToRemove(function(internal_name)
        return tonumber(Inventory:GetAmountOfItem(internal_name)) or 0
    end)
    for internal_name, amount in pairs(extras) do
        Logger:info(("Taking back vanilla cosmetic: %s x%d"):format(internal_name, amount))
        Inventory:RemoveItem(internal_name, amount)
    end

    if next(self.starting_looks) == nil then return end

    local pieces_by_id = {}
    for id, look in pairs(self.starting_looks) do
        pieces_by_id[id] = { look.outfit, look.hairstyle }
        for _, internal_name in ipairs(pieces_by_id[id]) do
            -- Shuffled pieces are start inventory, sent by Archipelago: the others are given here
            if not self:IsShuffled(internal_name) and not Inventory:HasItem(internal_name) then
                self:WithoutPopups(function() return Inventory:AddItem(internal_name, 1, 1) end)
            end
            Logger:info(("Starting look of %s: %s"):format(id, internal_name))
        end
    end
    self:Dress(pieces_by_id)
end

---Fields of CharacterCustomizationItemData, the outfit and hairstyle names the game writes in the save
Cosmetics.SAVED_FIELDS = {
    Skin = "CharacterSkin_4_D6F8B7E048CBA86E677340839167C4FA",
    Face = "CharacterFace_6_069193A2473BA2E48EDF77841A8F3AFD",
}

---Set the look the game saves: ApplyCharacterCustomizationItem only changes the one on screen, so without this
---the character is back in their previous look when the save is loaded
---@param char UBP_CharacterData_C
---@param internal_name string
---@return boolean saved
function Cosmetics:SetSavedLook(char, internal_name)
    local field = self.SAVED_FIELDS[internal_name:sub(1, 4)]
    if field == nil then
        Logger:warn("Not an outfit or hairstyle: " .. internal_name)
        return false
    end
    local ok, result = pcall(function()
        char.CharacterCustomizationItemData[field] = FName(internal_name)
        return char.CharacterCustomizationItemData[field]:ToString()
    end)
    if ok and result:lower() == internal_name:lower() then return true end  -- the game's names ignore case
    Logger:error(("Saved look not set to %s: %s"):format(internal_name, tostring(result)))
    return false
end

---Put these pieces on their characters and refresh the one on screen
---@param pieces_by_id table<string, string[]> Internal names, by game character id
---@return table<string, string[]> missing The pieces of characters whose data wasn't found
function Cosmetics:Dress(pieces_by_id)
    local missing = {}
    for id, pieces in pairs(pieces_by_id) do missing[id] = pieces end

    local char_data = Characters:GetAllData()
    for _, char in ipairs(char_data) do
        local id = char.HardcodedNameID:ToString()
        for _, internal_name in ipairs(pieces_by_id[id] or {}) do
            Logger:callMethod(char, "ApplyCharacterCustomizationItem", FName(internal_name))
            self:SetSavedLook(char, internal_name)
        end
        missing[id] = nil
    end

    -- The character data changed, but the character on screen keeps its old look until refreshed
    local world_character = Cached.First(CONSTANTS.BLUEPRINT.CHARACTER_WORLD) ---@cast world_character ABP_jRPG_Character_World_C
    if world_character ~= nil and world_character:IsValid() then
        Logger:callMethod(world_character, "ForceRefreshCharacterAndCompanions")
    else
        Logger:warn("Dressing characters: no world character to refresh")
    end
    return missing
end

---The game id of the character an outfit (SkinX_...) or hairstyle (FaceX_...) belongs to
---@param internal_name string
---@param characters CharacterEntry[] CONSTANTS.CHARACTERS.ALL
---@return string|nil
function Cosmetics:CharacterIdFor(internal_name, characters)
    local who = internal_name:match("^Skin(%a+)_") or internal_name:match("^Face(%a+)_")
    for _, character in ipairs(characters) do
        if character.ap == who then return character.id end
    end
    return nil
end

---Put this cosmetic on its character at the next chance (auto_equip_cosmetics)
---@param internal_name string
---@param now number|nil seconds (os.clock)
function Cosmetics:QueueEquip(internal_name, now)
    table.insert(self.pending, internal_name)
    self.retry_at = nil
    self.last_queued = now or os.clock()
end

---Group queued pieces by character; a later piece of the same kind replaces an earlier one
---@param pending string[]
---@param characters CharacterEntry[]
---@return table<string, string[]> pieces_by_id
function Cosmetics:GroupPending(pending, characters)
    local by_id, slot_of = {}, {}
    for _, internal_name in ipairs(pending) do
        local id = self:CharacterIdFor(internal_name, characters)
        if id == nil then
            Logger:warn("Auto-equip: no character for " .. internal_name)
        else
            by_id[id] = by_id[id] or {}
            local key = id .. internal_name:sub(1, 4)
            if slot_of[key] then
                by_id[id][slot_of[key]] = internal_name
            else
                table.insert(by_id[id], internal_name)
                slot_of[key] = #by_id[id]
            end
        end
    end
    return by_id
end

---Dress the queued cosmetics once out of battle (called from the item loop)
---@param now number|nil os.clock(), for tests
function Cosmetics:Tick(now)
    if #self.pending == 0 then return end
    now = now or os.clock()
    if self.retry_at ~= nil and now < self.retry_at then return end
    if self.last_queued ~= nil and now - self.last_queued < self.QUIET_S then return end
    if Battle:InBattle() then return end

    local by_id = self:GroupPending(self.pending, CONSTANTS.CHARACTERS.ALL)
    self.pending = {}
    for id, pieces in pairs(by_id) do
        Logger:info(("Auto-equip %s: %s"):format(id, table.concat(pieces, ", ")))
    end

    -- A character who hasn't joined yet may have no data: try again later
    for _, pieces in pairs(self:Dress(by_id)) do
        for _, internal_name in ipairs(pieces) do table.insert(self.pending, internal_name) end
    end
    self.retry_at = #self.pending > 0 and now + self.RETRY_S or nil
end

---How many cosmetics are shuffled
---@return integer
function Cosmetics:Count()
    local count = 0
    for _ in pairs(self.shuffled) do count = count + 1 end
    return count
end

return Cosmetics

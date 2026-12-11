---Expedition journals
---With the journal_locations option on, picking up a journal sends its check (named after the journal's
---internal name). The journal itself is kept. Journals picked up while disconnected, or before the option
---was known, are caught by a sync on connect, which reads the inventory.

---@class Journals
local Journals = {}

Journals.TYPE = "Journal"

---Journals sent this session, so a sync doesn't resend them
---@type table<string, boolean>
Journals.sent = {}

---True when the option is on and the item is a journal
---@param item string internal name
---@param type_by_internal_name table<string, string>
---@param enabled boolean
---@return boolean
function Journals.IsCheck(item, type_by_internal_name, enabled)
    return enabled and type_by_internal_name[item] == Journals.TYPE
end

---The journals to send, given what the inventory holds and what was sent
---@param journals string[] every journal internal name
---@param has fun(item: string): boolean
---@param sent table<string, boolean>
---@return string[]
function Journals.ToSend(journals, has, sent)
    local result = {}
    for _, item in ipairs(journals) do
        if not sent[item] and has(item) then table.insert(result, item) end
    end
    return result
end

---Every journal internal name in the data
---@return string[]
function Journals.All()
    local result = {}
    for internal, item_type in pairs(Data.type_by_internal_name) do
        if item_type == Journals.TYPE then table.insert(result, internal) end
    end
    table.sort(result)
    return result
end

function Journals:Send(item)
    self.sent[item] = true
    Archipelago:SendLocationCheck(item)
end

---Called when the game adds a journal to the inventory
---@param item string
function Journals:OnPickup(item)
    if not Archipelago:IsConnected() then return end
    Logger:info("Journal picked up: " .. item)
    self:Send(item)
end

---Sends every journal in the inventory that wasn't sent yet
function Journals:Sync()
    if not Archipelago:IsConnected() or not Options:IsEnabled("journal_locations") then return end
    for _, item in ipairs(self.ToSend(self.All(), function(name) return Inventory:HasItem(name) end, self.sent)) do
        self:Send(item)
    end
end

return Journals

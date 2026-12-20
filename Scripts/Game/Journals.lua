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

---Journals the game gives in a story scene that an out-of-order run can skip: Expedition 58 comes in the
---forced camp after Old Lumiere (DA_GA_SQT_Camp_PostOldLumiere), which doesn't play once later story camps
---have. They're given when the story step they follow completes, or on connect if it already has.
---quest step -> { quest, journal }
Journals.STORY = {
    ["10_OldLumiere"] = { quest = "Main_GoldenPath", journal = "Journal_Exp58" },
}

---Gives a story journal the game skipped. Picking it up goes through the inventory hook only when the game adds
---it, so the check is sent here.
---@param journal string
function Journals:GiveStoryJournal(journal)
    if Inventory:HasItem(journal) then return end
    Logger:info("Giving story journal the game skipped: " .. journal)
    Inventory:AddItem(journal, 1)
    if Archipelago:IsConnected() and Options:IsEnabled("journal_locations") then self:Send(journal) end
end

---Seconds between tries while a cutscene plays (items given mid-cutscene can lock it up)
Journals.STORY_WAIT_MS = 1000

---Gives a story journal once no cutscene plays and items can be received
---@param journal string
function Journals:GiveStoryJournalWhenFree(journal)
    ExecuteWithDelay(self.STORY_WAIT_MS, function()
        local busy = ClientBP:IsPlayingCinematic() or not Archipelago:CanReceiveItems()
        if busy then return self:GiveStoryJournalWhenFree(journal) end
        local ok, err = pcall(self.GiveStoryJournal, self, journal)
        if not ok then Logger:error("Story journal failed: " .. tostring(err)) end
    end)
end

---A quest step changed
---@param objective string
---@param completed boolean
function Journals:OnObjective(objective, completed)
    local story = self.STORY[objective]
    if story == nil or not completed then return end
    self:GiveStoryJournalWhenFree(story.journal)
end

---Gives the story journals whose step is already complete
function Journals:GiveSkippedStoryJournals()
    for objective, story in pairs(self.STORY) do
        if Quests:GetObjectiveStatus(story.quest, objective) == QUEST_STATUS.COMPLETED then
            self:GiveStoryJournalWhenFree(story.journal)
        end
    end
end

---Sends every journal in the inventory that wasn't sent yet
function Journals:Sync()
    pcall(self.GiveSkippedStoryJournals, self)
    if not Archipelago:IsConnected() or not Options:IsEnabled("journal_locations") then return end
    for _, item in ipairs(self.ToSend(self.All(), function(name) return Inventory:HasItem(name) end, self.sent)) do
        self:Send(item)
    end
end

return Journals

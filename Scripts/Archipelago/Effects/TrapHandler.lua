---Trap Handler
---Handles trap items from Archipelago

---@class TrapHandler
local TrapHandler = {}

---Share of the current Chroma the Gold Tax Trap takes when the slot data doesn't say (gold_tax_percent)
TrapHandler.GOLD_TAX_PERCENT = 20

---Storage key holding the battle traps not applied yet
TrapHandler.STORAGE_KEY = "pending_battle_traps"

---What each battle trap says once it has gone off
TrapHandler.APPLIED_MESSAGES = {
    ["Exhaustion Trap"] = "Exhaustion Trap! Your party's AP is gone",
    ["Ambush Trap"] = "Ambush Trap! Your party's HP is halved",
}

---Traps that only work in a battle: they wait for the next one (or apply in the current one)
TrapHandler.BATTLE_TRAPS = {
    ["Exhaustion Trap"] = true,
    ["Ambush Trap"] = true,
}

TrapHandler.POLL_MS = 1000
---Polls in a row the battle must be "ready" before a battle trap goes off, so the intro has settled
TrapHandler.READY_POLLS = 2

---@class PendingTrap
---@field name string
---@field index integer|nil item index, so a trap the server sends again isn't queued twice

---Battle traps received and not applied yet, in order. Kept in storage too, so a restart doesn't lose them.
---@type PendingTrap[]
TrapHandler.pending = {}
TrapHandler.polling = false

---Show a message in the in-game Archipelago log. Never lets a UI failure break a trap.
---@param message string
function TrapHandler:Notify(message)
    Logger:info("[TRAP] " .. message)
    local ok, err = pcall(function() ClientBP:PushToLogger(message) end)
    if not ok then Logger:warn("Trap message not shown: " .. tostring(err)) end
end

---1234567 -> "1,234,567"
---@param n integer
---@return string
function TrapHandler.FormatNumber(n)
    local s = tostring(math.floor(n))
    local sign, digits = s:match("^(-?)(%d+)$")
    if not digits then return s end
    digits = digits:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
    return sign .. digits
end

---Gold Tax share from the slot data, or the default
---@return integer
function TrapHandler:GoldTaxPercent()
    local percent = Options and rawget(Options.values, "gold_tax_percent")
    if type(percent) ~= "number" then return self.GOLD_TAX_PERCENT end
    return percent
end

---Handle trap item
---@param item_data ItemData
---@param index integer|nil the item's index in the received items
---@return boolean success
function TrapHandler:Handle(item_data, index)
    Logger:info("Trap activated: " .. item_data.name)

    local name = item_data.name
    if name == "Feet Trap" then
        ClientBP:FeetTrap()
    elseif name == "Gold Tax Trap" then
        self:GoldTax()
    elseif self.BATTLE_TRAPS[name] then
        self:QueueBattleTrap(name, index)
    else
        Logger:warn("Unknown trap: " .. name)
    end

    return true
end

---How much Chroma the Gold Tax takes out of `gold`
---@param gold integer
---@param percent integer
---@return integer
function TrapHandler.GoldTaxAmount(gold, percent)
    if gold == nil or gold <= 0 then return 0 end
    return math.floor(gold * percent / 100)
end

function TrapHandler:GoldTax()
    local gold = Inventory:GetGold()
    local percent = self:GoldTaxPercent()
    local amount = self.GoldTaxAmount(gold, percent)
    if amount <= 0 then
        Logger:info("Gold Tax: nothing to take (" .. tostring(gold) .. " Chroma)")
        self:Notify("Gold Tax Trap! You had no Chroma to take")
        return
    end
    Inventory:SpendGold(amount)
    Logger:info(("Gold Tax: took %d of %d Chroma (%d%%)"):format(amount, gold, percent))
    self:Notify(("Gold Tax Trap! You lost %s Chroma"):format(self.FormatNumber(amount)))
end

---Write the pending battle traps to storage (written to disk with the next game save)
function TrapHandler:Persist()
    if not Storage then return end
    local copy = {}
    for i, trap in ipairs(self.pending) do copy[i] = { name = trap.name, index = trap.index } end
    Storage:Set(self.STORAGE_KEY, copy)
    Storage:Update("TrapHandler - pending battle traps")
end

---Start watching for a battle if nothing is watching yet
---@param announce boolean say the traps wait for the next battle when none is going on
function TrapHandler:StartPolling(announce)
    if self.polling or #self.pending == 0 then return end
    self.polling = true
    self:Poll(0, announce)
end

---Queue a battle trap and start watching for a battle if nothing is watching yet
---@param name string
---@param index integer|nil
function TrapHandler:QueueBattleTrap(name, index)
    if index ~= nil then
        for _, trap in ipairs(self.pending) do
            if trap.index == index then
                Logger:info(("%s (item %d) is already pending"):format(name, index))
                return
            end
        end
    end
    table.insert(self.pending, { name = name, index = index })
    self:Persist()
    Logger:info(name .. " waits for a battle (" .. #self.pending .. " pending)")
    if self.polling then
        self:Notify(name .. "! It strikes in your next battle")
    else
        self:StartPolling(true)
    end
end

---Battle traps from the save to keep: those received up to the last game save.
---Anything after it comes again from the server, as every item after the last save does.
---@param stored any
---@param lastSaved integer
---@return PendingTrap[]
function TrapHandler.TrapsToResume(stored, lastSaved)
    local kept = {}
    if type(stored) ~= "table" then return kept end
    for _, trap in ipairs(stored) do
        if type(trap) == "table" and TrapHandler.BATTLE_TRAPS[trap.name]
            and (trap.index == nil or trap.index <= lastSaved) then
            table.insert(kept, { name = trap.name, index = trap.index })
        end
    end
    return kept
end

---After the storage is loaded: take back the battle traps that were waiting when the game closed
function TrapHandler:Resume()
    local stored = Storage:Get(self.STORAGE_KEY)
    local kept = self.TrapsToResume(stored, Storage:Get("lastSavedItemIndex") or -1)
    self.pending = kept
    if type(stored) ~= "table" or #kept ~= #stored then self:Persist() end
    if #kept == 0 then return end

    Logger:info(("%d battle trap(s) carried over from the last session"):format(#kept))
    self:Notify(("%d trap(s) from your last session strike in your next battle"):format(#kept))
    self:StartPolling(false)
end

---Apply the pending battle traps once a battle has been ready for READY_POLLS polls, else check again later
---@param readyPolls integer
---@param announce boolean|nil on the first poll, say the traps wait when no battle is going on
function TrapHandler:Poll(readyPolls, announce)
    local phase = Battle:Phase()
    readyPolls = phase == "ready" and readyPolls + 1 or 0

    if announce and phase ~= "ready" then
        for _, trap in ipairs(self.pending) do
            self:Notify(trap.name .. "! It strikes in your next battle")
        end
    end

    if readyPolls >= self.READY_POLLS then
        local traps = self.pending
        self.pending = {}
        self.polling = false
        for _, trap in ipairs(traps) do
            self:ApplyBattleTrap(trap.name)
        end
        self:Persist()
        return
    end

    ExecuteWithDelay(self.POLL_MS, function()
        ExecuteInGameThread(function()
            local ok, err = pcall(self.Poll, self, readyPolls)
            if not ok then
                Logger:error("Battle trap poll failed: " .. tostring(err))
                self.polling = false
            end
        end)
    end)
end

---HP a character is left with after an Ambush: half, rounded down, never killing them. The dead stay dead.
---@param hp number
---@return number
function TrapHandler.AmbushHP(hp)
    if hp <= 0 then return hp end
    return math.max(1, math.floor(hp / 2))
end

---@param name string
function TrapHandler:ApplyBattleTrap(name)
    local stats = Battle:PartyStats()
    if #stats == 0 then
        Logger:warn(name .. ": no party member found in the battle")
        return
    end

    for _, stat in ipairs(stats) do
        local ok, err = pcall(function()
            if name == "Exhaustion Trap" then
                stat:SetAP(0, 0)
            elseif name == "Ambush Trap" then
                local hp = stat.CurrentHP
                local new_hp = self.AmbushHP(hp)
                if new_hp ~= hp then stat:SetHP(new_hp) end
            end
        end)
        if not ok then Logger:error(name .. " failed on a party member: " .. tostring(err)) end
    end
    Logger:info(("%s applied to %d party members"):format(name, #stats))
    self:Notify(self.APPLIED_MESSAGES[name] or (name .. "!"))
end

return TrapHandler

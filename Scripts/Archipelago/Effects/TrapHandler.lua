---Trap Handler
---Handles trap items from Archipelago

---@class TrapHandler
local TrapHandler = {}

---Share of the current Chroma the Gold Tax Trap takes
TrapHandler.GOLD_TAX_PERCENT = 20

---Traps that only work in a battle: they wait for the next one (or apply in the current one)
TrapHandler.BATTLE_TRAPS = {
    ["Exhaustion Trap"] = true,
    ["Ambush Trap"] = true,
}

TrapHandler.POLL_MS = 1000
---Polls in a row the battle must be "ready" before a battle trap goes off, so the intro has settled
TrapHandler.READY_POLLS = 2

---Battle traps received and not applied yet, in order
---@type string[]
TrapHandler.pending = {}
TrapHandler.polling = false

---Handle trap item
---@param item_data ItemData
---@return boolean success
function TrapHandler:Handle(item_data)
    Logger:info("Trap activated: " .. item_data.name)

    local name = item_data.name
    if name == "Feet Trap" then
        ClientBP:FeetTrap()
    elseif name == "Gold Tax Trap" then
        self:GoldTax()
    elseif self.BATTLE_TRAPS[name] then
        self:QueueBattleTrap(name)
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
    local amount = self.GoldTaxAmount(gold, self.GOLD_TAX_PERCENT)
    if amount <= 0 then
        Logger:info("Gold Tax: nothing to take (" .. tostring(gold) .. " Chroma)")
        return
    end
    Inventory:SpendGold(amount)
    Logger:info(("Gold Tax: took %d of %d Chroma"):format(amount, gold))
end

---Queue a battle trap and start watching for a battle if nothing is watching yet
---@param name string
function TrapHandler:QueueBattleTrap(name)
    table.insert(self.pending, name)
    Logger:info(name .. " waits for a battle (" .. #self.pending .. " pending)")
    if not self.polling then
        self.polling = true
        self:Poll(0)
    end
end

---Apply the pending battle traps once a battle has been ready for READY_POLLS polls, else check again later
---@param readyPolls integer
function TrapHandler:Poll(readyPolls)
    local phase = Battle:Phase()
    readyPolls = phase == "ready" and readyPolls + 1 or 0

    if readyPolls >= self.READY_POLLS then
        local traps = self.pending
        self.pending = {}
        self.polling = false
        for _, name in ipairs(traps) do
            self:ApplyBattleTrap(name)
        end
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
end

return TrapHandler

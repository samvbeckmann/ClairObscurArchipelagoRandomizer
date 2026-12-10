local Runner = require("runner")
local TrapHandler = require("Archipelago.Effects.TrapHandler")

local test, equal = Runner.test, Runner.equal

---Fake battle stats: records SetAP and SetHP the way the game component would apply them
local function FakeStat(hp, ap)
    local stat = { CurrentHP = hp, CurrentAP = ap }
    function stat:SetAP(value) self.CurrentAP = value end
    function stat:SetHP(value) self.CurrentHP = value end
    return stat
end

---Swap the globals the trap handler uses, run fn, put them back.
---`phases` is the battle phase each poll sees, the last one repeating.
local function WithGame(state, fn)
    local saved = {}
    local names = { "Battle", "Inventory", "ClientBP", "ExecuteWithDelay", "ExecuteInGameThread", "Storage", "Options" }
    for _, name in ipairs(names) do
        saved[name] = { value = _G[name] }
    end
    local polls = 0
    _G.Battle = {
        Phase = function()
            polls = polls + 1
            return state.phases[math.min(polls, #state.phases)]
        end,
        PartyStats = function() return state.stats or {} end,
    }
    _G.Inventory = {
        GetGold = function() return state.gold end,
        SpendGold = function(_, amount) state.spent = (state.spent or 0) + amount end,
    }
    state.messages = {}
    _G.ClientBP = {
        FeetTrap = function() state.feet = true end,
        PushToLogger = function(_, message) table.insert(state.messages, message) end,
    }
    state.storage = state.storage or {}
    state.storage.lastSavedItemIndex = state.storage.lastSavedItemIndex or -1
    _G.Storage = {
        Get = function(_, key) return state.storage[key] end,
        Set = function(_, key, value) state.storage[key] = value; return true end,
        Update = function() state.storageDirty = true end,
    }
    _G.Options = { values = { gold_tax_percent = state.goldTaxPercent } }
    -- Delays run straight away, up to a limit so a battle that never comes doesn't loop forever
    state.delays = 0
    _G.ExecuteWithDelay = function(_, callback)
        state.delays = state.delays + 1
        if state.delays <= (state.maxDelays or 20) then callback() end
    end
    _G.ExecuteInGameThread = function(callback) callback() end
    TrapHandler.pending = {}
    TrapHandler.polling = false

    local ok, err = pcall(fn, state)
    for name, entry in pairs(saved) do _G[name] = entry.value end
    TrapHandler.pending = {}
    TrapHandler.polling = false
    if not ok then error(err, 0) end
end

local function Trap(name) return { name = name, internal_name = name, type = "Trap" } end


test("gold tax takes a fifth of the Chroma, rounded down", function()
    equal(TrapHandler.GoldTaxAmount(1000, 20), 200)
    equal(TrapHandler.GoldTaxAmount(999, 20), 199)
    equal(TrapHandler.GoldTaxAmount(4, 20), 0)
    equal(TrapHandler.GoldTaxAmount(0, 20), 0)
    equal(TrapHandler.GoldTaxAmount(nil, 20), 0)
end)

test("gold tax trap spends the tax", function()
    WithGame({ gold = 1500, phases = { "none" } }, function(state)
        TrapHandler:Handle(Trap("Gold Tax Trap"))
        equal(state.spent, 300)
    end)
end)

test("gold tax trap with no Chroma spends nothing", function()
    WithGame({ gold = 0, phases = { "none" } }, function(state)
        TrapHandler:Handle(Trap("Gold Tax Trap"))
        equal(state.spent, nil)
    end)
end)

test("ambush halves HP without killing, and leaves the dead alone", function()
    equal(TrapHandler.AmbushHP(1000), 500)
    equal(TrapHandler.AmbushHP(7), 3)
    equal(TrapHandler.AmbushHP(1), 1)
    equal(TrapHandler.AmbushHP(0), 0)
end)

test("exhaustion waits for a ready battle, then empties the party's AP", function()
    local a, b = FakeStat(100, 4), FakeStat(100, 2)
    WithGame({ phases = { "none", "none", "loading", "ready", "ready" }, stats = { a, b } }, function()
        TrapHandler:Handle(Trap("Exhaustion Trap"))
        equal(a.CurrentAP, 0)
        equal(b.CurrentAP, 0)
        equal(#TrapHandler.pending, 0)
        equal(TrapHandler.polling, false)
    end)
end)

test("ambush in a battle already going halves the party's HP", function()
    local alive, dead = FakeStat(801, 3), FakeStat(0, 0)
    WithGame({ phases = { "ready" }, stats = { alive, dead } }, function()
        TrapHandler:Handle(Trap("Ambush Trap"))
        equal(alive.CurrentHP, 400)
        equal(dead.CurrentHP, 0)
        equal(alive.CurrentAP, 3)
    end)
end)

test("a battle trap outside battle stays pending", function()
    local a = FakeStat(100, 4)
    WithGame({ phases = { "none" }, stats = { a }, maxDelays = 5 }, function()
        TrapHandler:Handle(Trap("Exhaustion Trap"))
        equal(a.CurrentAP, 4)
        equal(#TrapHandler.pending, 1)
    end)
end)

test("battle traps that pile up all go off in the next battle", function()
    local a = FakeStat(1000, 4)
    WithGame({ phases = { "none" }, stats = { a }, maxDelays = 0 }, function(state)
        TrapHandler:Handle(Trap("Ambush Trap"))
        TrapHandler:Handle(Trap("Ambush Trap"))
        TrapHandler:Handle(Trap("Exhaustion Trap"))
        equal(#TrapHandler.pending, 3)
        -- Only the first trap started a watcher
        equal(state.delays, 1)

        state.phases = { "ready" }
        TrapHandler:Poll(0)
        TrapHandler:Poll(1)
        equal(a.CurrentHP, 250)
        equal(a.CurrentAP, 0)
        equal(#TrapHandler.pending, 0)
    end)
end)

test("a battle that ends before settling doesn't count as ready", function()
    local a = FakeStat(100, 4)
    WithGame({ phases = { "ready", "ending", "none", "ready", "ready" }, stats = { a } }, function(state)
        TrapHandler:Handle(Trap("Exhaustion Trap"))
        equal(a.CurrentAP, 0)
        -- ready, ending, none, ready, ready: the trap goes off on the fifth poll
        equal(state.delays, 4)
    end)
end)

test("feet trap still calls the blueprint", function()
    WithGame({ phases = { "none" } }, function(state)
        TrapHandler:Handle(Trap("Feet Trap"))
        equal(state.feet, true)
    end)
end)

---Messages that contain `text`
local function CountMessages(state, text)
    local n = 0
    for _, message in ipairs(state.messages) do
        if message:find(text, 1, true) then n = n + 1 end
    end
    return n
end

test("numbers in trap messages get thousands separators", function()
    equal(TrapHandler.FormatNumber(0), "0")
    equal(TrapHandler.FormatNumber(999), "999")
    equal(TrapHandler.FormatNumber(1240), "1,240")
    equal(TrapHandler.FormatNumber(1234567), "1,234,567")
end)

test("gold tax uses the percent from the slot data and says how much it took", function()
    WithGame({ gold = 12400, goldTaxPercent = 10, phases = { "none" } }, function(state)
        TrapHandler:Handle(Trap("Gold Tax Trap"))
        equal(state.spent, 1240)
        equal(state.messages[1], "Gold Tax Trap! You lost 1,240 Chroma")
    end)
end)

test("gold tax falls back to 20% when the slot data has no percent", function()
    WithGame({ gold = 1000, phases = { "none" } }, function(state)
        TrapHandler:Handle(Trap("Gold Tax Trap"))
        equal(state.spent, 200)
    end)
end)

test("gold tax with no Chroma still says the trap went off", function()
    WithGame({ gold = 0, phases = { "none" } }, function(state)
        TrapHandler:Handle(Trap("Gold Tax Trap"))
        equal(CountMessages(state, "Gold Tax Trap"), 1)
    end)
end)

test("a battle trap outside battle says it waits, and is saved with its item index", function()
    WithGame({ phases = { "none" }, maxDelays = 0 }, function(state)
        TrapHandler:Handle(Trap("Ambush Trap"), 42)
        equal(CountMessages(state, "next battle"), 1)
        local stored = state.storage.pending_battle_traps
        equal(#stored, 1)
        equal(stored[1].name, "Ambush Trap")
        equal(stored[1].index, 42)
        equal(state.storageDirty, true)
    end)
end)

test("a battle trap in a battle says nothing about waiting, and its effect is announced", function()
    local a = FakeStat(100, 4)
    WithGame({ phases = { "ready" }, stats = { a } }, function(state)
        TrapHandler:Handle(Trap("Exhaustion Trap"), 7)
        equal(CountMessages(state, "next battle"), 0)
        equal(CountMessages(state, "AP is gone"), 1)
        equal(#state.storage.pending_battle_traps, 0)
    end)
end)

test("the same battle trap sent again by the server is queued once", function()
    WithGame({ phases = { "none" }, maxDelays = 0 }, function(state)
        TrapHandler:Handle(Trap("Ambush Trap"), 42)
        TrapHandler:Handle(Trap("Ambush Trap"), 42)
        TrapHandler:Handle(Trap("Ambush Trap"), 43)
        equal(#TrapHandler.pending, 2)
        equal(#state.storage.pending_battle_traps, 2)
    end)
end)

test("traps to resume are the ones received up to the last game save", function()
    local kept = TrapHandler.TrapsToResume({
        { name = "Ambush Trap", index = 10 },
        { name = "Exhaustion Trap", index = 12 },
        { name = "Ambush Trap", index = 13 },  -- after the save: the server sends it again
        { name = "Gold Tax Trap", index = 5 }, -- not a battle trap
        "junk",
    }, 12)
    equal(#kept, 2)
    equal(kept[1].index, 10)
    equal(kept[2].name, "Exhaustion Trap")
    equal(#TrapHandler.TrapsToResume(nil, 12), 0)
end)

test("traps saved before a restart go off in the next battle", function()
    local a = FakeStat(1000, 4)
    local storage = {
        lastSavedItemIndex = 20,
        pending_battle_traps = {
            { name = "Ambush Trap", index = 15 },
            { name = "Exhaustion Trap", index = 21 },
        },
    }
    WithGame({ phases = { "none", "ready", "ready" }, stats = { a }, storage = storage }, function(state)
        TrapHandler:Resume()
        equal(a.CurrentHP, 500)
        -- Index 21 came after the save: the server sends it again, so it isn't resumed here
        equal(a.CurrentAP, 4)
        equal(CountMessages(state, "from your last session"), 1)
        equal(#state.storage.pending_battle_traps, 0)
    end)
end)

test("resuming with nothing saved does nothing", function()
    WithGame({ phases = { "ready" }, storage = { lastSavedItemIndex = 3 } }, function(state)
        TrapHandler:Resume()
        equal(#TrapHandler.pending, 0)
        equal(TrapHandler.polling, false)
        equal(#state.messages, 0)
    end)
end)

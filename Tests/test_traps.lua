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
    for _, name in ipairs({ "Battle", "Inventory", "ClientBP", "ExecuteWithDelay", "ExecuteInGameThread" }) do
        saved[name] = _G[name]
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
    _G.ClientBP = { FeetTrap = function() state.feet = true end }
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
    for name, value in pairs(saved) do _G[name] = value end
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

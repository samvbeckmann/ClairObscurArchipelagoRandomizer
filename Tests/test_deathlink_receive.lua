local Runner = require("runner")
local Handler = require("Archipelago.Inbound.DeathLinkHandler")
local BattleModule = require("Game.Battle")

local test, equal = Runner.test, Runner.equal

local function phase(fields)
    return BattleModule.PhaseOf(fields)
end

test("battle phase follows the battle manager's flags", function()
    equal(phase({ encounter = nil }), "none", "no encounter")
    equal(phase({ encounter = "None" }), "none", "encounter None")
    equal(phase({ encounter = "SM_Lancelier", initialized = false, heroes = false, enemies = false, ending = false }),
        "loading", "encounter set, nothing spawned")
    equal(phase({ encounter = "SM_Lancelier", initialized = true, heroes = true, enemies = false, ending = false }),
        "loading", "enemies not spawned yet")
    equal(phase({ encounter = "SM_Lancelier", initialized = true, heroes = true, enemies = true, ending = false }),
        "ready", "everything spawned")
    equal(phase({ encounter = "SM_Lancelier", initialized = true, heroes = true, enemies = true, ending = true }),
        "ending", "end flow started")
end)

test("a death link waits while the battle loads or ends", function()
    local fresh = { waited = 0, readyPolls = 0 }
    equal(Handler.Action("loading", fresh), "wait", "loading")
    equal(Handler.Action("ending", fresh), "wait", "ending")
    equal(Handler.Action("ready", fresh), "wait", "first ready poll lets the intro settle")
    equal(Handler.Action("ready", { waited = 500, readyPolls = 1 }), "kill", "ready twice in a row")
    equal(Handler.Action("none", fresh), "explore", "no battle")
end)

test("a death link stops waiting after the limit", function()
    local late = { waited = Handler.MAX_WAIT_MS, readyPolls = 0 }
    equal(Handler.Action("loading", late), "explore", "stuck loading")
end)

---Runs Apply against a scripted list of battle phases, with delays run at once
local function Run(phases)
    local saved = { Battle = Battle, Characters = Characters, Inventory = Inventory, Archipelago = Archipelago,
        ExecuteWithDelay = ExecuteWithDelay, ExecuteInGameThread = ExecuteInGameThread }
    local done, polls = {}, 0
    Battle = { Phase = function()
        polls = polls + 1
        return phases[math.min(polls, #phases)]
    end }
    Characters = { KillAll = function() table.insert(done, "kill") end,
                   SetHPAll = function() table.insert(done, "hp1") end }
    Inventory = { RemoveConsumable = function() table.insert(done, "consumable") end }
    Archipelago = { wasDeathLinked = true }
    ExecuteWithDelay = function(_, fn) fn() end
    ExecuteInGameThread = function(fn) fn() end

    local ok, err = pcall(Handler.Apply, Handler, "test", { waited = 0, readyPolls = 0 })
    local cleared = not Archipelago.wasDeathLinked
    for k, v in pairs(saved) do _G[k] = v end
    if not ok then error(err, 0) end
    return done, polls, cleared
end

test("a death link during battle loading kills once the battle is ready", function()
    local done, polls, cleared = Run({ "loading", "loading", "ready", "ready" })
    equal(table.concat(done, ","), "kill")
    equal(polls, 4, "polled until ready twice")
    equal(cleared, true, "ready for the next death link")
end)

test("a death link whose battle vanished applies the exploration penalty", function()
    local done = Run({ "loading", "none" })
    equal(table.concat(done, ","), "consumable,hp1")
end)

test("a death link in exploration applies at once", function()
    local done, polls = Run({ "none" })
    equal(table.concat(done, ","), "consumable,hp1")
    equal(polls, 1)
end)

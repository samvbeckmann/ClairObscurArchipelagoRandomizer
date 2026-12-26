local Runner = require("runner")
local test, equal = Runner.test, Runner.equal

---Loads Archipelago.Init with its collaborators stubbed; returns the system and its loops by interval
local function load_system()
    local stubs = {
        ["Archipelago.Core.Config"] = { Init = function() end },
        ["Archipelago.Core.APClient"] = { New = function() return { wantToConnect = false } end },
        ["Archipelago.Core.EventDispatcher"] = { New = function() return { RegisterHandler = function() end } end },
        ["Archipelago.Inbound.index"] = {},
        ["Archipelago.Outbound.PositionSync"] = { Start = function() end },
    }
    local saved, loops = {}, {}
    for name, stub in pairs(stubs) do saved[name] = package.loaded[name]; package.loaded[name] = stub end
    local saved_loop, saved_init = LoopInGameThreadWithDelay, package.loaded["Archipelago.Init"]
    LoopInGameThreadWithDelay = function(ms, fn) loops[ms] = fn end
    package.loaded["Archipelago.Init"] = nil
    local system = require("Archipelago.Init")
    package.loaded["Archipelago.Init"] = saved_init
    LoopInGameThreadWithDelay = saved_loop
    for name in pairs(stubs) do package.loaded[name] = saved[name] end
    return system, loops
end

test("a new save is set up, and autosaves go on, after disconnecting and reconnecting", function()
    local saved = { Storage, Archipelago, RuntimeState, NewGameSetup, Save, ClientBP, Hooks }
    local setups, saves = 0, 0
    Hooks = { Tick = function() end }
    Storage = { Flush = function() end }
    Archipelago = { IsInitialized = function() return true end }
    RuntimeState = { needs_new_game_setup = false }
    NewGameSetup = { Run = function() setups = setups + 1 end }
    ClientBP = { GetLevelName = function() return "Level_WorldMap_Main_V2" end }
    Save = { SaveGame = function() saves = saves + 1 end }

    local system, loops = load_system()
    local tick, autosave = loops[500], loops[1000 * 60 * 10]
    system.apClient.wantToConnect = true
    tick(); autosave()
    system.apClient.wantToConnect = false
    tick(); autosave()
    equal(saves, 1, "saved while disconnected")

    system.apClient.wantToConnect = true
    RuntimeState.needs_new_game_setup = true
    tick(); tick(); autosave()
    equal(setups, 1, "the new save was not set up exactly once")
    equal(saves, 2, "autosaves stopped after the reconnect")

    Storage, Archipelago, RuntimeState, NewGameSetup, Save, ClientBP, Hooks = table.unpack(saved, 1, 7)
end)

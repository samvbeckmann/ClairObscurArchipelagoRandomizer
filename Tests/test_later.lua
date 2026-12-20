local Runner = require("runner")
local Later = require("Utils.Later")

local test, check, equal = Runner.test, Runner.check, Runner.equal

local function fresh() Later.now, Later.tasks, Later.inGameThread = 0, {}, false end

test("a delayed call runs once its time has come, and only once", function()
    fresh()
    local runs = 0
    Later.After(120, function() runs = runs + 1 end)
    Later.Run(); Later.Run()
    equal(runs, 0, "ran early")
    Later.Run()
    equal(runs, 1, "didn't run at 150 ms")
    Later.Run()
    equal(runs, 1, "ran twice")
end)

test("a call queued by a delayed call waits for a later run", function()
    fresh()
    local order = {}
    Later.After(0, function()
        table.insert(order, "a")
        Later.After(0, function() table.insert(order, "b") end)
    end)
    Later.Run()
    equal(table.concat(order, ","), "a", "nested call ran in the same run")
    Later.Run()
    equal(table.concat(order, ","), "a,b")
end)

test("a failing call doesn't stop the others", function()
    fresh()
    local savedLogger = Logger
    Logger = { error = function() end }
    local ran = false
    Later.After(0, function() error("boom") end)
    Later.After(0, function() ran = true end)
    Later.Run()
    check(ran, "second call skipped")
    check(not Later.inGameThread, "flag left on")
    Logger = savedLogger
end)

test("install routes ExecuteWithDelay through the queue with one loop", function()
    fresh()
    local loops, direct = 0, 0
    local saved = { E = ExecuteWithDelay, G = ExecuteInGameThread, L = LoopInGameThreadWithDelay }
    ExecuteInGameThread = function(fn) direct = direct + 1; fn() end
    LoopInGameThreadWithDelay = function() loops = loops + 1 end
    Later.installed = false
    Later.Install(); Later.Install()
    local hit = 0
    for _ = 1, 100 do ExecuteWithDelay(10, function() ExecuteInGameThread(function() hit = hit + 1 end) end) end
    Later.Run()
    equal(loops, 1, "more than one UE4SS loop")
    equal(hit, 100, "delayed calls lost")
    equal(direct, 0, "ExecuteInGameThread inside a delayed call went to UE4SS")
    ExecuteWithDelay, ExecuteInGameThread, LoopInGameThreadWithDelay = saved.E, saved.G, saved.L
    Later.installed = false
end)

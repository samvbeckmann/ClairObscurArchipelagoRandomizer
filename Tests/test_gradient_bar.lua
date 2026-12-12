local Runner = require("runner")
local HookManager = require("Hooks.Core.HookManager")
local GradientBar = require("Game.GradientBar")

local test, check, equal = Runner.test, Runner.check, Runner.equal

local function capture(register)
    local hooks = {}
    local saved = RegisterHook
    RegisterHook = function(path, fn) hooks[path] = fn; return 1, 2 end
    local manager = HookManager:New({ logger = Logger })
    register(manager)
    RegisterHook = saved
    return hooks
end

test("a hook's return value only reaches the game when it opts in", function()
    local hooks = capture(function(manager)
        manager:Register("/Plain", function() return true end, "plain")
        manager:Register("/Override", function() return true end, "override", true)
    end)
    equal(hooks["/Plain"](), nil, "a plain hook changed the return value")
    equal(hooks["/Override"](), true, "an opted-in hook's value was dropped")
end)

test("a failing hook never changes the return value", function()
    local hooks = capture(function(manager)
        manager:Register("/Broken", function() error("boom") end, "broken", true)
    end)
    equal(hooks["/Broken"](), nil)
end)

test("the gradient bar is unlocked only while connected", function()
    equal(GradientBar.Answer(true), true)
    equal(GradientBar.Answer(false), nil, "changed the game's answer while not connected")
end)

test("profiler totals add up per label and clear after a summary", function()
    Profiler.totals = {}
    Profiler.Add("hook a", 2)
    Profiler.Add("hook a", 3)
    Profiler.Add("loop b", 1)
    local line = Profiler.Summary(10)
    check(line:find("hook a 2x 5 ms", 1, true) ~= nil, "totals wrong: " .. tostring(line))
    check(line:find("hook a") < line:find("loop b"), "not sorted by time")
    equal(Profiler.Summary(10), nil, "totals not cleared")
end)

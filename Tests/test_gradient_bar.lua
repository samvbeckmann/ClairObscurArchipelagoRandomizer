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

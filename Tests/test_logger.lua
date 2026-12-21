local Runner = require("runner")
local Logger = require("Logger")

local test, equal = Runner.test, Runner.equal

test("the log being written goes first and the oldest past the limit are removed", function()
    local keep, remove = Logger.RotateList({ "a.txt", "b.txt", "c.txt", "d.txt" }, "new.txt", 3)
    equal(table.concat(keep, ","), "new.txt,a.txt,b.txt")
    equal(table.concat(remove, ","), "c.txt,d.txt")
end)

test("reconnecting to a seed moves its log to the front without removing it", function()
    local keep, remove = Logger.RotateList({ "a.txt", "b.txt", "c.txt" }, "c.txt", 3)
    equal(table.concat(keep, ","), "c.txt,a.txt,b.txt")
    equal(#remove, 0)
end)

test("no logs yet keeps only the current one", function()
    local keep, remove = Logger.RotateList({}, "new.txt", 10)
    equal(table.concat(keep, ","), "new.txt")
    equal(#remove, 0)
end)

test("the logger never shells out when it is loaded", function()
    local source = assert(io.open("Scripts/Logger.lua")):read("a")
    -- Only the two fallbacks inside functions may use the shell
    local _, calls = source:gsub("os%.execute%(", "")
    local _, popens = source:gsub("io%.popen%(", "")
    equal(calls, 1)
    equal(popens, 1)
    for line in source:gmatch("[^\n]+") do
        if line:match("^os%.execute") or line:match("^io%.popen") then
            error("top-level shell call: " .. line)
        end
    end
end)

test("the log is named once, but a no-seed log gets the seed's name when the seed comes", function()
    equal(Logger.ShouldBind(false, false, nil), true)
    equal(Logger.ShouldBind(false, false, "123"), true)
    equal(Logger.ShouldBind(true, false, "123"), true)
    equal(Logger.ShouldBind(true, false, nil), false)
    equal(Logger.ShouldBind(true, true, "456"), false)
    equal(Logger.ShouldBind(true, true, nil), false)
end)

test("a repeating warning is logged once per key", function()
    local warned = {}
    local saved = Logger.warn
    Logger.warn = function(_, msg) table.insert(warned, msg) end
    Logger.said = {}
    Logger:warnOnce("a", "first")
    Logger:warnOnce("a", "again")
    Logger:warnOnce("b", "other")
    Logger.warn = saved
    Logger.said = {}
    equal(table.concat(warned, ","), "first,other")
end)

test("the log defaults to INFO, leaving debug lines out", function()
    equal(Logger.level, Logger.LEVELS.INFO)
end)

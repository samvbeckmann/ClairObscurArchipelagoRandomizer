local Runner = require("runner")
local test, check, equal = Runner.test, Runner.check, Runner.equal

local function Object(name, valid)
    local o = { name = name, valid = valid ~= false }
    function o:IsValid() return self.valid end
    function o:GetFName() return { ToString = function() return name end } end
    function o:GetClass() return { GetFullName = function() return "BlueprintGeneratedClass /Game/Mods/X/BP_Thing.BP_Thing_C" end } end
    return o
end

test("a class is searched for once, then followed through NotifyOnNewObject", function()
    package.loaded["Utils.Tracked"] = nil
    local Tracked = require("Utils.Tracked")
    local searches, notify_path, notify_cb = 0, nil, nil
    local first = Object("BP_Thing_C_1")
    local saved_find, saved_notify = FindFirstOf, NotifyOnNewObject
    FindFirstOf = function() searches = searches + 1; return first end
    NotifyOnNewObject = function(path, cb) notify_path, notify_cb = path, cb end

    equal(Tracked.Get("BP_Thing_C"), first, "the first instance wasn't found")
    equal(notify_path, "/Game/Mods/X/BP_Thing.BP_Thing_C", "wrong class path followed")

    first.valid = false                 -- the level changed
    equal(Tracked.Get("BP_Thing_C"), nil, "a dead instance was returned")
    equal(searches, 1, "searched again after the level change")

    notify_cb(Object("Default__BP_Thing_C"))
    equal(Tracked.Get("BP_Thing_C"), nil, "the class default object was kept")
    local second = Object("BP_Thing_C_2")
    notify_cb(second)
    equal(Tracked.Get("BP_Thing_C"), second, "the new instance wasn't picked up")
    equal(searches, 1, "searched instead of following")

    FindFirstOf, NotifyOnNewObject = saved_find, saved_notify
end)

test("a class not found yet is searched for again", function()
    package.loaded["Utils.Tracked"] = nil
    local Tracked = require("Utils.Tracked")
    Tracked.MISS_TTL = 0
    local searches = 0
    local saved_find = FindFirstOf
    FindFirstOf = function() searches = searches + 1; return nil end
    Tracked.Get("BP_Missing_C"); Tracked.Get("BP_Missing_C")
    equal(searches, 2, "a missing class should keep being looked for until found")
    FindFirstOf = saved_find
end)

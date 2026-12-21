local Runner = require("runner")
local Cached = require("Utils.Cached")

local test, check, equal = Runner.test, Runner.check, Runner.equal

local function object()
    local o = { valid = true }
    o.IsValid = function(self) return self.valid end
    return o
end

local function withFind(first, all, fn)
    local counts = { first = 0, all = 0 }
    local now = 0
    Cached.Clear()
    Cached.clock = function() return now end
    FindFirstOf = function() counts.first = counts.first + 1; return first() end
    FindAllOf = function() counts.all = counts.all + 1; return all() end
    fn(counts, function(t) now = t end)
    FindFirstOf, FindAllOf, Cached.clock = nil, nil, os.clock
    Cached.Clear()
end

test("a found object is reused while valid and searched for again once destroyed", function()
    local a, b = object(), object()
    local current = a
    withFind(function() return current end, function() return {} end, function(counts)
        equal(Cached.First("X"), a)
        equal(Cached.First("X"), a)
        equal(counts.first, 1, "searched again for a valid object")
        a.valid = false
        current = b
        equal(Cached.First("X"), b)
        equal(counts.first, 2)
    end)
end)

test("a search that finds nothing isn't repeated straight away", function()
    withFind(function() return nil end, function() return {} end, function(counts, at)
        check(Cached.First("X") == nil)
        check(Cached.First("X") == nil)
        equal(counts.first, 1, "repeated a failed search at once")
        at(1)
        Cached.First("X")
        equal(counts.first, 2, "never searched again")
    end)
end)

test("a list is reused for a short while, and searched again when one is destroyed or it's old", function()
    local a, b = object(), object()
    withFind(function() return nil end, function() return { a, b } end, function(counts, at)
        equal(#Cached.All("C"), 2)
        Cached.All("C")
        equal(counts.all, 1, "searched again within the window")
        b.valid = false
        equal(#Cached.All("C"), 1, "kept a destroyed object")
        equal(counts.all, 2)
        at(5)
        Cached.All("C")
        equal(counts.all, 3, "reused an old list")
    end)
end)

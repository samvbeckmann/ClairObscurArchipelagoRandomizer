local Runner = require("runner")
local Assets = require("Utils.Assets")

local test, check, equal = Runner.test, Runner.check, Runner.equal

local function object(fields)
    fields = fields or {}
    fields.IsValid = function() return true end
    return fields
end

---Runs fn(searches) with a registry that knows `known`; searches counts StaticFindObject calls by path
local function with_registry(known, fn)
    local old = { StaticFindObject, FName, Logger.warnOnce, Assets.kept }
    local searches = {}
    Assets.kept = {}
    Logger.warnOnce = function() end
    FName = function(name) return name end
    StaticFindObject = function(path)
        searches[path] = (searches[path] or 0) + 1
        if path == Assets.REGISTRY then
            return object({ GetAsset = function(_, data)
                return known[data.PackageName .. "." .. data.AssetName] or { IsValid = function() return false end }
            end })
        end
        return object({ searched = true })
    end
    local ok, err = pcall(fn, searches)
    StaticFindObject, FName, Logger.warnOnce, Assets.kept = table.unpack(old, 1, 4)
    if not ok then error(err, 0) end
end

test("assets come from the registry, with one object search for the whole session", function()
    local table_a, table_b = object(), object()
    with_registry({ ["/Game/A/DT_A.DT_A"] = table_a, ["/Game/B/DT_B.DT_B"] = table_b }, function(searches)
        for _ = 1, 3 do
            equal(Assets.Find("/Game/A/DT_A.DT_A"), table_a, "wrong asset")
            equal(Assets.Find("/Game/B/DT_B.DT_B"), table_b, "wrong asset")
        end
        equal(searches[Assets.REGISTRY], 1, "the registry was searched for again")
        equal(searches["/Game/A/DT_A.DT_A"], nil, "an asset was searched for")
    end)
end)

test("an asset the registry can't give is still found by a search", function()
    with_registry({}, function(searches)
        check(Assets.Find("/Game/A/DT_A.DT_A").searched, "not found")
        equal(searches["/Game/A/DT_A.DT_A"], 1)
    end)
end)

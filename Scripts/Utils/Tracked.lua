---Keeps the latest live instance of a class without walking every object.
---The first lookup of a class searches once (FindFirstOf); from then on UE4SS tells the mod whenever a new
---instance is built (NotifyOnNewObject), so a level change never needs another search. Searching while a level
---streams in or out crashed UE4SS (Dec 9-15), and the AP helper, battle manager and cinematic system are all
---rebuilt on level changes.
---@class Tracked
local Tracked = {}

---class name -> { object = UObject|nil, watching = boolean, missed_at = number|nil }
Tracked.entries = {}
---Until a class is first found, a failed search isn't repeated for this many seconds
Tracked.MISS_TTL = 1.0

---@param object UObject|nil
---@return boolean
local function IsLive(object)
    if object == nil then return false end
    local ok, valid = pcall(function() return object:IsValid() end)
    return ok and valid == true
end

---@param object UObject
---@return boolean
local function IsDefault(object)
    local ok, name = pcall(function() return object:GetFName():ToString() end)
    return ok and type(name) == "string" and name:find("^Default__") ~= nil
end

---Starts following new instances of the class of a found object
---@param class_name string
---@param entry table
---@param object UObject
local function Watch(class_name, entry, object)
    if entry.watching then return end
    local ok, path = pcall(function() return object:GetClass():GetFullName():match("(%S+)$") end)
    if not ok or path == nil then return end
    local registered = pcall(NotifyOnNewObject, path, function(new_object)
        if new_object ~= nil and not IsDefault(new_object) then entry.object = new_object end
    end)
    entry.watching = registered
    if registered then Logger:info(("Following new %s instead of searching for them"):format(class_name)) end
end

---The live instance of a class, or nil. Searches only until the class is being followed.
---@param class_name string e.g. BP_ArchipelagoHelper_C
---@return UObject|nil
function Tracked.Get(class_name)
    local entry = Tracked.entries[class_name]
    if entry == nil then
        entry = { object = nil, watching = false }
        Tracked.entries[class_name] = entry
    end
    if IsLive(entry.object) then return entry.object end
    entry.object = nil
    if entry.watching then return nil end
    if entry.missed_at and os.clock() - entry.missed_at < Tracked.MISS_TTL then return nil end

    local found = Profiler.Track("search " .. class_name, FindFirstOf, class_name)
    if IsLive(found) and not IsDefault(found) then
        entry.object = found
        Watch(class_name, entry, found)
        return found
    end
    entry.missed_at = os.clock()
    return nil
end

return Tracked

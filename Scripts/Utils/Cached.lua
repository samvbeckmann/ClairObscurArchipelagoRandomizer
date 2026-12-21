---Remembers objects found by searching every object of the game (FindFirstOf/FindAllOf), which costs
---milliseconds each time. A found object is reused while it stays valid; level changes destroy it and the next
---call searches again. Unlike Utils.Tracked this never asks UE4SS to follow new objects.
---@class Cached
local Cached = {}

---class name -> object
Cached.first = {}
---class name -> { list = UObject[], at = number }
Cached.all = {}
---class name -> time of the last search that found nothing
Cached.missed = {}
---A search that found nothing isn't repeated for this many seconds
Cached.MISS_TTL = 0.5
---How long a list from FindAllOf is reused: long enough to cover a burst of received items
Cached.ALL_TTL = 2.0

---Test hook
Cached.clock = os.clock

---@param object UObject|nil
---@return boolean
local function IsLive(object)
    if object == nil then return false end
    local ok, valid = pcall(function() return object:IsValid() end)
    return ok and valid == true
end

---The first live object of a class, or nil
---@param class_name string
---@return UObject|nil
function Cached.First(class_name)
    local object = Cached.first[class_name]
    if IsLive(object) then return object end
    Cached.first[class_name] = nil

    local now = Cached.clock()
    local missed = Cached.missed[class_name]
    if missed and now - missed < Cached.MISS_TTL then return nil end

    object = FindFirstOf(class_name)
    if IsLive(object) then
        Cached.first[class_name] = object
        Cached.missed[class_name] = nil
        return object
    end
    Cached.missed[class_name] = now
    return nil
end

---Every live object of a class, reused for ALL_TTL seconds while all of them stay valid
---@param class_name string
---@return UObject[]
function Cached.All(class_name)
    local now = Cached.clock()
    local entry = Cached.all[class_name]
    if entry and now - entry.at < Cached.ALL_TTL then
        local live = true
        for _, object in ipairs(entry.list) do
            if not IsLive(object) then live = false break end
        end
        if live then return entry.list end
    end

    local list = {}
    for _, object in ipairs(FindAllOf(class_name) or {}) do
        if IsLive(object) then list[#list + 1] = object end
    end
    Cached.all[class_name] = { list = list, at = now }
    return list
end

---Forget everything (a new save or session)
function Cached.Clear()
    Cached.first, Cached.all, Cached.missed = {}, {}, {}
end

return Cached

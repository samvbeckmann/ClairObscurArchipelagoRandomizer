---Remembers objects found by searching every object of the game (FindFirstOf), which costs
---milliseconds each time. A found object is reused while it stays valid; level changes destroy it and the next
---call searches again. Unlike Utils.Tracked this never asks UE4SS to follow new objects.
---@class Cached
local Cached = {}

---class name -> object
Cached.first = {}
---class name -> time of the last search that found nothing
Cached.missed = {}
---A search that found nothing isn't repeated for this many seconds
Cached.MISS_TTL = 0.5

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

---Forget everything (a new save or session)
function Cached.Clear()
    Cached.first, Cached.missed = {}, {}
end

return Cached

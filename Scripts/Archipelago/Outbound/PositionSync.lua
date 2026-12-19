---Position Sync
---Sends the player's position to the data storage key "<player>-coe33-position" so trackers can show
---"you are here" on their maps (Universal Tracker's location_setting_key protocol).
---Value: { level = "<level asset name>", x = <int>, y = <int>, z = <int> } in Unreal world units.
---
---It also records where every spawn point (expedition flag) of a level is, in spawn_points.json,
---so the apworld's map calibration can be fitted against the tracker pack's flag pins.

---@class PositionSync
local PositionSync = {}

PositionSync.INTERVAL_MS = 1000
---Smallest move, in world units (cm), worth sending
PositionSync.MIN_MOVE = 150
PositionSync.SPAWN_POINTS_FILE = "../../Content/Paks/LogicMods/ClairObscurRandomizer_data/spawn_points.json"
PositionSync.SPAWN_POINT_CLASS = "BP_jRPG_MapSpawnPoint_C"
PositionSync.CHECK_POSITIONS_FILE = "../../Content/Paks/LogicMods/ClairObscurRandomizer_data/check_positions.json"

PositionSync.last = nil
PositionSync.lastCheck = nil
---Checks recorded this close together from the same spot are a batch, not pickups
PositionSync.BURST_S = 2
PositionSync.recordedLevels = {}

local function round(n) return math.floor(n + 0.5) end

---@return boolean
function PositionSync.ShouldSend(last, now)
    if now == nil then return false end
    if last == nil or last.level ~= now.level then return true end
    local dx, dy, dz = now.x - last.x, now.y - last.y, now.z - last.z
    return dx * dx + dy * dy + dz * dz >= PositionSync.MIN_MOVE * PositionSync.MIN_MOVE
end

---The value to send, or nil when there's no position to report
---@param level string|nil
---@param pos table|nil { X, Y, Z }
function PositionSync.Entry(level, pos)
    if level == nil or level == "" or pos == nil then return nil end
    return { level = level, x = round(pos.X), y = round(pos.Y), z = round(pos.Z) }
end

function PositionSync:Send(entry)
    local playerInfo = Archipelago:GetClient():GetPlayerInfo()
    Archipelago:GetClient():SetDataStorage(
        playerInfo.number .. "-coe33-position",
        entry,
        false,
        { { operation = "replace", value = entry } }
    )
end

---Runs every INTERVAL_MS in the game thread
function PositionSync:Tick()
    if not Archipelago:IsConnected() then
        self.last = nil -- resend on reconnect
        return
    end

    local level = ClientBP:GetLevelName()
    local entry = self.Entry(level, Characters:GetPosition())
    if entry == nil then return end

    if self.last == nil or self.last.level ~= entry.level then
        self:RecordSpawnPoints(entry.level)
    end

    if self.ShouldSend(self.last, entry) then
        self:Send(entry)
        self.last = entry
    end
end

---Adds a level's spawn points to the recorded ones: { [level] = { [tag] = { x, y, z } } }
---@return boolean changed
function PositionSync.MergeSpawnPoints(recorded, level, points)
    local changed = false
    recorded[level] = recorded[level] or {}
    for tag, p in pairs(points) do
        local old = recorded[level][tag]
        if old == nil or old.x ~= p.x or old.y ~= p.y or old.z ~= p.z then
            recorded[level][tag] = p
            changed = true
        end
    end
    return changed
end

---Records the current level's spawn points, once per level per session
function PositionSync:RecordSpawnPoints(level)
    if self.recordedLevels[level] then return end

    local actors = FindAllOf(self.SPAWN_POINT_CLASS)
    if actors == nil then return end

    local points = {}
    for _, actor in ipairs(actors) do
        if actor:IsValid() then
            local tag = actor.SpawnPointTag.TagName:ToString()
            local loc = actor:K2_GetActorLocation()
            if tag ~= "" and tag ~= "None" then
                points[tag] = { x = round(loc.X), y = round(loc.Y), z = round(loc.Z) }
            end
        end
    end
    if next(points) == nil then return end
    self.recordedLevels[level] = true

    local ok, recorded = pcall(JSON.read_file, self.SPAWN_POINTS_FILE)
    if not ok or type(recorded) ~= "table" then recorded = {} end
    if self.MergeSpawnPoints(recorded, level, points) then
        local wrote, err = pcall(JSON.write_file, self.SPAWN_POINTS_FILE, recorded)
        if wrote then
            Logger:info(string.format("Recorded spawn points for %s", level))
        else
            Logger:warn("Could not write spawn points: " .. tostring(err))
        end
    end
end

---Records where the player stands when a location is checked: { [level] = { ["<location id>"] = { x, y, z } } }.
---More reference points for the map calibration, on maps with few or no flags.
---@param location_id integer
function PositionSync:RecordCheck(location_id, now)
    local level = ClientBP:GetLevelName()
    local entry = self.Entry(level, Characters:GetPosition())
    if entry == nil or location_id == nil then return end
    -- A batch of checks sent at once (a resync, a pile of journals on load) all get the spot the player
    -- happens to be standing on: keep only the first of them
    now = now or os.time()
    local prev = self.lastCheck
    self.lastCheck = { level = level, x = entry.x, y = entry.y, at = now }
    if prev and prev.level == level and prev.x == entry.x and prev.y == entry.y
        and now - prev.at <= self.BURST_S then
        return
    end

    local ok, recorded = pcall(JSON.read_file, self.CHECK_POSITIONS_FILE)
    if not ok or type(recorded) ~= "table" then recorded = {} end
    recorded[level] = recorded[level] or {}
    recorded[level][tostring(location_id)] = { x = entry.x, y = entry.y, z = entry.z }

    local wrote, err = pcall(JSON.write_file, self.CHECK_POSITIONS_FILE, recorded)
    if not wrote then Logger:warn("Could not write check positions: " .. tostring(err)) end
end

function PositionSync:Start()
    LoopInGameThreadWithDelay(self.INTERVAL_MS, function()
        local ok, err = pcall(self.Tick, self)
        if not ok then Logger:warn("PositionSync: " .. tostring(err)) end
    end)
end

return PositionSync

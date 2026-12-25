---Flag Sync
---Sends unlocked expedition flags to the data storage key PopTracker watches ("<player>-coe33-flags").
---The unlocked flags are read from the game instance, not found by searching every object: a search during a
---save can crash UE4SS. Flags unlocked since the last save are also kept here, in case its list lags behind.

---@class FlagSync
local FlagSync = {}

---Flags unlocked since the last save, by level: { [level] = { "Entry", ... } }
FlagSync.pending = {}
---The flags last sent, in the same form
FlagSync.sent = {}

---The part of a spawn point tag the tracker uses: "Level.SpawnPoint.SpringMeadows.Entry" -> "Entry"
---@param tagname string
---@return string|nil
function FlagSync.ShortName(tagname)
    if type(tagname) ~= "string" then return nil end
    return tagname:match("([^%.]+)$")
end

---Adds a flag to a { [level] = { names } } table
---@return boolean added false if it was already there
function FlagSync.Add(flags, level, name)
    local names = flags[level]
    if names == nil then
        names = {}
        flags[level] = names
    end
    for _, existing in ipairs(names) do
        if existing == name then return false end
    end
    table.insert(names, name)
    return true
end

---@return boolean
function FlagSync.Has(flags, level, name)
    for _, existing in ipairs(flags[level] or {}) do
        if existing == name then return true end
    end
    return false
end

---The saved flags plus the ones unlocked since, without changing either
function FlagSync.Merge(saved, pending)
    local merged = {}
    for _, source in ipairs({ saved, pending }) do
        for level, names in pairs(source) do
            for _, name in ipairs(names) do
                FlagSync.Add(merged, level, name)
            end
        end
    end
    return merged
end

---Drops pending flags that the save now has
function FlagSync.Prune(pending, saved)
    for level, names in pairs(pending) do
        for i = #names, 1, -1 do
            if FlagSync.Has(saved, level, names[i]) then
                table.remove(names, i)
            end
        end
        if #names == 0 then pending[level] = nil end
    end
end

---Reads the unlocked flags
---@param data UBP_jRPG_GI_Custom_C|nil
---@return table
function FlagSync.FromGame(data)
    local flags = {}
    if data == nil or not data:IsValid() then return flags end

    data.UnlockedSpawnPoints:ForEach(function(_, element)
        local value = element:get() ---@type FS_LevelSpawnPointsData
        local levelName = value.LevelAssetName_7_D872F94549A7C2601ECF70AC3C4BAB27:ToString()
        if flags[levelName] == nil then flags[levelName] = {} end

        value.SpawnPointTags_3_511D41A44873049B1F83559F7CCBA8D7:ForEach(function(_, point)
            local name = FlagSync.ShortName(point:get().TagName:ToString())
            if name then FlagSync.Add(flags, levelName, name) end
        end)
    end)
    return flags
end

---@param flags table
function FlagSync:Send(flags)
    if not Archipelago:IsConnected() then return end
    self.sent = flags

    local playerInfo = Archipelago:GetClient():GetPlayerInfo()
    Archipelago:GetClient():SetDataStorage(
        playerInfo.number .. "-coe33-flags",
        flags,
        false,
        { { operation = "update", value = flags } }
    )
end

---The game saved: send what the save has, plus anything it doesn't have yet
---@param data UBP_jRPG_GI_Custom_C|nil
function FlagSync:OnSave(data)
    local saved = self.FromGame(data)
    self.Prune(self.pending, saved)
    self:Send(self.Merge(saved, self.pending))
end

---A flag was unlocked: send it now instead of at the next save
---@param level string the level's asset name, as the save data names it
---@param tagname string the spawn point's tag
function FlagSync:OnUnlock(level, tagname)
    local name = self.ShortName(tagname)
    if level == nil or level == "" or name == nil then return end

    if self.Has(self.sent, level, name) or not self.Add(self.pending, level, name) then return end
    local saved = self.FromGame(ClientBP:GetGameInstance())

    Logger:info(string.format("Flag unlocked: %s => %s", level, name))
    self:Send(self.Merge(saved, self.pending))
end

return FlagSync

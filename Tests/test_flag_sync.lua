local Runner = require("runner")
local FlagSync = require("Archipelago.Outbound.FlagSync")

local test, check, equal = Runner.test, Runner.check, Runner.equal

---A UE-like array with ForEach(index, element) where element:get() returns the value
local function array(values)
    return { ForEach = function(_, fn)
        for i, v in ipairs(values) do fn(i, { get = function() return v end }) end
    end }
end

local function fname(s) return { ToString = function() return s end } end

---Fake save data holding { [level] = { full tag names } }
local function saveData(levels)
    local entries = {}
    for level, tags in pairs(levels) do
        local points = {}
        for _, tag in ipairs(tags) do table.insert(points, { TagName = fname(tag) }) end
        table.insert(entries, {
            LevelAssetName_7_D872F94549A7C2601ECF70AC3C4BAB27 = fname(level),
            SpawnPointTags_3_511D41A44873049B1F83559F7CCBA8D7 = array(points),
        })
    end
    return { IsValid = function() return true end, UnlockedSpawnPoints = array(entries) }
end

---Runs fn with a connected client that records what was sent, and the given save data
local function withGame(save, fn)
    local sent = {}
    ClientBP = { GetGameInstance = function() return save end }
    FindFirstOf = function() error("searched every object") end
    Archipelago = {
        IsConnected = function() return true end,
        GetClient = function() return {
            GetPlayerInfo = function() return { number = 3 } end,
            SetDataStorage = function(_, key, value, _, ops)
                table.insert(sent, { key = key, value = value, ops = ops })
            end,
        } end,
    }
    FlagSync.pending, FlagSync.sent = {}, {}
    fn(sent)
    FlagSync.pending, FlagSync.sent = {}, {}
    Archipelago, FindFirstOf, ClientBP = nil, nil, nil
end

local function sorted(list)
    local copy = { table.unpack(list) }
    table.sort(copy)
    return table.concat(copy, ",")
end

test("a flag's tracker name is the last part of its tag", function()
    equal(FlagSync.ShortName("Level.SpawnPoint.SpringMeadows.Entry"), "Entry", "wrong short name")
    equal(FlagSync.ShortName(nil), nil, "nil tag gave a name")
end)

test("unlocking a flag sends it at once, with the saved flags", function()
    withGame(saveData({ Level_Reacher_Main_V2 = { "Level.SpawnPoint.Reacher.Entry" } }), function(sent)
        FlagSync:OnUnlock("Level_Reacher_Main_V2", "Level.SpawnPoint.Reacher.Mountain")

        equal(#sent, 1, "the flag was not sent")
        equal(sent[1].key, "3-coe33-flags", "wrong data storage key")
        equal(sent[1].ops[1].operation, "update", "wrong operation")
        equal(sorted(sent[1].ops[1].value.Level_Reacher_Main_V2), "Entry,Mountain",
            "the level's saved flags were dropped")
    end)
end)

test("a flag already sent is not sent again", function()
    local save = saveData({ Level_Reacher_Main_V2 = { "Level.SpawnPoint.Reacher.Entry" } })
    withGame(save, function(sent)
        FlagSync:OnSave(save)
        FlagSync:OnUnlock("Level_Reacher_Main_V2", "Level.SpawnPoint.Reacher.Entry")
        equal(#sent, 1, "a sent flag was re-sent")
    end)
end)

test("a new flag is sent even when the game already lists it", function()
    withGame(saveData({ Level_Reacher_Main_V2 = { "Level.SpawnPoint.Reacher.Entry" } }), function(sent)
        FlagSync:OnUnlock("Level_Reacher_Main_V2", "Level.SpawnPoint.Reacher.Entry")
        equal(#sent, 1, "the flag was not sent")
        equal(sorted(sent[1].ops[1].value.Level_Reacher_Main_V2), "Entry")
    end)
end)

test("unlocking the same flag twice sends it once", function()
    withGame(saveData({}), function(sent)
        FlagSync:OnUnlock("Level_Reacher_Main_V2", "Level.SpawnPoint.Reacher.Peak")
        FlagSync:OnUnlock("Level_Reacher_Main_V2", "Level.SpawnPoint.Reacher.Peak")
        equal(#sent, 1, "the flag was sent twice")
    end)
end)

test("flags from earlier unlocks are sent with later ones", function()
    withGame(saveData({}), function(sent)
        FlagSync:OnUnlock("Level_Reacher_Main_V2", "Level.SpawnPoint.Reacher.Entry")
        FlagSync:OnUnlock("Level_YellowForest_Main", "Level.SpawnPoint.YellowForest.Lake")

        local last = sent[#sent].ops[1].value
        equal(sorted(last.Level_Reacher_Main_V2), "Entry", "an earlier unlock was dropped")
        equal(sorted(last.Level_YellowForest_Main), "Lake", "the new unlock is missing")
    end)
end)

test("saving sends the saved flags and forgets the ones it now has", function()
    local save = saveData({})
    withGame(save, function(sent)
        FlagSync:OnUnlock("Level_Reacher_Main_V2", "Level.SpawnPoint.Reacher.Entry")
        FlagSync:OnUnlock("Level_Reacher_Main_V2", "Level.SpawnPoint.Reacher.Peak")

        -- the save picked up Entry but not Peak
        FlagSync:OnSave(saveData({ Level_Reacher_Main_V2 = { "Level.SpawnPoint.Reacher.Entry" } }))

        equal(sorted(sent[#sent].ops[1].value.Level_Reacher_Main_V2), "Entry,Peak", "the save send dropped a flag")
        equal(sorted(FlagSync.pending.Level_Reacher_Main_V2), "Peak", "the saved flag is still pending")
    end)
end)

test("nothing is sent while disconnected, but the flag is kept for later", function()
    withGame(saveData({}), function(sent)
        Archipelago.IsConnected = function() return false end
        FlagSync:OnUnlock("Level_Reacher_Main_V2", "Level.SpawnPoint.Reacher.Entry")

        equal(#sent, 0, "sent while disconnected")
        check(FlagSync.Has(FlagSync.pending, "Level_Reacher_Main_V2", "Entry"), "the flag was lost")
    end)
end)

test("an unknown level is ignored", function()
    withGame(saveData({}), function(sent)
        FlagSync:OnUnlock(nil, "Level.SpawnPoint.Reacher.Entry")
        FlagSync:OnUnlock("", "Level.SpawnPoint.Reacher.Entry")
        equal(#sent, 0, "sent a flag with no level")
    end)
end)

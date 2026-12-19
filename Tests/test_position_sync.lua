local Runner = require("runner")
local PositionSync = require("Archipelago.Outbound.PositionSync")

local test, check, equal = Runner.test, Runner.check, Runner.equal

---Runs fn with a connected client at `pos` in `level`, recording sends
local function withGame(fn)
    local sent = {}
    local state = { level = "Level_Reacher_Main_V2", pos = { X = 100.4, Y = -200.6, Z = 50 }, connected = true }
    Archipelago = {
        IsConnected = function() return state.connected end,
        GetClient = function() return {
            GetPlayerInfo = function() return { number = 2 } end,
            SetDataStorage = function(_, key, value, _, ops) table.insert(sent, { key = key, value = value, ops = ops }) end,
        } end,
    }
    ClientBP = { GetLevelName = function() return state.level end }
    Characters = { GetPosition = function() return state.pos end }
    local record = PositionSync.RecordSpawnPoints
    PositionSync.RecordSpawnPoints = function() end
    PositionSync.last = nil
    fn(sent, state)
    PositionSync.RecordSpawnPoints = record
    PositionSync.last = nil
    Archipelago, ClientBP, Characters = nil, nil, nil
end

test("the position is sent rounded, with its level, under the player's key", function()
    withGame(function(sent)
        PositionSync:Tick()
        equal(#sent, 1, "nothing sent")
        equal(sent[1].key, "2-coe33-position", "wrong key")
        equal(sent[1].ops[1].operation, "replace", "wrong operation")
        local v = sent[1].value
        equal(v.level, "Level_Reacher_Main_V2", "wrong level")
        equal(v.x, 100, "x not rounded")
        equal(v.y, -201, "y not rounded")
    end)
end)

test("small moves are not sent, bigger ones are", function()
    withGame(function(sent, state)
        PositionSync:Tick()
        state.pos = { X = 150, Y = -200, Z = 50 }
        PositionSync:Tick()
        equal(#sent, 1, "a small move was sent")
        state.pos = { X = 400, Y = -200, Z = 50 }
        PositionSync:Tick()
        equal(#sent, 2, "a big move was not sent")
    end)
end)

test("changing level sends even without moving", function()
    withGame(function(sent, state)
        PositionSync:Tick()
        state.level = "Level_YellowForest_Main"
        PositionSync:Tick()
        equal(#sent, 2, "the level change was not sent")
    end)
end)

test("nothing is sent while disconnected, and the position is resent on reconnect", function()
    withGame(function(sent, state)
        PositionSync:Tick()
        state.connected = false
        PositionSync:Tick()
        state.connected = true
        PositionSync:Tick()
        equal(#sent, 2, "the position was not resent after reconnecting")
    end)
end)

test("no player character means nothing is sent", function()
    withGame(function(sent, state)
        state.pos = nil
        PositionSync:Tick()
        equal(#sent, 0, "sent without a position")
    end)
end)

test("recorded spawn points merge per level and report changes", function()
    local recorded = { Level_A = { ["Level.SpawnPoint.A.Entry"] = { x = 1, y = 2, z = 3 } } }
    check(not PositionSync.MergeSpawnPoints(recorded, "Level_A",
        { ["Level.SpawnPoint.A.Entry"] = { x = 1, y = 2, z = 3 } }), "an unchanged point was a change")
    check(PositionSync.MergeSpawnPoints(recorded, "Level_A",
        { ["Level.SpawnPoint.A.Peak"] = { x = 4, y = 5, z = 6 } }), "a new point was not a change")
    check(recorded.Level_A["Level.SpawnPoint.A.Entry"] ~= nil, "an earlier point was dropped")
end)

test("a location check records where the player stood, by level and location id", function()
    withGame(function(_, state)
        local file = os.tmpname()
        os.remove(file)
        local original = PositionSync.CHECK_POSITIONS_FILE
        PositionSync.CHECK_POSITIONS_FILE = file

        PositionSync.lastCheck = nil
        PositionSync:RecordCheck(333301, 100)
        state.pos = { X = 900, Y = 900, Z = 0 }
        PositionSync:RecordCheck(333302, 101)

        local recorded = JSON.read_file(file)
        PositionSync.CHECK_POSITIONS_FILE = original
        os.remove(file)
        local level = recorded and recorded.Level_Reacher_Main_V2
        check(level ~= nil, "nothing recorded for the level")
        equal(level["333301"].x, 100, "wrong x for the first check")
        check(level["333302"] ~= nil, "the second check replaced the first")
    end)
end)

test("a batch of checks from one spot keeps only the first; later ones from there are kept", function()
    withGame(function(_, state)
        local JSON = require("Utils.JSON")
        local file = os.tmpname()
        local original = PositionSync.CHECK_POSITIONS_FILE
        PositionSync.CHECK_POSITIONS_FILE = file
        PositionSync.lastCheck = nil

        PositionSync:RecordCheck(333301, 100)
        PositionSync:RecordCheck(333302, 100)
        PositionSync:RecordCheck(333303, 101)
        PositionSync:RecordCheck(333304, 200) -- same spot, but long after: a real pickup

        local level = JSON.read_file(file).Level_Reacher_Main_V2
        PositionSync.CHECK_POSITIONS_FILE = original
        os.remove(file)
        check(level["333301"] ~= nil, "the first check of the batch was dropped")
        check(level["333302"] == nil and level["333303"] == nil, "the rest of the batch was recorded")
        check(level["333304"] ~= nil, "a later check from the same spot was dropped")
    end)
end)

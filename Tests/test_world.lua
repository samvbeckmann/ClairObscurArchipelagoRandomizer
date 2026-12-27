local Runner = require("runner")
local World = require("Utils.World")
local Assets = require("Utils.Assets")
local Characters = require("Game.Characters")
local LootCards = require("Game.LootCards")

local test, check, equal = Runner.test, Runner.check, Runner.equal

---A fake UObject; set .valid = false to "destroy" it
local function object(fields)
    local o = fields or {}
    o.valid = true
    o.IsValid = function(self) return self.valid end
    return o
end

---Runs fn(gi, controller) in a game with a player, where searching every object is an error
local function in_game(controller, fn)
    local gi = object({ LocalPlayers = { object({ PlayerController = controller }) } })
    local saved = { ClientBP, FindFirstOf, FindAllOf, Assets.Find, Assets.Library }
    ClientBP = { GetGameInstance = function() return gi end }
    FindFirstOf = function() error("searched every object") end
    FindAllOf = FindFirstOf
    local ok, err = pcall(fn, gi, controller)
    ClientBP, FindFirstOf, FindAllOf, Assets.Find, Assets.Library = table.unpack(saved, 1, 5)
    if not ok then error(err, 0) end
end

test("managers and systems are read from their owners, of the current level", function()
    local battle = object()
    in_game(object({ AC_jRPG_BattleManager = battle }), function(gi)
        gi.SaveManager = object()
        equal(World.Manager("AC_jRPG_BattleManager"), battle)
        equal(World.System("SaveManager"), gi.SaveManager)
        battle.valid = false
        equal(World.Manager("AC_jRPG_BattleManager"), nil, "gave a destroyed manager")
        local fresh = object()
        gi.LocalPlayers[1].PlayerController = object({ AC_jRPG_BattleManager = fresh })
        equal(World.Manager("AC_jRPG_BattleManager"), fresh, "kept the last level's manager")
    end)
end)

test("nothing is found, and nothing fails, without a player, a controller or a game instance", function()
    in_game(nil, function(gi)
        equal(World.Manager("AC_jRPG_BattleManager"), nil)
        equal(World.Character(), nil)
        equal(World.LootQueue(), nil)
        equal(Characters:GetPosition(), nil)
        gi.LocalPlayers = {}
        equal(World.Controller(), nil)
        ClientBP = { GetGameInstance = function() return nil end }
        equal(World.Controller(), nil)
        equal(World.System("SaveManager"), nil)
        equal(#World.Actors("/Game/X.X_C"), 0)
    end)
end)

test("the character is the one the player controls, or was last", function()
    local function at(x) return object({ K2_GetActorLocation = function() return { X = x, Y = 0, Z = 0 } end }) end
    local current = at(1)
    in_game(object({
        LastControlledCharacterReference = at(2),
        GetPlayerCharacter = function(_, out) out["AsBP J RPG Character World"] = current end,
    }), function()
        equal(Characters:GetPosition().X, 1)
        current = nil
        equal(Characters:GetPosition().X, 2)
    end)
end)

test("the character is busy while climbing, or while the game locks the controls", function()
    local moving, looking = false, false
    local movement = object({ MovementMode = 1 })
    local controller = object({
        BP_InputLockComponent = object({
            IsMovementInputLocked = function() return moving end,
            IsCameraInputLocked = function() return looking end,
        }),
        LastControlledCharacterReference = object({ CharacterMovement = movement }),
        GetPlayerCharacter = function() end,
    })
    in_game(controller, function()
        equal(World.CharacterBusy(), false, "walking")
        moving = true
        equal(World.CharacterBusy(), true, "starting to climb")
        moving, looking = false, true
        equal(World.CharacterBusy(), true, "camera locked")
        looking, movement.MovementMode = false, World.MOVE_CUSTOM
        equal(World.CharacterBusy(), true, "climbing")
    end)
    in_game(nil, function() equal(World.CharacterBusy(), false, "no player") end)
end)

test("a loot card is removed from the HUD's own queue", function()
    local queue = object()
    in_game(object({ ExplorationHUDWidget = object({ WBP_HUD_LootQueue = queue }) }), function()
        equal(World.LootQueue(), queue)
    end)
end)

test("actors come from the engine's list of their class", function()
    in_game(object(), function(gi)
        local chest, gone, class = object(), object(), object()
        gone.valid = false
        Assets.Find = function(path) return path == "/Game/Chest.Chest_C" and class or nil end
        Assets.Library = function()
            return { GetAllActorsOfClass = function(_, context, wanted, out)
                equal(context, gi); equal(wanted, class)
                for i, actor in ipairs({ chest, gone }) do out[i] = { get = function() return actor end } end
            end }
        end
        local actors = World.Actors("/Game/Chest.Chest_C")
        equal(#actors, 1)
        equal(actors[1], chest)
        equal(#World.Actors("/Game/Unloaded.Unloaded_C"), 0)
    end)
end)

test("no script searches every object in play", function()
    ---Files that may search: once at the main menu, for what the rest is reached from
    local allowed = { ["Scripts/Game/ClientBP.lua"] = true, ["Scripts/Utils/Tracked.lua"] = true }
    local windows = package.config:sub(1, 1) == "\\"
    local list = io.popen(windows and "dir /s /b Scripts\\*.lua" or "find Scripts -name '*.lua'")
    local count = 0
    for path in list:lines() do
        local file = path:gsub("\\", "/"):match("Scripts/.*$")
        count = count + 1
        for line in io.lines(path) do
            local code = line:gsub("%-%-.*$", "")
            check(allowed[file] or not (code:find("FindAllOf%(") or code:find("FindFirstOf%(")), file .. ": " .. line)
        end
    end
    list:close()
    check(count > 50, "the scripts weren't read")
end)

local Assets = require("Utils.Assets")
---Reaches the game's objects through their owners, starting at the game instance, which lives for the whole session.
---Searching every object for them (FindFirstOf, FindAllOf) is slow, and crashed UE4SS while areas streamed in or out.
---Nothing is kept between calls: a level change replaces the controller and all it owns.
---@class World
local World = {}

---@param object UObject|nil
---@return boolean
local function live(object)
    return object ~= nil and object:IsValid()
end

---A property holding an object, or nil: also when the owner is of another class without that property
---@param owner UObject|nil
---@param property string
---@return UObject|nil
local function read(owner, property)
    local ok, object = pcall(function()
        local value = live(owner) and owner[property] or nil
        return live(value) and value or nil
    end)
    return ok and object or nil
end

---A system of the game instance: SaveManager, QuestSystem, ExplorationProgressionState
---@param property string
---@return UObject|nil
function World.System(property)
    return read(ClientBP:GetGameInstance(), property)
end

---The local player's controller. The main menu has one of its own, without the managers.
---@return ABP_jRPG_Controller_World_C|nil
function World.Controller()
    local ok, controller = pcall(function()
        local GI = ClientBP:GetGameInstance()
        if not live(GI) or #GI.LocalPlayers == 0 then return nil end
        return read(GI.LocalPlayers[1], "PlayerController")
    end)
    return ok and controller or nil
end

---Something the player's controller owns: AC_jRPG_BattleManager, BP_CinematicSystem, PauseMenuWidget...
---@param property string
---@return UObject|nil
function World.Manager(property)
    return read(World.Controller(), property)
end

---The exploration character
---@return ABP_jRPG_Character_World_C|nil
function World.Character()
    local controller = World.Controller()
    if controller == nil then return nil end
    local ok, character = pcall(function()
        local out = {}
        controller:GetPlayerCharacter(out)
        local current = out["AsBP J RPG Character World"]
        return live(current) and current or nil
    end)
    return ok and character or read(controller, "LastControlledCharacterReference")
end

---EMovementMode::MOVE_Custom: climbing and grappling
World.MOVE_CUSTOM = 6

---Is the exploration character in the middle of something that rebuilding it would interrupt? Climbing locks the
---controls until its first animation ends: rebuilding the character then left them locked for good.
---@return boolean
function World.CharacterBusy()
    local locks = World.Manager("BP_InputLockComponent")
    local movement = read(World.Character(), "CharacterMovement")
    local ok, busy = pcall(function()
        return (locks ~= nil and (locks:IsMovementInputLocked() or locks:IsCameraInputLocked()))
            or (movement ~= nil and movement.MovementMode == World.MOVE_CUSTOM)
    end)
    if not ok then Logger:warn("Can't tell if the character is busy: " .. tostring(busy)) end
    return ok and busy == true
end

---The queue of loot cards at the bottom of the screen
---@return UWBP_HUD_LootQueue_C|nil
function World.LootQueue()
    return read(World.Manager("ExplorationHUDWidget"), "WBP_HUD_LootQueue")
end

World.GAMEPLAY = "/Script/Engine.Default__GameplayStatics"

---Every actor of a class in the loaded areas; the engine keeps them by class
---@param class_path string e.g. /Game/Folder/BP_Thing.BP_Thing_C
---@return AActor[]
function World.Actors(class_path)
    local GI = ClientBP:GetGameInstance()
    local class = live(GI) and Assets.Find(class_path) or nil
    local library = class and Assets.Library(World.GAMEPLAY)
    if library == nil then return {} end
    local found, actors = {}, {}
    library:GetAllActorsOfClass(GI, class, found)
    for _, element in ipairs(found) do
        local actor = element:get()
        if live(actor) then table.insert(actors, actor) end
    end
    return actors
end

return World

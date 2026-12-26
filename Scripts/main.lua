Logger       = require "Logger"
Profiler     = require "Utils.Profiler"
Later        = require "Utils.Later"
Later.Install()
-- Game console (~): "ap_debug" turns detailed logging on or off for this session
pcall(RegisterConsoleCommandHandler, "ap_debug", function(_, _, output)
    local on = Logger.level ~= Logger.LEVELS.DEBUG
    Logger.level = on and Logger.LEVELS.DEBUG or Logger.LEVELS.INFO
    Logger:info("Detailed logging " .. (on and "on" or "off"))
    if output then pcall(output.Log, output, "Archipelago detailed logging " .. (on and "on" or "off")) end
    return true
end)
Hooks        = require "Hooks.index"
Data         = require "Data"
Debug        = require "Archipelago.Debug"
Storage      = require "Storage.index"              ---@type Storage
Inventory    = require "Game.Inventory"
Capacities   = require "Game.Capacities"
Characters   = require "Game.Characters"
Quests       = require "Game.Quests"
Save         = require "Game.Save"
ClientBP     = require "Game.ClientBP"
ConnectionUI = require "Game.ConnectionUI"
Battle       = require "Game.Battle"
CONSTANTS    = require "Constants.index"
Utils        = require "Utils.index"
local Commands = require "Commands"
Regions      = require "Constants.RegionConstants"
RuntimeState = require "RuntimeState"
Options      = require "Archipelago.Options"
MerchantLocations = require "Archipelago.MerchantLocations"
NewGameSetup = require "Game.NewGameSetup"
Goals        = require "Game.Goals"
Cosmetics    = require "Game.Cosmetics"
FeedFade     = require "Game.FeedFade"
GearLevels   = require "Game.GearLevels"
LootCards    = require "Game.LootCards"
Journals     = require "Game.Journals"
QuestRewards = require "Game.QuestRewards"
EscapeToContinent = require "Game.EscapeToContinent"

UEHelpers    = require "UEHelpers"



Archipelago          = require "Archipelago"
ArchipelagoSystem    = require "Archipelago.Init"
Archipelago.apSystem = ArchipelagoSystem

Commands:RegisterKeybinds()


print("[COE33AP - Before Connection] Main initialized")
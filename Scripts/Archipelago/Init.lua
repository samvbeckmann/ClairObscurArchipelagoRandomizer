local Config = require "Archipelago.Core.Config"
local APClient = require "Archipelago.Core.APClient"
local EventDispatcher = require "Archipelago.Core.EventDispatcher"
local Inbound = require "Archipelago.Inbound.index"
local PositionSync = require "Archipelago.Outbound.PositionSync"
local AbilityPopups = require "Game.AbilityPopups"
local CampCharacters = require "Game.CampCharacters"
local Assets = require "Utils.Assets"

-- Connection states
E_CLIENT_INFOS = {
    DISCONNECTED = 0,
    TRYING_TO_CONNECT = 1,
    CONNECTED = 2
}

local ArchipelagoSystem = {}

function ArchipelagoSystem:Initialize()
    -- Initialize config
    local config = Config
    config:Init()

    -- Create event dispatcher
    local eventDispatcher = EventDispatcher:New({
        logger = Logger
    })

    -- Create AP client
    local apClient = APClient:New({
        logger = Logger,
        config = config,
        eventDispatcher = eventDispatcher
    })

    -- Register handlers with dispatcher
    eventDispatcher:RegisterHandler("slotConnected", function(data)
        ExecuteInGameThread(function ()
            Inbound.SlotDataHandler:Handle(data)
        end)
    end)

    eventDispatcher:RegisterHandler("itemsReceived", function(data)
        ExecuteInGameThread(function ()
            Inbound.ItemsHandler:Handle(data)
        end)
    end)

    eventDispatcher:RegisterHandler("locationsChecked", function(data)
        ExecuteInGameThread(function ()
            Inbound.LocationsHandler:Handle(data)
        end)
    end)

    eventDispatcher:RegisterHandler("bounced", function(data)
        ExecuteInGameThread(function ()
            Inbound.DeathLinkHandler:Handle(data)
        end)
    end)

    eventDispatcher:RegisterHandler("json", function (data)
        ExecuteInGameThread(function ()
            Profiler.Measure("JSONHandler:Handle", Inbound.JSONHandler.Handle, Inbound.JSONHandler, data)
        end)
    end)

    eventDispatcher:RegisterHandler("onScouted", function(data)
        ExecuteInGameThread(function ()
            Inbound.ScoutedLocationHandler:Handle(data)
        end)
    end)


    -- Store references
    self.config = config
    self.apClient = apClient
    self.eventDispatcher = eventDispatcher

    -- Setup polling loop
    self:SetupPollingLoop()

    Logger:info("Archipelago system initialized")

    return self
end

function ArchipelagoSystem:SetupPollingLoop()
    local pollTicks = 0
    local pollHandle
    pollHandle = LoopInGameThreadWithDelay(250, function()
        if self.pendingToggle then
            self.pendingToggle = false
            self:ToggleConnection()
        end

        if self.apClient.wantToConnect then
            if self.apClient.client then
                Profiler.Measure("APClient:Poll", self.apClient.Poll, self.apClient)
                Profiler.Measure("APClient:DrainPendingCalls", self.apClient.DrainPendingCalls, self.apClient)
                if Archipelago and Archipelago.waitingForSync and Archipelago:CanReceiveItems() then
                    if self.apClient:Sync() then
                        Archipelago.waitingForSync = false
                    end
                end
            else
                self.apClient:Connect()
            end
        end
    end)

    -- These loops are never cancelled from their own callbacks: doing that made UE4SS drop the engine-tick
    -- hook that runs every timer (see FeedFade:StartSlideLoop). They idle while
    -- disconnected and resume on a reconnect: this one also sets up new saves, without which no item is given.
    LoopInGameThreadWithDelay(500, function()
        if not self.apClient.wantToConnect then return end
        Storage:Flush()

        if Archipelago and Archipelago.pendingLocationsFlush and self:IsConnected() then
            Archipelago.pendingLocationsFlush = false
            Archipelago:SendAlreadyChecked()
        end

        if RuntimeState.needs_new_game_setup and Archipelago:IsInitialized() then
            RuntimeState.needs_new_game_setup = false
            NewGameSetup:Run()
        end

        AbilityPopups:Disable()
        CampCharacters:Tick()
    end)

    local itemLoop
    itemLoop = LoopInGameThreadWithDelay(100, function()
        Inbound.ItemsHandler:Drain()
        GearLevels:Tick()
        Cosmetics:Tick()
        FeedFade:Tick()
    end)

    PositionSync:Start()

    LoopInGameThreadWithDelay(1000 * 60 * 10, function()
        if not self.apClient.wantToConnect then return end
        Save:SaveGame()
    end)
end

--- Set connection configuration
---@param host string
---@param port string
---@param slot string
---@param password string
---@param deathlink boolean
function ArchipelagoSystem:SetConnectionConfig(host, port, slot, password, deathlink)
    self.config:SetConnection(host, port, slot, password, deathlink)

    -- Battle hooks read death link from Archipelago
    if Archipelago then
        Archipelago.death_link = deathlink
    end
end

--- Toggle connection
function ArchipelagoSystem:ToggleConnection()
    if self.apClient.wantToConnect then
        Logger:info("Disconnecting...")
        Storage:Flush()
        self.apClient:Disconnect()

        if Hooks then
            ExecuteInGameThread(function() Hooks:Unregister() end)
        end
    else
        Logger:info("Connecting...")
        Logger:startSession()
        Assets.Warm()
        self.apClient:Connect()
    end
end

--- Check if connected
---@return boolean
function ArchipelagoSystem:IsConnected()
    return self.apClient:IsConnected()
end

--- Get AP client
---@return APClient
function ArchipelagoSystem:GetClient()
    return self.apClient
end

-- Initialize and return
local system = ArchipelagoSystem:Initialize()

return system
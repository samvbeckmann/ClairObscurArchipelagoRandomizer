local Config = require "Archipelago.Core.Config"
local APClient = require "Archipelago.Core.APClient"
local EventDispatcher = require "Archipelago.Core.EventDispatcher"
local Inbound = require "Archipelago.Inbound.index"
local PositionSync = require "Archipelago.Outbound.PositionSync"
local AbilityPopups = require "Game.AbilityPopups"
local CampCharacters = require "Game.CampCharacters"
local Assets = require "Utils.Assets"

---Seconds between the main menu being ready and the automatic connection
local AUTO_CONNECT_DELAY = 2

local ArchipelagoSystem = {
    ---When to connect to the last server (os.clock), nil when that isn't planned
    ---@type number|nil
    autoConnectAt = nil,
    ---The main menu came up once: only the launch connects by itself, never a return to the main menu
    menuSeen = false,
}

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
        self:AutoConnect()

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
        Hooks:Tick()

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

---The settings of the next connection
---@param settings { address: string, slot: string, password: string, deathlink: boolean }
function ArchipelagoSystem:Configure(settings)
    self.config:SetConnection(settings.address, settings.slot, settings.password, settings.deathlink)
    -- Battle hooks read death link from Archipelago
    Archipelago.death_link = settings.deathlink
end

---The main menu and its Archipelago page are up: at launch, plan the connection to the last server
function ArchipelagoSystem:OnMenuReady()
    if self.menuSeen then return end
    self.menuSeen = true
    self.autoConnectAt = os.clock() + AUTO_CONNECT_DELAY
end

---Connects to the last server once the planned time has come
---@private
function ArchipelagoSystem:AutoConnect()
    if self.autoConnectAt == nil or os.clock() < self.autoConnectAt then return end
    self.autoConnectAt = nil
    if self.apClient.wantToConnect then return end

    local ok, settings = pcall(ConnectionUI.Saved, ConnectionUI)
    if not ok then
        Logger:warn("Reading the last connection failed: " .. tostring(settings))
        return
    end
    if settings == nil then return end

    Logger:info("Connecting to the last server")
    self:Configure(settings)
    self:ToggleConnection()
end

---The page's button: connects, or stops the connection (or the attempt) there is
---@param settings { address: string, slot: string, password: string, deathlink: boolean }
function ArchipelagoSystem:OnConnectPressed(settings)
    self.autoConnectAt = nil
    if not self.apClient.wantToConnect then
        local missing = ConnectionUI.Missing(settings)
        if missing then
            ConnectionUI:Show("DISCONNECTED", missing)
            return
        end
        self:Configure(settings)
    end
    self.pendingToggle = true
end

---Connects, or disconnects
---@private
function ArchipelagoSystem:ToggleConnection()
    if self.apClient.wantToConnect then
        Storage:Flush()
        self.apClient:Disconnect()
    else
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
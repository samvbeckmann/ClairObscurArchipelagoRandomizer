---@class ClientBP
local ClientBP = {}

local last_logs = {}
local cachedHelper = nil
local cachedGameInstance = nil
local cachedCinematicSystem = nil
local LEVEL_NAME_TTL = 0.5

local cachedLevelName = ""
local cachedLevelNameAt = -1

---A failed search for the helper isn't repeated for this long: each one walks every object (about 20 ms),
---and the chest hooks ask for it many times a second while a level loads
ClientBP.HELPER_MISS_TTL = 1.0
local helperMissAt = -math.huge

function ClientBP:GetHelper()
    if cachedHelper ~= nil and cachedHelper:IsValid() then
        return cachedHelper
    end
    cachedHelper = nil

    local now = os.clock()
    if now - helperMissAt < self.HELPER_MISS_TTL then return nil end

    local helper = Profiler.Track("search AP helper", FindFirstOf, CONSTANTS.BLUEPRINT.AP_HELPER) ---@type ABP_ArchipelagoHelper_C
    if helper ~= nil and helper:IsValid() then
        cachedHelper = helper
        return helper
    end

    helperMissAt = now
    return nil
end

---Whether a cutscene is playing. The cinematic system belongs to the player controller, so it is
---looked up again only after a level change makes the kept one invalid (call on the game thread).
---@return boolean
function ClientBP:IsPlayingCinematic()
    if cachedCinematicSystem == nil or not cachedCinematicSystem:IsValid() then
        local system = FindFirstOf(CONSTANTS.BLUEPRINT.CINEMATIC_SYSTEM)
        if system == nil or not system:IsValid() then
            cachedCinematicSystem = nil
            return false
        end
        cachedCinematicSystem = system
    end
    local ok, playing = pcall(function() return cachedCinematicSystem.IsPlayingCinematic end)
    return ok and playing == true
end

---The game instance lives for the whole session, so it is found once and kept.
---Finding it walks every object of the game, which can crash UE4SS while a level streams in or out.
---@return UBP_jRPG_GI_Custom_C | nil
function ClientBP:GetGameInstance()
    if cachedGameInstance ~= nil and cachedGameInstance:IsValid() then
        return cachedGameInstance
    end

    local GI = FindFirstOf(CONSTANTS.BLUEPRINT.GI_CUSTOM) ---@cast GI UBP_jRPG_GI_Custom_C

    if GI ~= nil and GI:IsValid() then
        cachedGameInstance = GI
        return GI
    end

    cachedGameInstance = nil
    Logger:error("Retrieving Game Instance fails")

    return nil
end

function ClientBP:CallHelper(method, ...)
    local args = { ... }

    local function Try()
        local helper = self:GetHelper() ---@cast helper ABP_ArchipelagoHelper_C
        if helper == nil then return false end

        return pcall(function() helper[method](helper, table.unpack(args)) end)
    end

    if Try() then return true end

    cachedHelper = nil

    if Try() then return true end

    Logger:warn("Helper call failed twice: " .. method)

    return false
end

---The IconAP key for an item's AP flags. IconAP only has 0 (filler), 1 (progression), 2 (useful) and 4 (trap),
---but the flags combine (3 is progression + useful), and finding a key the map doesn't have crashes the game.
---Progression wins over useful, useful over trap, like the AP clients colour items.
---@param flags integer|nil
---@return 0|1|2|4
function ClientBP.IconKey(flags)
    if type(flags) ~= "number" then return 0 end
    flags = math.floor(flags)
    if flags % 2 == 1 then return 1 end
    if math.floor(flags / 2) % 2 == 1 then return 2 end
    if math.floor(flags / 4) % 2 == 1 then return 4 end
    return 0
end

---@param classification integer AP item flags, combined or not
---@return any|nil icon nil when the helper actor is gone
function ClientBP:GetAPIcon(classification)
    local helper = self:GetHelper() ---@cast helper ABP_ArchipelagoHelper_C
    if helper == nil then return nil end

    local key = self.IconKey(classification)
    local ok, icon = pcall(function() return helper.IconAP:Find(key):get() end)
    if not ok then
        cachedHelper = nil
        return nil
    end

    return icon
end

---@return any|nil texture nil when the helper actor is gone
function ClientBP:GetSaveIconTexture()
    local helper = self:GetHelper() ---@cast helper ABP_ArchipelagoHelper_C
    if helper == nil then return nil end

    local ok, texture = pcall(function() return helper.BaguetteTexture end)
    if not ok then
        cachedHelper = nil
        return nil
    end

    return texture
end

function ClientBP:GetWBPConnectionSettings()
    local helper = FindFirstOf(CONSTANTS.BLUEPRINT.WBP_AP_SETTINGS) ---@type UWBP_AP_ConnectionSettings_C
    if helper ~= nil and helper:IsValid() then
        return helper
    end

    return nil
end

--- Not used yet
---@param message string The styled string
function ClientBP:PushToLogger(message)
    table.insert(last_logs, message)
    if #last_logs > 10 then
        table.remove(last_logs, 1)
    end

    Profiler.Measure("ClientBP AddToLogger", self.CallHelper, self, "AddToLogger", message)
end

function ClientBP:FeetTrap()
    self:CallHelper("FeetTrap")
end

function ClientBP:IsLevel(name)
    return self:GetLevelName() == name
end

function ClientBP:GetLevelName()
    local now = os.clock()
    if now - cachedLevelNameAt < LEVEL_NAME_TTL then
        return cachedLevelName
    end

    -- The current world from the kept game instance: UEHelpers.GetWorld() finds the player controller with
    -- FindAllOf, a walk over every object that crashed UE4SS while the world map streamed areas in and out
    local GI = self:GetGameInstance()
    local world = GI and GI:GetWorld()
    if world == nil or not world:IsValid() then
        return cachedLevelName
    end

    cachedLevelName = Trim(world:GetFName():ToString())
    cachedLevelNameAt = now

    return cachedLevelName
end

function ClientBP:IsInitialized()
    local a = self:GetHelper() ---@cast a ABP_ArchipelagoHelper_C

    return a ~= nil
end

function ClientBP:ToggleConsole()
    self:CallHelper("ToggleConsole")
end

local VISIBILITY = { COLLAPSED = 1, HIT_TEST_INVISIBLE = 3 }
local CONNECTING_COLOR = { R = 0.81, G = 0.2, B = 0.0, A = 1.0 }

---How the top-left connection indicator looks for a status: hidden while
---connected, so it only shows up when there is something wrong
---@param status string A key of E_CLIENT_INFOS
---@return { visible: boolean, text: string|nil, color: table|nil }
function ClientBP.ConnectionIndicator(status)
    if status == "CONNECTED" then
        return { visible = false }
    end

    if status == "TRYING_TO_CONNECT" then
        return { visible = true, text = "Connecting to Archipelago...", color = CONNECTING_COLOR }
    end

    -- The helper's own red "Disconnected" text stays
    return { visible = true }
end

---Applies ConnectionIndicator to the widget the helper's SetConnection made
---@private
---@param status string
function ClientBP:ApplyConnectionIndicator(status)
    local helper = self:GetHelper() ---@cast helper ABP_ArchipelagoHelper_C
    if helper == nil then return end

    local look = ClientBP.ConnectionIndicator(status)
    local ok, err = pcall(function()
        local info = helper.ConnectionInformationRef
        if info == nil or not info:IsValid() then return end

        info:SetVisibility(look.visible and VISIBILITY.HIT_TEST_INVISIBLE or VISIBILITY.COLLAPSED)

        if look.text ~= nil then
            info.CommonTextBlock_33:SetText(FText(look.text))
        end
        if look.color ~= nil then
            info.CommonTextBlock_33:SetColorAndOpacity({ SpecifiedColor = look.color, ColorUseRule = 0 })
        end
    end)

    if not ok then
        Logger:warn("Updating the connection indicator failed: " .. tostring(err))
    end
end

function ClientBP:UpdateConnectionUI(status)
    ExecuteInGameThread(function()
        local statusEnum = E_CLIENT_INFOS[status]
        if statusEnum == nil then return end

        self:CallHelper("ChangeAPTextConnect", statusEnum)
        self:CallHelper("SetConnection", status == "CONNECTED")
        self:ApplyConnectionIndicator(status)
    end)
end

RegisterCustomEvent("ModLoader_Initiation", function(ctx)
    if Archipelago:IsInitialized() then
        for _, message in ipairs(last_logs) do
            ClientBP:CallHelper("AddToLogger", message)
        end
    end
end)

RegisterCustomEvent("RefreshUIFromLua", function (ctx)
    ClientBP:UpdateConnectionUI(ArchipelagoSystem:IsConnected() and "CONNECTED" or "DISCONNECTED")

    local wbp_settings = ClientBP:GetWBPConnectionSettings()
    if wbp_settings ~= nil then
        wbp_settings.TextVersion:SetText(FText(CONSTANTS.VERSION))
    end
end)

return ClientBP
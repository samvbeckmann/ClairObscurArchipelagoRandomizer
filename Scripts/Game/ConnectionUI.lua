---What the player sees of the Archipelago connection: the main menu page, the indicator in the top-left
---corner, and the details saved from the last connection.
---The Blueprint side (WBP_AP_ConnectionSettings) only saves the fields: every text and state of the page is set
---here, and Game/ConnectionPage has its buttons.
local ConnectionPage = require("Game.ConnectionPage")
local Trim = require("Utils.StringHelpers").Trim

---@alias ConnectionStatus "DISCONNECTED"|"TRYING_TO_CONNECT"|"CONNECTED"

---@class ConnectionUI
local ConnectionUI = {
    ---@type ConnectionStatus
    status = "DISCONNECTED",
    ---What went wrong, when something did
    ---@type string|nil
    problem = nil,
}

local VISIBILITY = { COLLAPSED = 1, HIT_TEST_INVISIBLE = 3 }
-- The menu's own palette: its gold when connected, greyed cream otherwise, and a muted red only for a problem
local GOLD  = { R = 0.838799, G = 0.623961, B = 0.366253, A = 1.0 }
local CREAM = { R = 0.45, G = 0.41, B = 0.34, A = 1.0 }
local RUST  = { R = 0.5, G = 0.13, B = 0.09, A = 1.0 }

---@param object UObject|nil
---@return boolean
local function IsLive(object)
    return object ~= nil and object:IsValid()
end

---The server address from the page's fields. The room page's "/connect archipelago.gg:12345" works as is.
---@param host string
---@param port string|nil Only filled in by settings saved before the two fields became one
---@return string address "" when there is no host
function ConnectionUI.Address(host, port)
    host = Trim((Trim(host or ""):gsub("^/connect%s+", "")))
    port = Trim(port or "")
    if host == "" or port == "" or host:find(":%d+$") then return host end
    return host .. ":" .. port
end

---What is missing before a connection can be tried
---@param settings { address: string, slot: string }
---@return string|nil
function ConnectionUI.Missing(settings)
    if settings.address == "" then return "Enter the server address first" end
    if settings.slot == "" then return "Enter your slot name first" end
    return nil
end

---How the page and the indicator look
---@param status ConnectionStatus
---@param problem string|nil
---@return { button: string, text: string, color: table, editable: boolean, indicator: string|nil }
function ConnectionUI.Look(status, problem)
    if status == "CONNECTED" then
        -- No indicator: it only shows up when something is wrong
        return { button = "Disconnect", text = "Connected", color = GOLD, editable = false }
    end
    if status == "TRYING_TO_CONNECT" then
        return {
            button = "Cancel", text = problem or "Connecting...", color = CREAM, editable = false,
            indicator = "Connecting to Archipelago...",
        }
    end
    return {
        button = "Connect", text = problem or "Not connected", color = problem and RUST or CREAM, editable = true,
        indicator = problem and ("Archipelago: " .. problem) or "Disconnected from Archipelago",
    }
end

---@param color table
---@return table
local function SlateColor(color)
    return { SpecifiedColor = color, ColorUseRule = 0 }
end

---@return AModActor_C|nil
local function GetModActor()
    local helper = ClientBP:GetHelper()
    if helper == nil then return nil end
    local actor = helper.ModActor
    return IsLive(actor) and actor or nil
end

---The main menu page, nil outside the main menu
---@return UWBP_AP_ConnectionSettings_C|nil
local function GetPage()
    local actor = GetModActor()
    local page = actor and actor.Settings
    return IsLive(page) and page or nil
end

---The details of the last connection, nil when there are none
---@return { address: string, slot: string, password: string, deathlink: boolean }|nil
function ConnectionUI:Saved()
    local actor = GetModActor()
    local data = actor and actor.SaveAPData
    if not IsLive(data) then return nil end

    local settings = {
        address = ConnectionUI.Address(data.last_host:ToString(), data.last_port:ToString()),
        slot = Trim(data.last_slot:ToString()),
        password = data.last_password:ToString(),
        deathlink = data.last_deathlink == true,
    }
    if ConnectionUI.Missing(settings) then return nil end
    return settings
end

---@param look table see ConnectionUI.Look
local function ApplyToIndicator(look)
    local helper = ClientBP:GetHelper()
    if helper == nil then return end

    local info = helper.ConnectionInformationRef
    if not IsLive(info) then return end

    info:SetVisibility(look.indicator and VISIBILITY.HIT_TEST_INVISIBLE or VISIBILITY.COLLAPSED)
    if look.indicator then
        info.CommonTextBlock_33:SetText(FText(look.indicator))
        info.CommonTextBlock_33:SetColorAndOpacity(SlateColor(look.color))
    end
end

---@param look table see ConnectionUI.Look
local function ApplyToPage(look)
    local page = GetPage()
    if page == nil then return end

    page.Text_isConnected:SetText(FText(look.text))
    page.Text_isConnected:SetColorAndOpacity(SlateColor(look.color))
    ConnectionPage:Apply(look)
end

---Shows the current status. Call on the game thread.
---@private
function ConnectionUI:Apply()
    local look = ConnectionUI.Look(self.status, self.problem)
    -- Makes the indicator when this level doesn't have it yet
    ClientBP:CallHelper("SetConnection", self.status == "CONNECTED")
    for _, apply in ipairs({ ApplyToIndicator, ApplyToPage }) do
        local ok, err = pcall(apply, look)
        if not ok then Logger:warn("Showing the connection status failed: " .. tostring(err)) end
    end
end

---@param status ConnectionStatus
---@param problem string|nil What went wrong, if something did
function ConnectionUI:Show(status, problem)
    local connected = status == "CONNECTED" and self.status ~= "CONNECTED"
    self.status, self.problem = status, problem
    ExecuteInGameThread(function()
        self:Apply()
        if connected then ConnectionPage:OnConnected() end
    end)
end

---The page was just built (its fields filled in from the last connection)
---@private
function ConnectionUI:OnPageReady()
    local page = GetPage()
    if page ~= nil then
        page.TextVersion:SetText(FText(CONSTANTS.VERSION))
        -- Settings saved with a separate port: show them as one address
        page.EditableTB_Host:SetText(FText(ConnectionUI.Address(
            page.EditableTB_Host:GetText():ToString(), page.EditableTB_Port:GetText():ToString())))
        page.EditableTB_Port:SetText(FText(""))
        ConnectionPage:Build(page)
    end
    self:Apply()
end

RegisterCustomEvent("RefreshUIFromLua", function()
    local ok, err = pcall(ConnectionUI.OnPageReady, ConnectionUI)
    if not ok then Logger:warn("Filling in the Archipelago page failed: " .. tostring(err)) end
    ArchipelagoSystem:OnMenuReady()
end)

RegisterCustomEvent("ConnectButtonPressed", function(_, param)
    local fields = param:get() ---@type FS_AP_Settings
    ArchipelagoSystem:OnConnectPressed({
        address = ConnectionUI.Address(
            fields.host_5_57D7FAAE4EE105D7FFBA43836D0EB068:ToString(),
            fields.port_6_667302EB4A0B1D65E7126FA80C5F37A9:ToString()),
        slot = Trim(fields.slot_8_F865C5C946B8CEFF2A3CBC95B903BC9C:ToString()),
        password = fields.password_9_29E90B5A490FB64EF37D899B7FE35702:ToString(),
        deathlink = fields.death_link_16_BD6444064CB7AF2080DA9F86599CD9A0,
    })
end)

return ConnectionUI

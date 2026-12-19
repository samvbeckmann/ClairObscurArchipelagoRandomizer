local FeedText = require("Archipelago.Inbound.FeedText")

---@class JSONHandler
local JSONHandler = {}

---This is the main entry point called by the EventDispatcher
---@param json_data table JSONMessagePart list
function JSONHandler:Handle(json_data)
    if not json_data then return end
    local client = Archipelago:GetClient()
    if client == nil then return end

    local info = client:GetPlayerInfo() or {}
    local lookup = {
        self_slot = info["number"], -- "slot" is the slot name
        player = function(slot) return client:GetPlayerNameFromID(slot) end,
        item = function(id, slot) return client:GetItemNameFromPlayerID(id, slot) end,
        location = function(id, slot) return client:GetLocationNameFromPlayerID(id, slot) end,
    }
    ClientBP:PushToLogger(FeedText.Build(json_data, lookup))
end

return JSONHandler

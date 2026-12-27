---Pickup looks
---Gives each item pickup (BP_Chest_Regular) the glow color of one of the game's own looks, based on the
---Archipelago tier of the item it holds, instead of one green for everything.
---
---The looks are the rows of the game's chest feedback DataTable (DT_ChestFeedbackParameters, one per item
---type). TIER_LOOKS names the row to use for each tier; a tier without a row keeps the old green.
---Only the row's color is used, set with the same calls as the green marker. Handing the whole row to the game
---(UpdateFeedbackParameters, which also carries its sounds and rumble) crashed UE4SS now and then.
---Ctrl+F3 cycles the nearest pickup through every look and Ctrl+F4 logs the table.

local LocationManager = require("Archipelago.Outbound.LocationManager")
local World = require("Utils.World")

---@class PickupLooks
local PickupLooks = {}

PickupLooks.CHEST_CLASS = "/Game/Gameplay/GPE/Chests/BP_Chest_Regular.BP_Chest_Regular_C"

---Feedback row name for each tier, picked in-game. nil keeps the green marker for that tier.
---Rows in DT_ChestFeedbackParameters: CharacterCustomization (red), Inventory, Key, Shard (all pink),
---Pictos (cyan), weapon (orange-red). Traps share the filler look so they can still surprise.
PickupLooks.TIER_LOOKS = {
    progression = "CharacterCustomization",
    useful = "Key",
    filler = "Pictos",
    trap = "Pictos",
}

PickupLooks.GREEN = { R = 0.0, G = 1.0, B = 0.0, A = 1.0 }

---Glow color of each row of DT_ChestFeedbackParameters, as logged by Ctrl+F4
PickupLooks.ROW_COLORS = {
    CharacterCustomization = { R = 1.00, G = 0.01, B = 0.01, A = 1.0 },
    Inventory = { R = 1.00, G = 0.14, B = 0.90, A = 1.0 },
    Key = { R = 1.00, G = 0.14, B = 0.90, A = 1.0 },
    Pictos = { R = 0.00, G = 0.85, B = 1.00, A = 1.0 },
    Shard = { R = 1.00, G = 0.14, B = 0.90, A = 1.0 },
    weapon = { R = 1.00, G = 0.11, B = 0.00, A = 1.0 },
}

---AP item flags by location id, for the pickups scouted this session
PickupLooks.flags = {}
---Location ids this session asked the server about, so their scout replies aren't treated as merchants
PickupLooks.scouting = {}


---The tier of an item from its AP flags: progression beats useful beats trap; nil when unknown
---@param flags integer|nil
---@return string|nil
function PickupLooks.Tier(flags)
    if type(flags) ~= "number" then return nil end
    flags = math.floor(flags)
    if flags % 2 == 1 then return "progression" end
    if math.floor(flags / 2) % 2 == 1 then return "useful" end
    if math.floor(flags / 4) % 2 == 1 then return "trap" end
    return "filler"
end

---The not-yet-checked pickup locations: chest rows of the location data that the server still has as missing
---@param locations LocationData[]
---@param getId fun(name: string): integer|nil
---@param missing integer[]
---@return integer[]
function PickupLooks.PickupLocationIds(locations, getId, missing)
    local isMissing = {}
    for _, id in ipairs(missing or {}) do isMissing[id] = true end

    local ids, seen = {}, {}
    for _, row in pairs(locations or {}) do
        if row.type == "Chest" then
            local id = getId(row.name)
            if id ~= nil and id >= 0 and isMissing[id] and not seen[id] then
                seen[id] = true
                table.insert(ids, id)
            end
        end
    end
    return ids
end

---Asks the server what every unchecked pickup holds (no hints are created)
function PickupLooks:Scout()
    if not Archipelago:IsConnected() then return end
    local client = Archipelago:GetClient()
    local ids = self.PickupLocationIds(Data.locations, function(name) return client:GetLocationId(name) end,
        client.client and client.client.missing_locations or {})
    if #ids == 0 then return end

    for _, id in ipairs(ids) do self.scouting[id] = true end
    client:ScoutLocations(ids, 0)
    Logger:info(string.format("Pickup looks: scouting %d pickups", #ids))
end

---Takes a scout reply if it's one of ours
---@param item NetworkItem
---@return boolean handled
function PickupLooks:TakeScout(item)
    if not self.scouting[item.location] then return false end
    self.flags[item.location] = item.flags
    self.pendingRefresh = true
    return true
end

---Re-applies every loaded pickup's look once scout replies are in
function PickupLooks:FinishScouts()
    if not self.pendingRefresh then return end
    self.pendingRefresh = false
    ExecuteInGameThread(function() self:RefreshAll() end)
end

---The location id a pickup sends when looted
---@param chest ABP_Chest_Regular_C
---@return integer|nil
function PickupLooks:LocationId(chest)
    local ok, name = pcall(function() return chest.ChestSetupHandle.RowName:ToString() end)
    if not ok or name == nil then return nil end
    -- Straight from the location table: GetLocationFromAPData waits for the AP helper, which a new level
    -- builds after the pickups that load with it, so those all kept the green
    local location = LocationManager:GetLocationFromTable(name)
    return location and location.id or nil, name
end

---The feedback row a pickup should use, or nil to keep the green marker
---@param chest ABP_Chest_Regular_C
---@return string|nil
function PickupLooks:RowFor(chest)
    local id, rowName = self:LocationId(chest)
    local tier = id and self.Tier(self.flags[id])
    if tier == nil then self:NoteGreen(rowName, id) end
    return tier and self.TIER_LOOKS[tier] or nil
end

PickupLooks.greenNoted = {}

---Logs, once per pickup, why it keeps the green marker
---@param rowName string|nil
---@param id integer|nil
function PickupLooks:NoteGreen(rowName, id)
    local key = tostring(rowName)
    if self.greenNoted[key] then return end
    self.greenNoted[key] = true
    local why = rowName == nil and "no row name"
        or id == nil and "not a location of this seed"
        or "not scouted (checked, or the server's reply hasn't come)"
    Logger:debug(("Pickup looks: %s stays green: %s"):format(key, why))
end

---Gives a pickup a row's glow color
---@return boolean applied
function PickupLooks:ApplyRow(chest, rowName)
    local color = self.ROW_COLORS[rowName]
    if color == nil then
        Logger:warn("Pickup looks: no color for row " .. tostring(rowName))
        return false
    end
    self:ApplyColor(chest, color)
    return true
end

---Sets a pickup's glow and its opening burst to a color
---@param chest ABP_Chest_Regular_C
---@param color FLinearColor
function PickupLooks:ApplyColor(chest, color)
    chest.ColorWhenOpening.R = color.R
    chest.ColorWhenOpening.G = color.G
    chest.ColorWhenOpening.B = color.B

    local fx = chest.FX_Chest
    if fx then
        fx:SetColorParameter(FName("Color"), color)
        chest:UpdateVisuals()
    end
end

---The old marker: green glow, blue burst
function PickupLooks:ApplyGreen(chest)
    chest.ColorWhenOpening.R = 0
    chest.ColorWhenOpening.G = 0
    chest.ColorWhenOpening.B = 1

    local fx = chest.FX_Chest
    if fx then
        fx:SetColorParameter(FName("Color"), self.GREEN)
        chest:UpdateVisuals()
    end
end

---@param chest ABP_Chest_Regular_C
function PickupLooks:Apply(chest)
    if chest == nil or not chest:IsValid() then return end
    local rowName = self:RowFor(chest)
    if rowName == nil or not self:ApplyRow(chest, rowName) then
        self:ApplyGreen(chest)
    end
end

function PickupLooks:RefreshAll()
    if not Archipelago:IsConnected() then return end
    for _, chest in ipairs(World.Actors(self.CHEST_CLASS)) do
        self:Apply(chest)
    end
end

return PickupLooks

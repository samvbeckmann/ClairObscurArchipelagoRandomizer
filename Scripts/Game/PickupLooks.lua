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

---@class PickupLooks
local PickupLooks = {}

PickupLooks.CHEST_CLASS = "BP_Chest_Regular_C"
PickupLooks.ROW_STRUCT_MATCH = "ChestFeedback"

---Feedback row name for each tier, picked in-game. nil keeps the green marker for that tier.
---Rows in DT_ChestFeedbackParameters: CharacterCustomization (red), Inventory, Key, Shard (all pink),
---Pictos (cyan), weapon (orange-red). Traps share the filler look so they can still surprise.
PickupLooks.TIER_LOOKS = {
    progression = "CharacterCustomization",
    useful = "Key",
    filler = "Pictos",
    trap = "Pictos",
}

---Location types whose pickups are BP_Chest_Regular, so they get a tier look
PickupLooks.PICKUP_TYPES = { Chest = true, Dive = true }
---The row name every world map dive pickup shares; each is told apart by where it is
PickupLooks.DIVE_ROW = "Chest_Generic_5xLuminaPoint"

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

PickupLooks.feedbackTable = nil
PickupLooks.cycleIndex = 0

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

---The not-yet-checked pickup locations: chest and dive rows of the location data that the server still has as missing
---@param locations LocationData[]
---@param getId fun(name: string): integer|nil
---@param missing integer[]
---@return integer[]
function PickupLooks.PickupLocationIds(locations, getId, missing)
    local isMissing = {}
    for _, id in ipairs(missing or {}) do isMissing[id] = true end

    local ids, seen = {}, {}
    for _, row in pairs(locations or {}) do
        if PickupLooks.PICKUP_TYPES[row.type] then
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

---The game's chest feedback DataTable, found once
---@return UDataTable|nil
function PickupLooks:FindTable()
    if self.feedbackTable ~= nil and self.feedbackTable:IsValid() then return self.feedbackTable end

    for _, dt in ipairs(FindAllOf("DataTable") or {}) do
        local ok, name = pcall(function() return dt:GetRowStruct():GetFName():ToString() end)
        if ok and name and name:find(self.ROW_STRUCT_MATCH) then
            self.feedbackTable = dt
            Logger:info("Pickup looks: feedback table is " .. dt:GetFullName())
            return dt
        end
    end
    Logger:warn("Pickup looks: no chest feedback DataTable found")
    return nil
end

---@return string[]
function PickupLooks:RowNames()
    local dt = self:FindTable()
    if dt == nil then return {} end
    local names = {}
    for _, name in ipairs(dt:GetRowNames() or {}) do
        table.insert(names, type(name) == "string" and name or name:ToString())
    end
    table.sort(names)
    return names
end

---The AP name of the dive closest to a position
---@param pos {X: number, Y: number}
---@param dives table<string, {X: number, Y: number, NAME_AP: string}>
---@return string|nil
function PickupLooks.NearestDive(pos, dives)
    local best, bestDist = nil, math.huge
    for _, dive in pairs(dives or {}) do
        local d = (dive.X - pos.X) ^ 2 + (dive.Y - pos.Y) ^ 2
        if d < bestDist then best, bestDist = dive.NAME_AP, d end
    end
    return best
end

---The location id a pickup sends when looted
---@param chest ABP_Chest_Regular_C
---@return integer|nil
function PickupLooks:LocationId(chest)
    local ok, name = pcall(function() return chest.ChestSetupHandle.RowName:ToString() end)
    if not ok or name == nil then return nil end

    -- Dives share one row name. Match by the pickup's own spot: the player can be anywhere while it loads in
    if name == self.DIVE_ROW then
        local okPos, pos = pcall(function() return chest:K2_GetActorLocation() end)
        local diveName = okPos and pos and self.NearestDive(pos, CONSTANTS.GAME.WORLDMAP_DIVE_POSITION)
        if diveName == nil then return nil end
        local id = Archipelago:GetClient():GetLocationId(diveName)
        return (id ~= nil and id >= 0) and id or nil
    end
    local location = LocationManager:GetLocationFromAPData(name, false)
    return location and location.id or nil
end

---The feedback row a pickup should use, or nil to keep the green marker
---@param chest ABP_Chest_Regular_C
---@return string|nil
function PickupLooks:RowFor(chest)
    local id = self:LocationId(chest)
    local tier = id and self.Tier(self.flags[id])
    return tier and self.TIER_LOOKS[tier] or nil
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
    local rowName = Profiler.Track("chest look: RowFor", self.RowFor, self, chest)
    if rowName == nil or not Profiler.Track("chest look: ApplyRow", self.ApplyRow, self, chest, rowName) then
        Profiler.Track("chest look: ApplyGreen", self.ApplyGreen, self, chest)
    end
end

function PickupLooks:RefreshAll()
    if not Archipelago:IsConnected() then return end
    for _, chest in ipairs(FindAllOf(self.CHEST_CLASS) or {}) do
        self:Apply(chest)
    end
end

---The pickup closest to the player
function PickupLooks:Nearest()
    local pos = Characters:GetPosition()
    if pos == nil then return nil end
    local best, bestDist = nil, math.huge
    for _, chest in ipairs(FindAllOf(self.CHEST_CLASS) or {}) do
        if chest:IsValid() then
            local loc = chest:K2_GetActorLocation()
            local d = (loc.X - pos.X) ^ 2 + (loc.Y - pos.Y) ^ 2 + (loc.Z - pos.Z) ^ 2
            if d < bestDist then best, bestDist = chest, d end
        end
    end
    return best
end

local function say(msg)
    Logger:info(msg)
    pcall(function() ClientBP:PushToLogger(msg) end)
end

---Debug (Ctrl+F3): shows the next feedback row on the nearest pickup
function PickupLooks:CycleNearest()
    local names = {}
    for name in pairs(self.ROW_COLORS) do table.insert(names, name) end
    table.sort(names)
    if #names == 0 then return say("Pickup looks: no feedback rows found") end
    local chest = self:Nearest()
    if chest == nil then return say("Pickup looks: no pickup nearby") end

    self.cycleIndex = self.cycleIndex % #names + 1
    local name = names[self.cycleIndex]
    if self:ApplyRow(chest, name) then
        say(string.format("Pickup look %d/%d: %s", self.cycleIndex, #names, name))
    else
        say("Pickup look " .. name .. " could not be applied (see log)")
    end
end

---Debug (Ctrl+F4): logs every feedback row
function PickupLooks:DumpTable()
    local dt = self:FindTable()
    if dt == nil then return say("Pickup looks: no feedback table found") end
    for _, name in ipairs(self:RowNames()) do
        local row = dt:FindRow(name)
        local ok, desc = pcall(function()
            local c = row.FXColor_4_863F4CE04C76F3EE8B2605A019D97AF8
            return string.format("type %d, fx color (%.2f, %.2f, %.2f)",
                row.ItemType_20_FDE67EEA4C60DB45C413E8BF19C3F900, c.R, c.G, c.B)
        end)
        Logger:info(string.format("Pickup look row %s: %s", name, ok and desc or tostring(desc)))
    end
    say(string.format("Pickup looks: %d rows written to the log", #self:RowNames()))
end

return PickupLooks

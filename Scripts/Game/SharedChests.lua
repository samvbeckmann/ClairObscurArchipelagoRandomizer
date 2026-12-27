local LocationManager = require("Archipelago.Outbound.LocationManager")
---Chests the game's levels gave the same object id, two by two.
---The game keeps one "opened" flag per id, so opening one chest of a pair removed the other for good, though each is
---its own check. Before an area loads, the flag is set to whether that area's own check was sent.
---@class SharedChests
local SharedChests = {}

---The check of each chest (AP location name), by object id, then by the area's name and level
---@type table<string, table<string, string>>
SharedChests.CHECKS = {
    ["ObjectID_5AD6589943A910E3997FCEBF9E7925A6"] = {
        EsquieNest = "Esquies Nest: Get Outta My Way! - Go right from Sunniso",
        LevelMain_EsquieNest = "Esquies Nest: Get Outta My Way! - Go right from Sunniso",
        Monolith_Interior_Climb = "Monolith: Tainted Lumiere - Left before Expedition Flag",
        Level_Monolith_Interior_Climb_Main = "Monolith: Tainted Lumiere - Left before Expedition Flag",
    },
    ["ObjectID_111E45CE471F12BD070F5C927A6265EB"] = {
        AncientSanctuary = "Ancient Sanctuary: Entrance - Across bridge",
        Level_AncientSanctuary_Main_V2 = "Ancient Sanctuary: Entrance - Across bridge",
        ForgottenBattlefield = "Forgotten Battlefield: Fort Ruins - In left ruins near dead end",
        Level_Main_ForgottenBattlefield_V2 = "Forgotten Battlefield: Fort Ruins - In left ruins near dead end",
    },
    ["ObjectID_F1CCF57E4E046E698A420D92F7802628"] = {
        SmallLevel_Reacher = "The Crows: Item",
        SmallLevel_RZ_Zone_01 = "The Crows: Item",
        SmallLevel_Visages = "Isle of the Eyes: On top of the central plateau",
        SmallLevel_MF_Zone_01 = "Isle of the Eyes: On top of the central plateau",
    },
}

---Set the flags of the chests in an area about to load
---(a seed made before a check existed doesn't have it: its chest is left alone)
---@param level string the area's name or its level's, as the game's ChangeMap functions take them
function SharedChests:Sync(level)
    if not Archipelago:IsInitialized() then return end
    for object_id, checks in pairs(self.CHECKS) do
        local check = checks[level]
        local id = check and Archipelago:GetClient():GetLocationId(check)
        if id ~= nil and id >= 0 then
            local opened = LocationManager:IsIdChecked(id)
            local ok, err = pcall(self.SetOpened, self, object_id, opened)
            if not ok then Logger:error(("Shared chest %q: %s"):format(check, tostring(err))) end
        end
    end
end

---@param object_id string
---@param opened boolean
function SharedChests:SetOpened(object_id, opened)
    local GI = ClientBP:GetGameInstance()
    if GI == nil or not GI:IsValid() then return end
    local key = FName(object_id)
    -- Find fails on an id the map doesn't have: a chest never opened
    local known, current = pcall(function() return GI.InteractedObjects:Find(key):get() end)
    if (known and current == true) == opened then return end
    GI.InteractedObjects:Add(key, opened)
    Logger:info(("Shared chest %s set to %s"):format(object_id, opened and "opened" or "not opened"))
end

return SharedChests

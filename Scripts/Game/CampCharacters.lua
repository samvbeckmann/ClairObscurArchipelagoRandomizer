local Assets = require("Utils.Assets")
---Keeps one set of characters in camp.
---The camp has a separate set of characters (a data layer) for each main story step. The level's
---BP_ConditionalDataLayersManager shows the set of step N+1 when step N is completed and hides the set of step N,
---which leaves exactly one when the story is played in order. Here the steps are completed in any order, and every
---gap leaves another set standing: two or three of Maelle, Lune and the others. Only the furthest set is kept.
---@class CampCharacters
local CampCharacters = {}

CampCharacters.LEVEL = "Level_Camp_Main"

local LAYERS = "/Game/Levels/WorldMap/Camps/DataLayers/"

---EDataLayerRuntimeState
local UNLOADED, ACTIVATED = 0, 2

---Every set, in story order. DS_Aftermath replaces the set of step 13 after the Paintress.
CampCharacters.SETS = {
    "DataLayer_Camp_Characters/DataLayer_Camp_Characters_3_Goblu",
    "DataLayer_Camp_Characters/DataLayer_Camp_Characters_4_AncientSanctuary",
    "DataLayer_Camp_Characters/DataLayer_Camp_Characters_5_GestralVillage",
    "DataLayer_Camp_Characters/DataLayer_Camp_Characters_6_EsquieNest",
    "DataLayer_Camp_Characters/DataLayer_Camp_Characters_7_SeaCliff",
    "DataLayer_Camp_Characters/DataLayer_Camp_Characters_8_ForgottenBattlefield",
    "DataLayer_Camp_Characters/DataLayer_Camp_Characters_9_MonocoStation",
    "DataLayer_Camp_Characters/DataLayer_Camp_Characters_10_OldLumiere",
    "DataLayer_Camp_Characters/DataLayer_Camp_Characters_11_Axon1",
    "DataLayer_Camp_Characters/DataLayer_Camp_Characters_12_Axon2",
    "DataLayer_Camp_Characters/DataLayer_Camp_Characters_13_EnterTheMonolith",
    "DataLayer_Camp_Characters/DataLayer_Camp_Characters_14_DefeatThePaintress",
    "DataLayer_Camp_DS_Aftermath",
    "DataLayer_Camp_Characters/DataLayer_Camp_Characters_16_GoBackToLumiereAndDefeatRenoir",
}

---The sets to hide: every active one but the last
---@param active integer[] indexes in SETS, ascending
---@return integer[]
function CampCharacters.Surplus(active)
    local surplus = {}
    for i = 1, #active - 1 do surplus[i] = active[i] end
    return surplus
end

---@param object UObject|nil
local function valid(object)
    return object ~= nil and object:IsValid()
end

---Path of a set's asset ("<package>.<name>")
---@param set string
---@return string
function CampCharacters.AssetPath(set)
    return LAYERS .. set .. "." .. set:match("[^/]+$")
end

---The layer of each set in the loaded camp, looked up once per camp visit
---@param manager UDataLayerManager
---@return table<integer, UDataLayerInstance> by index in SETS
function CampCharacters:Instances(manager)
    local address = manager:GetAddress()
    if self.address == address then return self.instances end
    local instances = {}
    for i, set in ipairs(self.SETS) do
        local asset = Assets.Find(self.AssetPath(set))
        local instance = asset and manager:GetDataLayerInstanceFromAsset(asset) or nil
        if valid(instance) then instances[i] = instance end
    end
    self.address, self.instances = address, instances
    return instances
end

---Hides the surplus sets of the loaded camp
---@return integer hidden
function CampCharacters:Apply()
    local library = Assets.Library(Assets.WORLD_PARTITION_LIBRARY) ---@cast library UWorldPartitionBlueprintLibrary
    local GI = ClientBP:GetGameInstance()
    if not valid(library) or not valid(GI) then return 0 end
    local manager = library:GetDataLayerManager(GI)
    if not valid(manager) then return 0 end

    local active, instances = {}, self:Instances(manager)
    for i = 1, #self.SETS do
        local instance = instances[i]
        if valid(instance) and manager:GetDataLayerInstanceRuntimeState(instance) == ACTIVATED then
            table.insert(active, i)
        end
    end

    local surplus = self.Surplus(active)
    for _, i in ipairs(surplus) do
        local done = manager:SetDataLayerInstanceRuntimeState(instances[i], UNLOADED, false)
        Logger:info(("Camp: hiding extra characters %s%s"):format(self.SETS[i]:match("[^/]+$"),
            done and "" or " (refused)"))
    end
    return #surplus
end

---Called twice a second: the game shows sets when the camp loads and again when a story step completes there
function CampCharacters:Tick()
    if ClientBP:GetLevelName() ~= self.LEVEL then
        self.address, self.instances = nil, nil
        return
    end
    local ok, err = pcall(self.Apply, self)
    if not ok and not self.warned then
        self.warned = true -- tried again next time, but reported once
        Logger:warn("Camp: could not hide extra characters: " .. tostring(err))
    end
end

return CampCharacters

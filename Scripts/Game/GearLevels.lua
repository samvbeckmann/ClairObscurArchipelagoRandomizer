---Progressive Weapon/Pictos Upgrades
---Every owned weapon (or picto) sits at the level its upgrade count gives, on the curve the apworld sends
---Counts are rebuilt from the server's received items (one per item index), so reloading a save never double counts
---@class GearLevels
local GearLevels = {}

GearLevels.WEAPON = "weapon"
GearLevels.PICTOS = "pictos"

GearLevels.UPGRADE_KIND = {
    ["Progressive Weapon Upgrade"] = GearLevels.WEAPON,
    ["Progressive Pictos Upgrade"] = GearLevels.PICTOS,
}

---Vanilla Chroma Catalysts: gear levels only come from upgrades
GearLevels.CATALYSTS = {
    UpgradeMaterial_Level1 = true, UpgradeMaterial_Level2 = true, UpgradeMaterial_Level3 = true,
    UpgradeMaterial_Level4 = true, UpgradeMaterial_Level5 = true,
}

GearLevels.levels = {}
GearLevels.seen = {}
GearLevels.dirty = false
GearLevels.last_map = nil

---@param levels integer[]|nil level reached with 0, 1, 2... upgrades (slot data upgrade_levels)
function GearLevels:Load(levels)
    self.levels = levels or {}
    self.seen = {}
    self.dirty = true
end

---@return boolean enabled false for a seed generated without progressive upgrades
function GearLevels:IsEnabled()
    return #self.levels > 0
end

---Remember the upgrades among received items
---@param items table[] network items, with index and item (id)
---@param name_of fun(id: integer): string|nil
---@return boolean changed true when an upgrade was new
function GearLevels:Observe(items, name_of)
    local changed = false
    for _, item in ipairs(items) do
        if item.index ~= nil and self.seen[item.index] == nil then
            local kind = self.UPGRADE_KIND[name_of(item.item) or ""]
            if kind ~= nil then
                self.seen[item.index] = kind
                changed = true
            end
        end
    end
    if changed then self.dirty = true end
    return changed
end

---@param kind string GearLevels.WEAPON or GearLevels.PICTOS
---@return integer
function GearLevels:Count(kind)
    local count = 0
    for _, seen_kind in pairs(self.seen) do
        if seen_kind == kind then count = count + 1 end
    end
    return count
end

---@param kind string
---@return integer|nil level nil when progressive upgrades are off
function GearLevels:Level(kind)
    if not self:IsEnabled() then return nil end
    local received = math.min(self:Count(kind), #self.levels - 1)
    return self.levels[received + 1]
end

---@param class_name string item instance class
---@return string|nil kind
function GearLevels:KindOfClass(class_name)
    if class_name:find("Gear_Weapon", 1, true) then return self.WEAPON end
    if class_name:find("Gear_Pictos", 1, true) then return self.PICTOS end
    return nil
end

---@param item_type string items.json type
---@return string|nil kind
function GearLevels:KindOfType(item_type)
    if item_type == "Weapon" then return self.WEAPON end
    if item_type == "Picto" then return self.PICTOS end
    return nil
end

---Whether an item the game adds can change gear levels, so the inventory needs a pass of ApplyAll
---@param internal_name string
---@param type_by_internal_name table<string, string> items.json type of each internal name
---@return boolean
function GearLevels:AffectsLevels(internal_name, type_by_internal_name)
    local item_type = type_by_internal_name[internal_name]
    -- Unknown items might be gear: re-level to be safe
    return item_type == nil or self:KindOfType(item_type) ~= nil
end

---Set every owned weapon and picto to its level
---@return integer changed
function GearLevels:ApplyAll()
    if not self:IsEnabled() then return 0 end
    local GI = ClientBP:GetGameInstance()
    if GI == nil then return 0 end
    local system = GI.InventorySystem
    if system == nil or not system:IsValid() then return 0 end

    local targets = { [self.WEAPON] = self:Level(self.WEAPON), [self.PICTOS] = self:Level(self.PICTOS) }
    local changed = 0
    system.ItemInstances:ForEach(function(_, value)
        local ok, err = pcall(function()
            local instance = value:get()
            local kind = self:KindOfClass(instance:GetClass():GetFName():ToString())
            if kind == nil then return end
            if instance:GetCurrentLevel() ~= targets[kind] then
                instance:ChangeLevel(targets[kind], "Archipelago")
                changed = changed + 1
            end
        end)
        if not ok then Logger:error("GearLevels:ApplyAll " .. tostring(err)) end
    end)

    local log = changed > 0 and Logger.info or Logger.debug
    log(Logger, ("Gear levels: weapons %d (%d upgrades), pictos %d (%d upgrades), %d changed")
        :format(targets[self.WEAPON], self:Count(self.WEAPON), targets[self.PICTOS], self:Count(self.PICTOS), changed))
    return changed
end

---Called from the item loop: re-apply after new upgrades, new gear or a map load
function GearLevels:Tick()
    if not self:IsEnabled() or not Archipelago:CanReceiveItems() then return end

    local map = ClientBP:GetLevelName()
    if map ~= self.last_map then
        self.last_map = map
        self.dirty = true
    end

    if self.dirty then
        self.dirty = false
        Profiler.Measure("GearLevels:ApplyAll", self.ApplyAll, self)
    end
end

return GearLevels

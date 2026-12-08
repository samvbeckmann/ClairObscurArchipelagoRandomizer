---Outfits and hairstyles shuffled into the item pool (cosmetic_shuffle option)
---Only the cosmetics listed in the slot data are shuffled: the game must not give those on its own
---@class Cosmetics
---@field shuffled table<string, boolean> Internal names (SkinX_Y / FaceX_Y) shuffled in this seed
local Cosmetics = {
    shuffled = {},
}

Cosmetics.TYPES = { ["Outfit"] = true, ["Hairstyle"] = true }

---Build the set of shuffled cosmetics from the AP item names sent in the slot data
---@param ap_names string[]|nil `shuffled_cosmetics` from the slot data
---@param items_by_AP_name table<string, ItemData> Data.items_by_AP_name
function Cosmetics:Load(ap_names, items_by_AP_name)
    self.shuffled = {}

    for _, name in ipairs(ap_names or {}) do
        local item = items_by_AP_name[name]
        if item ~= nil and self.TYPES[item.type] then
            self.shuffled[item.internal_name] = true
        else
            Logger:warn("Unknown shuffled cosmetic in slot data: " .. tostring(name))
        end
    end
end

---True if the game must not give this item itself (it comes from Archipelago)
---@param internal_name string
---@return boolean
function Cosmetics:IsShuffled(internal_name)
    return self.shuffled[internal_name] == true
end

---Merchant rows that sell a shuffled cosmetic, so they can be removed from the shop
---@param rows table<integer, {row_name: string, item: string}> Rows of a merchant datatable
---@return string[] row_names
function Cosmetics:MerchantRowsToRemove(rows)
    local to_remove = {}
    for _, row in ipairs(rows) do
        if self:IsShuffled(row.item) then
            table.insert(to_remove, row.row_name)
        end
    end
    return to_remove
end

---How many cosmetics are shuffled
---@return integer
function Cosmetics:Count()
    local count = 0
    for _ in pairs(self.shuffled) do count = count + 1 end
    return count
end

return Cosmetics

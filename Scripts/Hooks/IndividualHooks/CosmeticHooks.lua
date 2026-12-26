local Assets = require("Utils.Assets")
---Cosmetic shuffle hooks: merchants stop selling the outfits and hairstyles that come from Archipelago
---(With shopsanity, ShopHooks already replaces every merchant table, so this is only registered without it)
---@class CosmeticHooks
local CosmeticHooks = {}

local MERCHANT_DT_ROOT = "/Game/Gameplay/Inventory/Merchant/Merchants_Content_DT/"

---Register all cosmetic hooks
---@param hookManager HookManager
function CosmeticHooks:Register(hookManager)
    hookManager:Register(
        "/Game/Gameplay/DialogueSystem/BP_DialogueSystemComponent.BP_DialogueSystemComponent_C:ActivateDialogue",
        self:RemoveShuffledCosmeticsFromMerchants(),
        "Cosmetics - Remove shuffled cosmetics from merchants"
    )

    Logger:info("Cosmetic hooks registered")
end

---Merchants are opened through a dialogue: strip the shuffled cosmetics from every merchant table of the level
function CosmeticHooks:RemoveShuffledCosmeticsFromMerchants()
    return function()
        if not Archipelago:IsInitialized() then return end

        local level_asset_name = ClientBP:GetLevelName()
        for _, datatable_path in ipairs(Regions.DATATABLES_BY_LEVEL_ASSET[level_asset_name] or {}) do
            local datatable = Assets.Find(MERCHANT_DT_ROOT .. datatable_path) ---@cast datatable UDataTable
            if datatable == nil or not datatable:IsValid() then
                goto next_datatable
            end

            local rows = {}
            datatable:ForEachRow(function(row_name, row)
                local item = row.ItemRowName_18_22FD2F5E42C1473FBA6AB9BF09E4890C:ToString()
                table.insert(rows, { row_name = tostring(row_name), item = item })
            end)

            for _, row_name in ipairs(Cosmetics:MerchantRowsToRemove(rows)) do
                datatable:RemoveRow(row_name)
                Logger:info(("Removed shuffled cosmetic %s from %s"):format(row_name, datatable_path))
            end

            ::next_datatable::
        end
    end
end

return CosmeticHooks

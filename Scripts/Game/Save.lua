local Cached = require("Utils.Cached")
---@class Save
local Save = {}

local BluePrintName = "BP_SaveManager_C"

function Save:SaveGame()
    ExecuteInGameThread(function()
        local savemanager = Cached.First(CONSTANTS.BLUEPRINT.SAVE_MANAGER)
        if savemanager == nil or not savemanager:IsValid() then
            Logger:error("Impossible to save: SaveManager nil")
            return
        end
        savemanager:RequestSaveInternal(true, "Archipelago needed to save internal")
    end)
end

---This function calls just GetAllNamedIDs and the hook function will do the rest.
---@param flag_name string
---@param boolean_value boolean
function Save:WriteFlagByName(flag_name, boolean_value)
    ---@type UBP_jRPG_GI_Custom_C
    local GI = Cached.First(CONSTANTS.BLUEPRINT.GI_CUSTOM) 
    if GI == nil then return false end

    RuntimeState:QueueNamedIdWrite(flag_name, boolean_value)
    GI:GetAllNamedIDs({})
end

return Save
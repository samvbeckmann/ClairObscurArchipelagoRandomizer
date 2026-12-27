local World = require("Utils.World")
---UI related hooks 
---@class UIHooks
local UIHooks = {}

---Register all inventory hooks
---@param hookManager HookManager
function UIHooks:Register(hookManager)

    hookManager:Register(
        "/Game/Gameplay/Audio/BP_AudioControlSystem.BP_AudioControlSystem_C:OnPauseMenuOpened",
        function (_)
            if not Archipelago:IsInitialized() then return end

            local menu = World.Manager("PauseMenuWidget") ---@cast menu UWBP_PauseMenu_C|nil
            -- The game's hidden teleport button: Escape to Continent is built from it
            local template = menu and menu.TeleportPlayerButton
            if template and template:IsValid() then
                EscapeToContinent:OnPauseMenu(template)
            else
                Logger:warn("Escape to Continent: the pause menu wasn't found")
            end
        end,
        "UI - Escape to Continent in the pause menu"
    )

    -- Clicks of the Escape to Continent button (a runtime widget, so no blueprint event is bound to it)
    local ok, err = pcall(hookManager.Register, hookManager,
        "/Script/CommonUI.CommonButtonBase:HandleButtonClicked",
        function (button)
            EscapeToContinent:OnButtonClicked(button:get())
        end,
        "UI - Escape to Continent button"
    )
    if not ok then Logger:error("Escape to Continent: click hook failed: " .. tostring(err)) end

    Logger:info("UI hooks registered")
end

return UIHooks
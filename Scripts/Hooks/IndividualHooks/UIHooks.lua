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

            local buttons = FindAllOf(CONSTANTS.BLUEPRINT.WBP_BASE_BUTTON) ---@cast buttons UWBP_BaseButton_C[]
            if buttons == nil then return end

            for _, value in ipairs(buttons) do
                local name = value:GetFName():ToString()
                if name == "TeleportPlayerButton" then
                    -- "I'm stuck" only shows while Escape to Continent can't (see EscapeToContinent:OnPauseMenu)
                    local content = value.ButtonContent
                    if content ~= nil and content:IsValid() then
                        local overlay = content:GetContent() ---@cast overlay UOverlay
                        if overlay ~= nil and overlay:IsValid() then
                        local wrapping_text = overlay:GetChildAt(0) ---@cast wrapping_text UWBP_WrappingText_C
                            if wrapping_text ~= nil and wrapping_text:IsValid() then
                                wrapping_text.ContentText = FText("I'm Stuck!")
                                wrapping_text:UpdateText()
                            end
                        end
                    end
                    EscapeToContinent:OnPauseMenu(value)
                end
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
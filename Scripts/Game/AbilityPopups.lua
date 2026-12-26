---Stops the full-screen "Esquie ability" popups.
---The game's notification widget shows one for every world map ability that is unlocked. The mod gives the abilities
---out as items, and restores them whenever a story step grants one, so the popups came at moments that had nothing
---to do with an unlock. The widget looks up what to show in a table by ability and shows nothing for one that isn't
---in it: the table is emptied. Its other popups (Painted Power, gradient attacks, relationships) use other tables.
---@class AbilityPopups
local AbilityPopups = {}

---Called twice a second, as the widget can be rebuilt with a full table, and right before the mod unlocks an ability
function AbilityPopups:Disable()
    local ok, err = pcall(function()
        local GI = ClientBP:GetGameInstance()
        local container = GI and GI.WBP_FullScreenNotificationContainer
        if container == nil or not container:IsValid() then return end

        local address = container:GetAddress()
        if self.address == address then return end
        container.WorldMapCapacitiesData:Empty()
        self.address = address
        Logger:info("Esquie ability popups turned off")
    end)
    if not ok and not self.warned then
        self.warned = true -- tried again next time, but reported once
        Logger:warn("Could not turn off the Esquie ability popups: " .. tostring(err))
    end
end

return AbilityPopups

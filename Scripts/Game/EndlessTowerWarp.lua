---Endless Tower warp (option endless_tower_warp)
---Adds a button under the pause menu's "I'm stuck" button:
---  outside the tower "Go to Endless Tower", inside it "Return to Expedition Flag"
---  (the flag last rested at before warping, so the player is never stranded without flight).
---The button is a runtime copy of "I'm stuck": its clicks are caught by the CommonUI click hook.
---@class EndlessTowerWarp
local EndlessTowerWarp = {}

local FUNCTION_LIBRARY = "/Game/jRPGTemplate/Blueprints/Basics/FL_jRPG_CustomFunctionLibrary.Default__FL_jRPG_CustomFunctionLibrary_C"
local WIDGET_LIBRARY   = "/Script/UMG.Default__WidgetBlueprintLibrary"

EndlessTowerWarp.LEVEL_DESTINATION = "SideLevel_CleasTower_Entrance"
EndlessTowerWarp.LABELS = {
    go = "Go to Endless Tower",
    back = "Return to Expedition Flag",
}

---Spawn point tag of the world map portal into the tower, learned when the world map registers it
---@type string|nil
EndlessTowerWarp.spawnTag = nil

---Our button in each pause menu panel, by panel address
---@type table<integer, UWBP_BaseButton_C>
EndlessTowerWarp.buttons = {}

---The pause menu each button sits in, by the same key (runtime widgets are not outered to the menu,
---so it is looked up from "I'm Stuck!" when the button is made)
---@type table<integer, UWBP_PauseMenu_C>
EndlessTowerWarp.menus = {}

---Their text widgets, by the same key
---@type table<integer, UWBP_WrappingText_C>
EndlessTowerWarp.texts = {}

---What the button does right now: "go", "back", or nil when it is hidden
---@param state { enabled: boolean, in_battle: boolean, in_tower: boolean }
---@return string|nil
function EndlessTowerWarp.Mode(state)
    if not state.enabled or state.in_battle then return nil end
    return state.in_tower and "back" or "go"
end

function EndlessTowerWarp:IsEnabled()
    return Archipelago:IsInitialized() and Options.values.endless_tower_warp == true
end

function EndlessTowerWarp:InTower()
    -- Every floor of the tower is a CleasTower_* level
    return self.IsTowerLevel(ClientBP:GetLevelName())
end

---@param level string|nil level or level asset name
function EndlessTowerWarp.IsTowerLevel(level)
    return (level or ""):find("CleasTower", 1, true) ~= nil
end

---Remember the spawn point of the world map portal into the tower
---@param scene string LevelDestination row of the portal
---@param portal ABP_jRPG_MapTeleportPoint_C
function EndlessTowerWarp:LearnPortal(scene, portal)
    if scene ~= self.LEVEL_DESTINATION then return end
    local tag = portal.DestinationSpawnPointTag.TagName:ToString()
    if tag ~= self.spawnTag then
        self.spawnTag = tag
        Logger:info("Endless Tower warp: portal spawn point is " .. tag)
    end
end

---@param widget UWidget|nil
local function valid(widget)
    return widget ~= nil and widget:IsValid()
end

---The text widget inside a pause menu button (NamedSlot -> Overlay -> WrappingText)
---@param button UWBP_BaseButton_C
---@return UWBP_WrappingText_C|nil
local function text_of(button)
    local content = button.ButtonContent
    if not valid(content) then return nil end
    local inner = content:GetContent()
    if not valid(inner) then return nil end
    if inner:GetClass():GetFName():ToString() == "WBP_WrappingText_C" then return inner end
    local first = inner:GetChildAt(0)
    if valid(first) then return first end
    return nil
end

---Layout of a panel slot, as plain Lua values (whatever this kind of slot has)
---@param slot UPanelSlot|nil
---@return table
local function read_slot(slot)
    local layout = {}
    if slot == nil or not slot:IsValid() then return layout end
    local ok, padding = pcall(function() return slot.Padding end)
    if ok and padding ~= nil and padding.Left ~= nil then
        layout.padding = { Left = padding.Left, Top = padding.Top, Right = padding.Right, Bottom = padding.Bottom }
    end
    local ok_size, size = pcall(function() return slot.Size end)
    if ok_size and size ~= nil and size.SizeRule ~= nil then
        layout.size = { SizeRule = size.SizeRule, Value = size.Value }
    end
    for _, key in ipairs({ "HorizontalAlignment", "VerticalAlignment", "Row", "Column", "RowSpan", "ColumnSpan", "Layer" }) do
        local ok_align, value = pcall(function() return slot[key] end)
        if ok_align and type(value) == "number" then layout[key] = value end
    end
    return layout
end

---Apply a layout read by read_slot; setters the slot lacks are skipped
---@param slot UPanelSlot|nil
---@param layout table
local function write_slot(slot, layout)
    if slot == nil or not slot:IsValid() then return end
    local function try(setter, value)
        if value ~= nil then pcall(function() slot[setter](slot, value) end) end
    end
    try("SetPadding", layout.padding)
    try("SetSize", layout.size)
    try("SetHorizontalAlignment", layout.HorizontalAlignment)
    try("SetVerticalAlignment", layout.VerticalAlignment)
    try("SetRow", layout.Row)
    try("SetColumn", layout.Column)
    try("SetRowSpan", layout.RowSpan)
    try("SetColumnSpan", layout.ColumnSpan)
    try("SetLayer", layout.Layer)
end

---Build our button as a copy of `stuck` and put it right below it
---@param stuck UWBP_BaseButton_C
---@return UWBP_BaseButton_C|nil
function EndlessTowerWarp:CreateButton(stuck)
    local parent = stuck:GetParent()
    local widgets = StaticFindObject(WIDGET_LIBRARY) ---@cast widgets UWidgetBlueprintLibrary
    local stuck_text = text_of(stuck)
    if not valid(parent) or not valid(widgets) or stuck_text == nil then
        Logger:debug("Endless Tower warp: skipping a pause menu button without the usual layout")
        return nil
    end

    local player = UEHelpers.GetPlayerController()
    local button = widgets:Create(stuck, stuck:GetClass(), player) ---@cast button UWBP_BaseButton_C
    local text = widgets:Create(stuck, stuck_text:GetClass(), player) ---@cast text UWBP_WrappingText_C
    if not valid(button) or not valid(text) then
        Logger:warn("Endless Tower warp: could not create the button")
        return nil
    end

    -- Look: copy what the pause menu sets on its own buttons
    button.Style = stuck.Style
    button.ContentPadding = stuck.ContentPadding
    button.HasHoverStain = stuck.HasHoverStain
    button.HoverStainTexture = stuck.HoverStainTexture
    button.HideBackgroundWhenNotFocused = stuck.HideBackgroundWhenNotFocused
    button.BackgroundMaterialInstance = stuck.BackgroundMaterialInstance
    button.MinWidth = stuck.MinWidth
    button.MinHeight = stuck.MinHeight

    text.TextStyle = stuck_text.TextStyle
    text.ContentText = FText(self.LABELS.go)
    pcall(function() text:SetJustification(1) end) -- ETextJustify::Center

    -- Same content shape as "I'm stuck" (NamedSlot -> Overlay -> text) so the text is aligned the same way
    local stuck_overlay = stuck.ButtonContent:GetContent()
    local overlay = nil
    if valid(stuck_overlay) and stuck_overlay:GetClass():GetFName():ToString() ~= "WBP_WrappingText_C" then
        local ok, created = pcall(StaticConstructObject, stuck_overlay:GetClass(), stuck_overlay:GetOuter())
        if ok and valid(created) then overlay = created end
    end
    if overlay ~= nil then
        button.ButtonContent:SetContent(overlay)
        write_slot(overlay:AddChild(text), read_slot(stuck_text.Slot))
    else
        Logger:warn("Endless Tower warp: no overlay for the label, it may not be centered")
        button.ButtonContent:SetContent(text)
    end
    text:UpdateText()

    -- The pause menu buttons sit in a GridPanel: position is the slot's Row, not the child order.
    -- Make room by moving every row below "I'm stuck" down one, then put ours in the freed row.
    local stuck_layout = read_slot(stuck.Slot)
    if stuck_layout.Row == nil then
        Logger:warn("Endless Tower warp: pause menu is not a grid, no button")
        return nil
    end

    local moved = 0
    for i = 0, parent:GetChildrenCount() - 1 do
        local slot = parent:GetChildAt(i).Slot
        local layout = read_slot(slot)
        if layout.Row ~= nil and layout.Row > stuck_layout.Row then
            write_slot(slot, { Row = layout.Row + 1 })
            moved = moved + 1
        end
    end

    local layout = {}
    for key, value in pairs(stuck_layout) do layout[key] = value end
    layout.Row = stuck_layout.Row + 1
    write_slot(parent:AddChild(button), layout)

    Logger:info(("Endless Tower warp: button added in row %d (%d moved down)"):format(layout.Row, moved))
    return button, text
end

---Called when the pause menu opens, with its "I'm stuck" button
---@param stuck UWBP_BaseButton_C
function EndlessTowerWarp:OnPauseMenu(stuck)
    local mode = self.Mode({
        enabled = self:IsEnabled(),
        in_battle = Battle:InBattle(),
        in_tower = self:InTower(),
    })

    -- The hook also sees the menu's template button, which sits in no panel: nothing to do there
    local parent = stuck:GetParent()
    if not valid(parent) then return end

    self:WatchSafeLocation(stuck)

    -- One button per pause menu panel (keyed by address: Lua wrappers of one object are not equal)
    local key = parent:GetAddress()
    local button = self.buttons[key]
    if mode ~= nil and not valid(button) then
        button, self.texts[key] = self:CreateButton(stuck)
        self.buttons[key] = button
        self.menus[key] = self.PauseMenuOf(stuck)
    end
    if not valid(button) then return end

    button:SetVisibility(mode ~= nil and 0 or 1) -- Visible / Collapsed
    local text = self.texts[key]
    if mode ~= nil and valid(text) then
        text.ContentText = FText(self.LABELS[mode])
        text:UpdateText()
    end
end

---Log what the game's "I'm Stuck!" picks as a safe place, to compare with the warp's return point.
---Registered from the live menu so the asset path comes from the game, not a guess.
---@param stuck UWidget
function EndlessTowerWarp:WatchSafeLocation(stuck)
    if self.watchingSafeLocation then return end
    local menu = self.PauseMenuOf(stuck)
    if menu == nil then return end
    self.watchingSafeLocation = true

    local class_path = menu:GetClass():GetFullName():match("%s(%S+)$")
    local ok, err = pcall(RegisterHook, class_path .. ":ComputeSafeLocation", function(_, level, tag)
        pcall(function()
            Logger:info(("Safe location: %s (%s)"):format(level:get():ToString(), tag:get().TagName:ToString()))
        end)
    end)
    if not ok then Logger:warn("Endless Tower warp: could not watch the safe location: " .. tostring(err)) end
end

---The pause menu that owns `button`
---@param button UWidget
---@return UWBP_PauseMenu_C|nil
function EndlessTowerWarp.PauseMenuOf(button)
    local outer = button:GetOuter()
    while outer ~= nil and outer:IsValid() do
        if outer:GetClass():GetFName():ToString() == "WBP_PauseMenu_C" then return outer end
        outer = outer:GetOuter()
    end
    return nil
end

---CommonUI click hook: warp when our button is the one clicked
---@param clicked UCommonButtonBase
function EndlessTowerWarp:OnButtonClicked(clicked)
    if not valid(clicked) then return end
    local address = clicked:GetAddress()
    for key, button in pairs(self.buttons) do
        if valid(button) and button:GetAddress() == address then
            local menu = self.menus[key]
            if not valid(menu) then
                Logger:warn("Endless Tower warp: pause menu not found, it will stay open")
                menu = nil
            end
            if self:InTower() then
                self:Back(menu)
            else
                self:Go(menu)
            end
            return
        end
    end
end

---The last Expedition Flag the player rested at, from the game instance
---@return string|nil level_asset, string|nil spawn_tag
function EndlessTowerWarp:LastFlag()
    local gi = ClientBP:GetGameInstance()
    if gi == nil then return nil, nil end
    local point = gi.LastUsedSavePoint
    local level = point.LevelAssetName_2_0780F87E4145EDF4E6CC1283B62C83A5:ToString()
    local tag = point.SpawnPointTag_5_EB256801433A85DCEDAA4A8255E777B4.TagName:ToString()
    if level == "None" or level == "" then return nil, nil end
    return level, tag
end

---Always reachable: where a new game starts
EndlessTowerWarp.START_POINT = { level = "Level_SpringMeadows_Main_V2", tag = "Level.SpawnPoint.SpringMeadows.Entry" }

---@param value string|nil
local function known(value)
    return value ~= nil and value ~= "" and value ~= "None"
end

---A spawn point we can travel to. Generic ones (Level.SpawnPoint.Generic.Dynamic) mean "the saved position",
---which ChangeMap cannot use: travelling with one drops the player into the void.
---@param tag string|nil
function EndlessTowerWarp.IsUsableSpawn(tag)
    return known(tag) and not tag:find(".Generic.", 1, true)
end

---First usable place among the candidates: a known level outside the tower with a real spawn point,
---else the start point
---@param candidates { level: string|nil, tag: string|nil }[]
---@return string level_asset, string spawn_tag
function EndlessTowerWarp.ReturnPoint(candidates)
    for _, point in ipairs(candidates) do
        if known(point.level) and not EndlessTowerWarp.IsTowerLevel(point.level)
            and EndlessTowerWarp.IsUsableSpawn(point.tag) then
            return point.level, point.tag
        end
    end
    return EndlessTowerWarp.START_POINT.level, EndlessTowerWarp.START_POINT.tag
end

---The level the player is in and the spawn point they entered it by
---@return string|nil level_asset, string|nil spawn_tag
function EndlessTowerWarp:CurrentEntrance()
    local gi = ClientBP:GetGameInstance()
    local tag = gi and gi.SpawnPointTag.TagName:ToString() or nil
    return ClientBP:GetLevelName(), tag
end

---Close the pause menu the way its Resume button does
---@param menu UWBP_PauseMenu_C
local function close_menu(menu)
    local ok = pcall(function()
        menu:BndEvt__WBP_PauseMenu_ResumeButton_K2Node_ComponentBoundEvent_0_CommonButtonBaseClicked__DelegateSignature(menu.ResumeButton)
    end)
    if not ok then
        Logger:warn("Endless Tower warp: Resume handler failed, deactivating the menu instead")
        pcall(function() menu:DeactivateWidget() end)
    end
end

---Close the pause menu, then run `travel(library, context)` on the game thread
---@param menu UWBP_PauseMenu_C|nil
---@param travel fun(library: UObject, context: UObject)
local function travel_after_menu(menu, travel)
    local library = StaticFindObject(FUNCTION_LIBRARY)
    if not valid(library) then
        Logger:error("Endless Tower warp: function library not found")
        return
    end

    local context = menu or UEHelpers.GetPlayerController()
    if valid(menu) then close_menu(menu) end

    ExecuteWithDelay(250, function()
        ExecuteInGameThread(function() travel(library, context) end)
    end)
end

---Remember the current Expedition Flag, close the pause menu and travel to the tower
---@param menu UWBP_PauseMenu_C|nil
function EndlessTowerWarp:Go(menu)
    if not self:IsEnabled() or Battle:InBattle() then return end

    -- Remember the way back: the last flag, else the entrance of this area, else the start of the game
    local flag_level, flag_tag = self:LastFlag()
    local here_level, here_tag = self:CurrentEntrance()
    local level, tag = self.ReturnPoint({
        { level = flag_level, tag = flag_tag },
        { level = here_level, tag = here_tag },
        { level = Storage:Get("towerReturnLevel"), tag = Storage:Get("towerReturnSpawn") },
    })
    Storage:Set("towerReturnLevel", level)
    Storage:Set("towerReturnSpawn", tag)
    Logger:info(("Endless Tower warp: return point is %s (%s)"):format(level, tag))

    local spawn = self.spawnTag or "None"
    Logger:info(("Endless Tower warp: travelling to %s (spawn %s)"):format(self.LEVEL_DESTINATION, spawn))
    travel_after_menu(menu, function(library, context)
        library:ChangeMapByName(FName(self.LEVEL_DESTINATION), { TagName = FName(spawn) }, context)
    end)
end

---Leave the tower for the return point
---@param menu UWBP_PauseMenu_C|nil
function EndlessTowerWarp:Back(menu)
    if not self:IsEnabled() or Battle:InBattle() then return end

    local flag_level, flag_tag = self:LastFlag()
    local level, tag = self.ReturnPoint({
        { level = Storage:Get("towerReturnLevel"), tag = Storage:Get("towerReturnSpawn") },
        { level = flag_level, tag = flag_tag },
    })

    Logger:info(("Endless Tower warp: returning to %s (spawn %s)"):format(level, tag))
    travel_after_menu(menu, function(library, context)
        library:ChangeMapByAssetName(FName(level), { TagName = FName(tag) }, context)
    end)
end

return EndlessTowerWarp

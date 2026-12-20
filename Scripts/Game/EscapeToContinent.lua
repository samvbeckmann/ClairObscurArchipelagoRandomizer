---Escape to Continent
---Replaces the pause menu's "I'm stuck" button with one that takes the party back to the world map, as the
---Expedition Flag menu's "Escape to Continent" does: to the current area's own spot on the world map, from that
---area's level data. On the world map itself it goes to the spot of the last area visited, which also gets
---the party unstuck there. Hidden in battle and before the run leaves Spring Meadows.
---"I'm stuck" is hidden while this button shows. The button is a runtime copy of it: its clicks are caught by the
---CommonUI click hook.
---@class EscapeToContinent
local EscapeToContinent = {}

local FUNCTION_LIBRARY = "/Game/jRPGTemplate/Blueprints/Basics/FL_jRPG_CustomFunctionLibrary.Default__FL_jRPG_CustomFunctionLibrary_C"
local WIDGET_LIBRARY   = "/Script/UMG.Default__WidgetBlueprintLibrary"

EscapeToContinent.LABEL = "Escape to Continent"
EscapeToContinent.WORLD_MAP = "Level_WorldMap_Main_V2"

---@param value string|nil
local function known(value)
    return value ~= nil and value ~= "" and value ~= "None"
end

---Our button in each pause menu panel, by panel address
---@type table<integer, UWBP_BaseButton_C>
EscapeToContinent.buttons = {}

---The pause menu each button sits in, by the same key (runtime widgets are not outered to the menu,
---so it is looked up from "I'm Stuck!" when the button is made)
---@type table<integer, UWBP_PauseMenu_C>
EscapeToContinent.menus = {}

---Levels a new run is in before it first leaves Spring Meadows: the prologue and the first area
EscapeToContinent.STARTING_LEVELS = {
    Level_MainMenu = true,
    Level_Lumiere_Main_V2 = true,
    Level_SpringMeadows_Main_V2 = true,
}

---True when the button should show
---@param state { in_battle: boolean, level: string|nil, left_start: boolean }
---@return boolean
function EscapeToContinent.Visible(state)
    return state.left_start and not state.in_battle and state.level ~= nil
end

---Where on the world map a level should land the party when it is played back to: the world map spot of the level
---itself, or on the world map, that of the last area visited
---@param level string
---@param last string|nil the last area level visited
---@return string|nil level whose world map spot to use
function EscapeToContinent.TargetLevel(level, last)
    if level ~= EscapeToContinent.WORLD_MAP then return level end
    if known(last) then return last end
    return nil
end

---World map spot used when there is no area to go back to
EscapeToContinent.FALLBACK_SPAWN = "Level.SpawnPoint.WorldMap.SpringMeadowsEntry"

---True once a level proves the run has left Spring Meadows
---@param level string|nil level asset name
---@return boolean
function EscapeToContinent.LeavesStart(level)
    return level ~= nil and level ~= "" and level ~= "None" and not EscapeToContinent.STARTING_LEVELS[level]
end

---Remembers, for this run, that it has left Spring Meadows
---@param level string|nil level asset name
function EscapeToContinent:NoteLevel(level)
    if known(level) and level ~= self.WORLD_MAP and level ~= "Level_MainMenu" and
       Storage:Get("escape_last_level") ~= level then
        Storage:Set("escape_last_level", level)
    end
    if self.LeavesStart(level) and not Storage:Get("left_spring_meadows") then
        Storage:Set("left_spring_meadows", true)
        Logger:info("Escape to Continent: available from now on (reached " .. level .. ")")
    end
end

---@param level string|nil
---@return { in_battle: boolean, level: string|nil, left_start: boolean }
function EscapeToContinent:State(level)
    self:NoteLevel(level)
    return { in_battle = Battle:InBattle(), level = level, left_start = Storage:Get("left_spring_meadows") == true }
end

---The world map spawn point of a level, from its level data rows
---@param rows { level: string, spawn: string|nil }[]
---@param level string|nil
---@return string|nil
function EscapeToContinent.SpawnFor(rows, level)
    for _, row in ipairs(rows) do
        if row.level == level and known(row.spawn) then return row.spawn end
    end
    return nil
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
function EscapeToContinent:CreateButton(stuck)
    local parent = stuck:GetParent()
    local widgets = StaticFindObject(WIDGET_LIBRARY) ---@cast widgets UWidgetBlueprintLibrary
    local stuck_text = text_of(stuck)
    if not valid(parent) or not valid(widgets) or stuck_text == nil then
        Logger:debug("Escape to Continent: skipping a pause menu button without the usual layout")
        return nil
    end

    local player = UEHelpers.GetPlayerController()
    local button = widgets:Create(stuck, stuck:GetClass(), player) ---@cast button UWBP_BaseButton_C
    local text = widgets:Create(stuck, stuck_text:GetClass(), player) ---@cast text UWBP_WrappingText_C
    if not valid(button) or not valid(text) then
        Logger:warn("Escape to Continent: could not create the button")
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
    text.ContentText = FText(self.LABEL)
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
        Logger:warn("Escape to Continent: no overlay for the label, it may not be centered")
        button.ButtonContent:SetContent(text)
    end
    text:UpdateText()

    -- The pause menu buttons sit in a GridPanel: position is the slot's Row, not the child order.
    -- Make room by moving every row below "I'm stuck" down one, then put ours in the freed row.
    local stuck_layout = read_slot(stuck.Slot)
    if stuck_layout.Row == nil then
        Logger:warn("Escape to Continent: pause menu is not a grid, no button")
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

    Logger:info(("Escape to Continent: button added in row %d (%d moved down)"):format(layout.Row, moved))
    return button, text
end

---Called when the pause menu opens, with its "I'm stuck" button
---@param stuck UWBP_BaseButton_C
function EscapeToContinent:OnPauseMenu(stuck)
    -- The hook also sees the menu's template button, which sits in no panel: nothing to do there
    local parent = stuck:GetParent()
    if not valid(parent) then return end

    local visible = self.Visible(self:State(ClientBP:GetLevelName()))

    -- One button per pause menu panel (keyed by address: Lua wrappers of one object are not equal)
    local key = parent:GetAddress()
    local button = self.buttons[key]
    if visible and not valid(button) then
        button = self:CreateButton(stuck)
        self.buttons[key] = button
        self.menus[key] = self.PauseMenuOf(stuck)
    end
    if valid(button) then button:SetVisibility(visible and 0 or 1) end -- Visible / Collapsed
    -- Escape replaces "I'm stuck"; that one stays for when escape can't be used (battle, before leaving Spring Meadows)
    pcall(function() stuck:SetVisibility(visible and 1 or 0) end)
end

---The pause menu that owns `button`
---@param button UWidget
---@return UWBP_PauseMenu_C|nil
function EscapeToContinent.PauseMenuOf(button)
    local outer = button:GetOuter()
    while outer ~= nil and outer:IsValid() do
        if outer:GetClass():GetFName():ToString() == "WBP_PauseMenu_C" then return outer end
        outer = outer:GetOuter()
    end
    return nil
end

---CommonUI click hook: escape when our button is the one clicked
---@param clicked UCommonButtonBase
function EscapeToContinent:OnButtonClicked(clicked)
    if not valid(clicked) then return end
    local address = clicked:GetAddress()
    for key, button in pairs(self.buttons) do
        if valid(button) and button:GetAddress() == address then
            local menu = self.menus[key]
            if not valid(menu) then
                Logger:warn("Escape to Continent: pause menu not found, it will stay open")
                menu = nil
            end
            self:Escape(menu)
            return
        end
    end
end

---The level data rows of every level data table, as plain values
---@param library UObject the function library
---@param context UObject
---@return { level: string, spawn: string|nil }[]
local function level_rows(library, context)
    local rows = {}
    local function read(dt)
        if not valid(dt) then return end
        dt:ForEachRow(function(_, row)
            pcall(function()
                table.insert(rows, {
                    level = row.LevelAssetName_85_BF09694C41CC0444295731A40341A5F9:ToString(),
                    spawn = row.MainSpawnPointOnWorldMap_80_1975CCE74EA671FE2C7363A383672E31.TagName:ToString(),
                })
            end)
        end)
    end
    local ok, err = pcall(function()
        local tables = library:GetAllLevelDataDTs(context)
        tables:ForEach(function(_, element) read(element:get()) end)
    end)
    if not ok or #rows == 0 then
        if not ok then Logger:debug("Escape to Continent: GetAllLevelDataDTs failed: " .. tostring(err)) end
        pcall(function() read(library:GetLevelDataDT(context)) end)
    end
    return rows
end

---Close the pause menu the way its Resume button does
---@param menu UWBP_PauseMenu_C
local function close_menu(menu)
    local ok = pcall(function()
        menu:BndEvt__WBP_PauseMenu_ResumeButton_K2Node_ComponentBoundEvent_0_CommonButtonBaseClicked__DelegateSignature(menu.ResumeButton)
    end)
    if not ok then
        Logger:warn("Escape to Continent: Resume handler failed, deactivating the menu instead")
        pcall(function() menu:DeactivateWidget() end)
    end
end

---Close the pause menu, then run `travel(library, context)` on the game thread
---@param menu UWBP_PauseMenu_C|nil
---@param travel fun(library: UObject, context: UObject)
local function travel_after_menu(menu, travel)
    local library = StaticFindObject(FUNCTION_LIBRARY)
    if not valid(library) then
        Logger:error("Escape to Continent: function library not found")
        return
    end

    local context = menu or UEHelpers.GetPlayerController()
    if valid(menu) then close_menu(menu) end

    ExecuteWithDelay(250, function()
        ExecuteInGameThread(function() travel(library, context) end)
    end)
end

---Close the pause menu and travel to the current area's spot on the world map
---@param menu UWBP_PauseMenu_C|nil
function EscapeToContinent:Escape(menu)
    local level = ClientBP:GetLevelName()
    if not self.Visible(self:State(level)) then return end

    local library = StaticFindObject(FUNCTION_LIBRARY)
    if not valid(library) then
        Logger:error("Escape to Continent: function library not found")
        return
    end
    local context = menu or UEHelpers.GetPlayerController()

    local rows = level_rows(library, context)
    local target = self.TargetLevel(level, Storage:Get("escape_last_level"))
    local spawn = target and self.SpawnFor(rows, target)
    if spawn == nil and level == self.WORLD_MAP then spawn = self.FALLBACK_SPAWN end
    if spawn == nil then
        Logger:warn(("Escape to Continent: no world map spawn point for %s (%d level rows read)"):format(
            tostring(level), #rows))
        return
    end

    Logger:info(("Escape to Continent: from %s to %s (spawn %s)"):format(level, self.WORLD_MAP, spawn))
    if valid(menu) then close_menu(menu) end
    ExecuteWithDelay(250, function()
        ExecuteInGameThread(function()
            library:ChangeMapByAssetName(FName(self.WORLD_MAP), { TagName = FName(spawn) }, context)
        end)
    end)
end

return EscapeToContinent

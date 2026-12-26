---Runs the Archipelago page (WBP_AP_ConnectionSettings) as a screen of the main menu, like the game's own.
---The Blueprint has the text fields and the events. Lua adds the buttons, copies of the title screen's, and opens
---and closes the page the way the game does, which is what gives it the controller focus.
local MenuButton = require("Utils.MenuButton")

---@class ConnectionPage
local ConnectionPage = {
    ---The page the buttons below are in
    ---@type UWBP_AP_ConnectionSettings_C|nil
    page = nil,
    ---@type { deathlink: UWBP_BaseButton_C, connect: UWBP_BaseButton_C, back: UWBP_BaseButton_C }
    buttons = {},
    ---Set by ConnectionUI: may the fields be changed now?
    editable = true,
    watching = false,
    hooked = false,
}

local FIELDS = { "EditableTB_Host", "EditableTB_Slot", "EditableTB_password" }
local CONNECT_EVENT = "BndEvt__WBP_AP_Settings_Button_360_K2Node_ComponentBoundEvent_0_OnButtonClickedEvent__DelegateSignature"
local MENU_BUTTON = "WBP_MainMenuArchipelago_C"
local LEFT, RIGHT, UP, DOWN = 0, 1, 2, 3 -- EUINavigation
local STOP = 3 -- EUINavigationRule
local WATCH_MS = 100

---@param object UObject|nil
---@return boolean
local function valid(object)
    return object ~= nil and object:IsValid()
end

---@param a UObject|nil
---@param b UObject|nil
---@return boolean
local function same(a, b)
    return valid(a) and valid(b) and a:GetAddress() == b:GetAddress()
end

---The main menu the page is in
---@param page UWidget
---@return UWBP_MM_MainMenu_C|nil
local function main_menu(page)
    local outer = page:GetParent()
    while valid(outer) do
        if outer:GetClass():GetFName():ToString() == "WBP_MM_MainMenu_C" then return outer end
        outer = outer:GetOuter()
    end
    return nil
end

---@param enabled boolean
---@return string
local function deathlink_label(enabled)
    return "Death Link: " .. (enabled and "On" or "Off")
end

---The Archipelago button of the title screen: spaced as the others, and framed only while selected
---@param menu UWBP_MM_MainMenu_C
---@param template UWBP_BaseButton_C
local function match_title_button(menu, template)
    local box = menu.TitleScreen.ButtonsBox
    for i = 0, box:GetChildrenCount() - 1 do
        local button = box:GetChildAt(i)
        if button:GetClass():GetFName():ToString() == MENU_BUTTON then
            button.HideBackgroundWhenNotFocused = template.HideBackgroundWhenNotFocused
            button.Background:SetRenderOpacity(template.Background:GetRenderOpacity())
            MenuButton.WriteSlot(button.ContentNegativeRetainer.Slot, MenuButton.ReadSlot(template.ContentNegativeRetainer.Slot))
        end
    end
end

---Adds the buttons to a page that was just built
---@param page UWBP_AP_ConnectionSettings_C
function ConnectionPage:Build(page)
    if same(self.page, page) then return end
    self.page, self.buttons = page, {}

    local menu = main_menu(page)
    if menu == nil then
        Logger:warn("Archipelago page: main menu not found, no buttons")
        return
    end
    local template = menu.TitleScreen.SettingsButton
    local box = page.Button_Connect:GetParent()
    local labels = {
        { "deathlink", deathlink_label(page.CB_DeathLink:IsChecked()) }, { "connect", "Connect" }, { "back", "Back" },
    }
    for _, entry in ipairs(labels) do
        local button = MenuButton.New(template, entry[2])
        if button == nil then return end
        MenuButton.WriteSlot(box:AddChild(button), MenuButton.ReadSlot(template.Slot))
        self.buttons[entry[1]] = button
    end
    self:UnlockFocusedField()
    self:HookClicks()

    local ok, err = pcall(match_title_button, menu, template)
    if not ok then Logger:warn("Archipelago page: the title screen's button kept its look: " .. tostring(err)) end
end

---Only the field that has the focus takes text. The game's menus move with W and S: without this, the key that
---moved into a field was typed there too, unseen in the password.
---@private
function ConnectionPage:UnlockFocusedField()
    for _, name in ipairs(FIELDS) do
        local field = self.page[name]
        field:SetIsReadOnly(not field:HasFocusedDescendants())
    end
end

---The game's buttons all report their clicks here. Once per launch: the function is the engine's, always there.
---@private
function ConnectionPage:HookClicks()
    if self.hooked then return end
    self.hooked = true
    RegisterHook("/Script/CommonUI.CommonButtonBase:HandleButtonClicked", function(clicked)
        local ok, err = pcall(self.OnClicked, self, clicked:get())
        if not ok then Logger:error("Archipelago page: a button failed: " .. tostring(err)) end
    end)
end

---@param clicked UCommonButtonBase
function ConnectionPage:OnClicked(clicked)
    if not valid(self.page) or not valid(clicked) then return end
    if same(clicked, self.buttons.connect) then
        self.page[CONNECT_EVENT](self.page) -- saves the fields and calls ConnectButtonPressed
    elseif same(clicked, self.buttons.back) then
        self:Close()
    elseif same(clicked, self.buttons.deathlink) then
        local enabled = not self.page.CB_DeathLink:IsChecked()
        self.page.CB_DeathLink:SetIsChecked(enabled)
        MenuButton.SetLabel(clicked, deathlink_label(enabled))
    elseif clicked:GetClass():GetFName():ToString() == MENU_BUTTON then
        self:Open()
    end
end

---Switches the main menu to the page. The Blueprint then does so too, which changes nothing any more: on its own
---it would leave the title screen active underneath, keeping the controller.
function ConnectionPage:Open()
    local menu = main_menu(self.page)
    if menu == nil then return end
    menu:SetActiveWidgetInSwitcher(self.page)
    if not self.watching then
        self.watching = true
        ExecuteWithDelay(WATCH_MS, function() self:Watch() end)
    end
end

---Back to the title screen
function ConnectionPage:Close()
    local menu = main_menu(self.page)
    self.watching = false
    if menu ~= nil then menu:BackToTitle() end
end

---Runs while the page is open: keeps the focus inside it, and notices when the Blueprint's back key (Escape, or B)
---left it, which only swaps the screens and would leave the title screen without focus
---@private
function ConnectionPage:Watch()
    if not self.watching then return end
    if not valid(self.page) then
        self.watching = false
        return
    end
    local menu = main_menu(self.page)
    if menu == nil or not same(menu.MainMenuSwitcher:GetActiveWidget(), self.page) then
        self:Close()
        return
    end
    -- Not before the switch is over: the game activates the page then
    if self.page:IsActivated() and not self.page:HasFocusedDescendants() then
        local first = self:FirstControl()
        if valid(first) then first:SetFocus() end
    end
    self:UnlockFocusedField()
    ExecuteWithDelay(WATCH_MS, function() self:Watch() end)
end

---Where a controller starts: the connect button, or the first field that still has to be filled in
---@return UWidget|nil
function ConnectionPage:FirstControl()
    if self.editable then
        for _, name in ipairs({ "EditableTB_Host", "EditableTB_Slot" }) do
            if self.page[name]:GetText():ToString() == "" then return self.page[name] end
        end
    end
    return self.buttons.connect
end

---Shows what the connect button does, and which controls can be used
---@param look { button: string, editable: boolean }
function ConnectionPage:Apply(look)
    local page, buttons = self.page, self.buttons
    if not valid(page) or not valid(buttons.back) then return end
    self.editable = look.editable

    MenuButton.SetLabel(buttons.connect, look.button)
    local controls = {}
    for _, name in ipairs(FIELDS) do
        page[name]:SetIsEnabled(look.editable)
        if look.editable then table.insert(controls, page[name]) end
    end
    buttons.deathlink:SetIsEnabled(look.editable)
    if look.editable then table.insert(controls, buttons.deathlink) end
    table.insert(controls, buttons.connect)
    table.insert(controls, buttons.back)

    -- Up and down, in the order on screen, past the controls that are off. Nothing is to the left or right
    for i, control in ipairs(controls) do
        control:SetNavigationRuleExplicit(UP, controls[(i - 2) % #controls + 1])
        control:SetNavigationRuleExplicit(DOWN, controls[i % #controls + 1])
        control:SetNavigationRuleBase(LEFT, STOP)
        control:SetNavigationRuleBase(RIGHT, STOP)
    end
end

return ConnectionPage

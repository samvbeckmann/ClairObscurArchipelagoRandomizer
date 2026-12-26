---Buttons with the game's own look (the paint effect behind the label), made at runtime as copies of a button
---the game's menu already has. They have no Blueprint event: catch their clicks with a hook on
---/Script/CommonUI.CommonButtonBase:HandleButtonClicked.
local Assets = require("Utils.Assets")

---@class MenuButton
local MenuButton = {}

---What sets the look of the text widgets the game puts in its buttons, by class
local TEXT_PROPERTIES = {
    WBP_WrappingText_C = { "TextStyle" },
    WBP_HeadingText_C = { "FirstLetterStyle", "HeadingStyle", "IsUpper" },
}

local BUTTON_PROPERTIES = {
    "Style", "ContentPadding", "HasHoverStain", "HoverStainTexture", "HideBackgroundWhenNotFocused",
    "BackgroundMaterialInstance", "MinWidth", "MinHeight",
}

---@param widget UWidget|nil
local function valid(widget)
    return widget ~= nil and widget:IsValid()
end

---@param object UObject
---@return string
local function class_name(object)
    return object:GetClass():GetFName():ToString()
end

---The text widget inside a button (NamedSlot -> Overlay -> text, or NamedSlot -> text)
---@param button UWBP_BaseButton_C
---@return UWidget|nil
function MenuButton.TextOf(button)
    local content = button.ButtonContent
    if not valid(content) then return nil end
    local inner = content:GetContent()
    if not valid(inner) then return nil end
    if TEXT_PROPERTIES[class_name(inner)] then return inner end
    local first = inner:GetChildAt(0)
    if valid(first) and TEXT_PROPERTIES[class_name(first)] then return first end
    return nil
end

---Layout of a panel slot, as plain Lua values (whatever this kind of slot has)
---@param slot UPanelSlot|nil
---@return table
function MenuButton.ReadSlot(slot)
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

---Applies a layout read by ReadSlot; setters the slot lacks are skipped
---@param slot UPanelSlot|nil
---@param layout table
function MenuButton.WriteSlot(slot, layout)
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

---@param button UWBP_BaseButton_C
---@param label string
function MenuButton.SetLabel(button, label)
    local text = MenuButton.TextOf(button)
    if text == nil then return end
    text.ContentText = FText(label)
    text:UpdateText()
end

---A new button that looks like `template`, not in any panel yet
---@param template UWBP_BaseButton_C
---@param label string
---@return UWBP_BaseButton_C|nil
function MenuButton.New(template, label)
    local widgets = Assets.Library(Assets.WIDGET_LIBRARY) ---@cast widgets UWidgetBlueprintLibrary
    local template_text = MenuButton.TextOf(template)
    if not valid(widgets) or template_text == nil then
        Logger:debug("Menu button: the template doesn't have the usual layout")
        return nil
    end

    local player = template:GetOwningPlayer()
    local button = widgets:Create(template, template:GetClass(), player) ---@cast button UWBP_BaseButton_C
    local text = widgets:Create(template, template_text:GetClass(), player)
    if not valid(button) or not valid(text) then
        Logger:warn("Menu button: could not create " .. label)
        return nil
    end

    for _, key in ipairs(BUTTON_PROPERTIES) do button[key] = template[key] end
    for _, key in ipairs(TEXT_PROPERTIES[class_name(template_text)]) do text[key] = template_text[key] end
    text.ContentText = FText(label)
    if class_name(text) == "WBP_WrappingText_C" then
        pcall(function() text:SetJustification(1) end) -- ETextJustify::Center
    end

    -- Same content shape as the template (NamedSlot -> Overlay -> text) so the text is aligned the same way
    local template_overlay = template.ButtonContent:GetContent()
    local overlay = nil
    if TEXT_PROPERTIES[class_name(template_overlay)] == nil then
        local ok, created = pcall(StaticConstructObject, template_overlay:GetClass(), template_overlay:GetOuter())
        if ok and valid(created) then overlay = created end
    end
    if overlay ~= nil then
        button.ButtonContent:SetContent(overlay)
        MenuButton.WriteSlot(overlay:AddChild(text), MenuButton.ReadSlot(template_text.Slot))
    else
        Logger:warn("Menu button: no overlay for the label, it may not be centered")
        button.ButtonContent:SetContent(text)
    end
    text:UpdateText()
    return button
end

return MenuButton

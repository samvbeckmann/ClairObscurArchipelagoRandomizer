---Builds the rich text for the on-screen Archipelago feed, with the colours of the DT_APStyle rows
---(CurrentPlayer, OtherPlayer, Progressive, Useful, Filler, Trap, Location, Entrance).

---@class FeedText
local FeedText = {}

---Item flags from the server
FeedText.PROGRESSION = 1
FeedText.USEFUL = 2
FeedText.TRAP = 4

---Server "color" parts by colour name -> style row
FeedText.COLOR_STYLES = {
    red = "Trap", salmon = "Trap",
    green = "Location",
    blue = "Entrance", cornflowerblue = "Entrance",
    magenta = "CurrentPlayer", plum = "Progressive",
    slateblue = "Useful", cyan = "Filler",
    yellow = "OtherPlayer",
}

---Escapes text so a "<" in a name isn't read as a style tag
---@param text string|nil
---@return string
function FeedText.Escape(text)
    return (tostring(text or ""):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

---@param style string|nil row name; nil leaves the text unstyled
---@param text string|nil
---@return string
function FeedText.Styled(style, text)
    local escaped = FeedText.Escape(text)
    if style == nil or escaped == "" then return escaped end
    return "<" .. style .. ">" .. escaped .. "</>"
end

---Style row for an item with these flags
---@param flags integer|nil
---@return string
function FeedText.ItemStyle(flags)
    flags = tonumber(flags) or 0
    if flags & FeedText.PROGRESSION ~= 0 then return "Progressive" end
    if flags & FeedText.TRAP ~= 0 then return "Trap" end
    if flags & FeedText.USEFUL ~= 0 then return "Useful" end
    return "Filler"
end

---@class FeedLookup
---@field self_slot integer
---@field player fun(slot: integer): string|nil
---@field item fun(item_id: integer, slot: integer): string|nil
---@field location fun(location_id: integer, slot: integer): string|nil

---Rich text for one PrintJSON message
---@param parts table[] JSONMessagePart list
---@param lookup FeedLookup
---@return string
function FeedText.Build(parts, lookup)
    local out = {}
    local function player(slot, name)
        local style = slot == lookup.self_slot and "CurrentPlayer" or "OtherPlayer"
        return FeedText.Styled(style, name or lookup.player(slot) or ("Player " .. tostring(slot)))
    end
    for _, part in ipairs(parts or {}) do
        local kind, text = part.type, part.text
        local slot = tonumber(part.player) or 0
        if kind == "player_id" then
            table.insert(out, player(tonumber(text) or 0))
        elseif kind == "player_name" then
            table.insert(out, FeedText.Styled("OtherPlayer", text))
        elseif kind == "item_id" then
            local id = tonumber(text) or 0
            table.insert(out, FeedText.Styled(FeedText.ItemStyle(part.flags), lookup.item(id, slot) or ("Item " .. tostring(text))))
        elseif kind == "item_name" then
            table.insert(out, FeedText.Styled(FeedText.ItemStyle(part.flags), text))
        elseif kind == "location_id" then
            local id = tonumber(text) or 0
            table.insert(out, FeedText.Styled("Location", lookup.location(id, slot) or ("Location " .. tostring(text))))
        elseif kind == "location_name" then
            table.insert(out, FeedText.Styled("Location", text))
        elseif kind == "entrance_name" then
            table.insert(out, FeedText.Styled("Entrance", text))
        elseif kind == "color" then
            table.insert(out, FeedText.Styled(FeedText.COLOR_STYLES[part.color or ""], text))
        else
            table.insert(out, FeedText.Escape(text))
        end
    end
    return table.concat(out)
end

---Feed line for a death link: the source's name in its player colour inside the cause
---@param source string|nil
---@param cause string|nil
---@param is_self boolean
---@return string
function FeedText.DeathLink(source, cause, is_self)
    source = source ~= nil and tostring(source) or "Someone"
    local style = is_self and "CurrentPlayer" or "OtherPlayer"
    local styled = FeedText.Styled(style, source)
    cause = cause ~= nil and tostring(cause) or ""
    local body
    local at = cause ~= "" and cause:find(source, 1, true) or nil
    if at then
        body = FeedText.Escape(cause:sub(1, at - 1)) .. styled .. FeedText.Escape(cause:sub(at + #source))
    elseif cause ~= "" then
        body = styled .. ": " .. FeedText.Escape(cause)
    else
        body = styled .. " died"
    end
    return FeedText.Styled("Trap", "Death Link") .. " " .. body
end

return FeedText

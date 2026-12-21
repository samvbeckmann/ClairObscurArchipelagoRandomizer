---String utility functions
---@class StringHelpers
local StringHelpers = {}

---Trim whitespace from both ends of string
---@param s string String to trim
---@return string trimmed Trimmed string
function StringHelpers.Trim(s)
    return (s:gsub("^%s*(.-)%s*$", "%1"))
end

---Check if string starts with prefix
---@param str string String to check
---@param prefix string Prefix to look for
---@return boolean startsWith True if string starts with prefix
function StringHelpers.StartsWith(str, prefix)
    return str:sub(1, #prefix) == prefix
end

return StringHelpers
---@class Logger
local Logger = {}
Logger.LEVELS = { DEBUG = 1, INFO = 2, WARN = 3, ERROR = 4 }
Logger.level = Logger.LEVELS.DEBUG -- Unstable so we debug everything


local log_dir = "../../Content/Paks/LogicMods/ClairObscurRandomizer_data/Logs"
local max_logs = 10
local logFile = nil
local queue = {}
local writing = false

CONCURRENT_LOG_HITS = 0
local depth = 0


local os_date, io_open, table_concat = os.date, io.open, table.concat
os.execute("mkdir \"" .. log_dir .. "\"") -- Create the log directory if it doesn't exist

local function sanitize(value, fallback)
    if value == nil or value == "" then return fallback end
    return (tostring(value):gsub("[^%w%-]", "_"))
end

--- List log files
---@return table
local function listLogs()
    local files = {}
    local p = io.popen('dir "' .. log_dir .. '" /b /o-d') -- Windows command to list files in reverse order
    if p then
        for file in p:lines() do
            if file:match("%.txt$") then
                table.insert(files, file)
            end
        end
        p:close()
    end
    return files
end

--- Rotate logs by keeping only the last 10 files
local function rotateLogs(currentName)
    local files = listLogs()
    for i = max_logs + 1, #files do
        if files[i] ~= currentName then
            os.remove(log_dir .. "/" .. files[i])
        end
    end
end

--- Time spent writing the log file, for the profiler
Logger.io_ms = 0
Logger.io_writes = 0

-- Kept open: opening and closing the file for every line cost ~0.3 ms each, several per received item.
-- Unbuffered (MSVC has no real line buffering), so every line still reaches the OS before a crash.
local fileHandle = nil

local function closeFile()
    if fileHandle ~= nil then
        fileHandle:close()
        fileHandle = nil
    end
end

local function flush()
    if logFile == nil or writing then return end

    local t0 = os.clock()
    writing = true
    if fileHandle == nil then
        fileHandle = io_open(logFile, "a")
        if fileHandle then
            fileHandle:setvbuf("no")
        else
            Debug.print("LOGGER: impossible d'ouvrir " .. logFile)
        end
    end

    while fileHandle ~= nil and #queue > 0 do
        local batch = queue
        queue = {}
        local ok = fileHandle:write(table_concat(batch))
        if not ok then
            for i = #batch, 1, -1 do table.insert(queue, 1, batch[i]) end
            closeFile() -- reopened on the next line
            break
        end
        Logger.io_writes = Logger.io_writes + 1
    end
    writing = false
    Logger.io_ms = Logger.io_ms + (os.clock() - t0) * 1000
end


-- Write a line to the log
local function writeLine(level, line)
    if level < Logger.level then return end

    depth = depth + 1
    if depth > 1 then CONCURRENT_LOG_HITS = CONCURRENT_LOG_HITS + 1 end
    queue[#queue + 1] = os_date("[%d-%m-%Y %H:%M:%S] ") .. line .. "\n"
    if logFile == nil then
        Debug.print("LOGGER: " .. line)
        if #queue > 2000 then table.remove(queue, 1) end
        -- return
    else
        flush()
    end

    depth = depth - 1
end

-- Public API
--- Logs an informational message
---@param msg any
function Logger:info(msg)
    writeLine(Logger.LEVELS.INFO, "[INFO] " .. tostring(msg))
end

function Logger:warn(msg)
    writeLine(Logger.LEVELS.WARN, "[WARN] " .. tostring(msg))
end

function Logger:error(msg)
    writeLine(Logger.LEVELS.ERROR, "[ERROR] " .. tostring(msg))
end

function Logger:debug(msg)
    writeLine(Logger.LEVELS.DEBUG, "[DEBUG] " .. tostring(msg))
end

function Logger:startSession()
    closeFile()
    logFile = nil
    queue = { ("\n===== Session %s =====\n"):format(os_date("%Y-%m-%d %H:%M:%S")) }
end

function Logger:bindSeed(slot, seed)
    if logFile ~= nil then return end

    local name =  sanitize(seed, "no-seed") .. "_" .. sanitize(slot, "no-slot") .. ".txt"
    logFile = log_dir .. "/" .. name

    rotateLogs(name)

    flush()
end

function Logger:safeCall(fn, method_name, ...)
    local ok, result = xpcall(fn, debug.traceback, ...)
    if not ok then
        self:error("Lua crash: " .. tostring(result))
    end
    return result
end

function Logger:callMethod(obj, method_name, ...)
    local args = {...} 
    local fun = obj[method_name]
    if type(fun) ~= "function" and type(fun) ~= "userdata" then
        self:error("callMethod failed, " .. tostring(method_name) .. " is not a function")
        return
    end
    -- self:info(method_name .. " called with " .. tostring(#args) .. " arguments")
    return self:safeCall(function()
        return fun(obj, table.unpack(args)) 
    end)
end

--- Wrap a table with logging
---@param t table
---@param name string
---@return table
function Logger:wrapTable(t, name)
    name = name or "AnonymousTable"
    for k, v in pairs(t) do
        if type(v) == "function" then
            local original = v
            t[k] = function(...)
                return Logger:safeCall(function(...)
                    return original(...)
                end, ...)
            end
            Logger:info("Wrapped function " .. name .. "." .. k)
        elseif type(v) == "table" then
            Logger:wrapTable(v, name .. "." .. tostring(k))
        end
    end
    return t
end

return Logger

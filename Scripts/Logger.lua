---@class Logger
local Logger = {}
Logger.LEVELS = { DEBUG = 1, INFO = 2, WARN = 3, ERROR = 4 }
-- INFO keeps the log readable and cheap; set Logger.level = Logger.LEVELS.DEBUG (console: ap_debug) to diagnose
Logger.level = Logger.LEVELS.INFO


local log_dir = "../../Content/Paks/LogicMods/ClairObscurRandomizer_data/Logs"
local max_logs = 10
local logFile = nil
local boundWithSeed = false -- logFile was named after the seed, not "no-seed"
local queue = {}
local writing = false

CONCURRENT_LOG_HITS = 0
local depth = 0


local os_date, io_open, table_concat = os.date, io.open, table.concat
-- Log files, most recent first. Kept by the mod itself: listing the folder (dir) or creating it (mkdir)
-- goes through cmd.exe, which flashes a console window on every connect.
local index_file = log_dir .. "/logs.index"

local function sanitize(value, fallback)
    if value == nil or value == "" then return fallback end
    return (tostring(value):gsub("[^%w%-]", "_"))
end

---Create the log folder, only when the current log can't be opened in it (first launch): mkdir needs cmd.exe
---@param currentName string
local function ensureLogDir(currentName)
    local f = io_open(log_dir .. "/" .. currentName, "a")
    if f then
        f:close()
        return
    end
    os.execute('mkdir "' .. log_dir .. '"')
end

---Log files in the folder, newest first, asking Windows. Only used once, to build the index.
---@return string[]
local function listLogsFromFolder()
    local files = {}
    local p = io.popen('dir "' .. log_dir .. '" /b /o-d')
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

---Log files from the index, newest first; nil when there is no index yet
---@return string[]|nil
local function readIndex()
    local f = io_open(index_file, "r")
    if f == nil then return nil end
    local files = {}
    for line in f:lines() do
        if line:match("%.txt$") then table.insert(files, line) end
    end
    f:close()
    return files
end

---@param files string[]
local function writeIndex(files)
    local f = io_open(index_file, "w")
    if f == nil then return end
    f:write(table_concat(files, "\n"), "\n")
    f:close()
end

---Put `current` first and split the logs into the ones to keep and the ones to delete
---@param files string[] log files, newest first
---@param current string the log being written now
---@param max integer how many logs to keep
---@return string[] keep
---@return string[] remove
function Logger.RotateList(files, current, max)
    local keep, remove, seen = { current }, {}, { [current] = true }
    for _, file in ipairs(files) do
        if not seen[file] then
            seen[file] = true
            if #keep < max then
                table.insert(keep, file)
            else
                table.insert(remove, file)
            end
        end
    end
    return keep, remove
end

--- Rotate logs by keeping only the last `max_logs` files
local function rotateLogs(currentName)
    ensureLogDir(currentName)
    -- The folder is listed once, to build the index, then the index is used
    local files = readIndex() or listLogsFromFolder()
    local keep, remove = Logger.RotateList(files, currentName, max_logs)
    for _, file in ipairs(remove) do
        os.remove(log_dir .. "/" .. file)
    end
    writeIndex(keep)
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
    if Logger.LEVELS.DEBUG < Logger.level then return end
    writeLine(Logger.LEVELS.DEBUG, "[DEBUG] " .. tostring(msg))
end

---Keys already logged by warnOnce this session
Logger.said = {}

---A warning that would repeat every time its code runs: logged once per session and key
---@param key string
---@param msg any
function Logger:warnOnce(key, msg)
    if Logger.said[key] then return end
    Logger.said[key] = true
    self:warn(msg)
end

function Logger:startSession()
    closeFile()
    logFile = nil
    boundWithSeed = false
    queue = { ("\n===== Session %s =====\n"):format(os_date("%Y-%m-%d %H:%M:%S")) }
end

---Whether to (re)name the log file: once, unless it was named before the seed was known
---@param bound boolean a log file is already in use
---@param boundWithSeed boolean that file was named after the seed
---@param seed any the seed now known, or nil
---@return boolean
function Logger.ShouldBind(bound, boundWithSeed, seed)
    if not bound then return true end
    return not boundWithSeed and seed ~= nil
end

function Logger:bindSeed(slot, seed)
    if not Logger.ShouldBind(logFile ~= nil, boundWithSeed, seed) then return end
    -- A "no-seed" log keeps what was written so far; the rest of the session goes to the seed's log
    local renaming = logFile ~= nil
    closeFile()
    boundWithSeed = seed ~= nil
    if renaming then
        queue[#queue + 1] = ("\n===== Session %s (continued) =====\n"):format(os_date("%Y-%m-%d %H:%M:%S"))
    end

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

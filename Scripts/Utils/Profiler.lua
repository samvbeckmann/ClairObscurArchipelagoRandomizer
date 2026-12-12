---Game-thread timing for hunting stutters: logs any measured call slower than THRESHOLD_MS
---@class Profiler
local Profiler = {}

--- Half a frame at 60 fps
Profiler.THRESHOLD_MS = 8

local clock = os.clock

---Run fn and log how long it took when it was slow
---@param label string
---@param fn function
---@return any ... fn's results
function Profiler.Measure(label, fn, ...)
    local t0 = clock()
    local results = table.pack(fn(...))
    Profiler.Add(label, Profiler.Report(label, t0))
    return table.unpack(results, 1, results.n)
end

---Log the time since t0 when it is over the threshold
---@param label string
---@param t0 number os.clock() at the start
---@return number ms
function Profiler.Report(label, t0)
    local ms = (clock() - t0) * 1000
    if ms >= Profiler.THRESHOLD_MS then
        Logger:warn(("[PERF] %s: %.1f ms"):format(label, ms))
    end
    return ms
end

---Running totals per label: how often something ran and how long it took in all
Profiler.totals = {}

---Add one run to a label's totals
---@param label string
---@param ms number
function Profiler.Add(label, ms)
    local entry = Profiler.totals[label]
    if entry == nil then
        entry = { calls = 0, ms = 0 }
        Profiler.totals[label] = entry
    end
    entry.calls = entry.calls + 1
    entry.ms = entry.ms + ms
end

---Run fn, adding its time to the label's totals
---@param label string
---@param fn function
---@return any ... fn's results
function Profiler.Track(label, fn, ...)
    local t0 = clock()
    local results = table.pack(fn(...))
    Profiler.Add(label, (clock() - t0) * 1000)
    return table.unpack(results, 1, results.n)
end

---The busiest labels since the last summary, most time first, and clears the totals
---@param limit integer
---@return string|nil line nil when nothing ran
function Profiler.Summary(limit)
    local rows = {}
    for label, entry in pairs(Profiler.totals) do rows[#rows + 1] = { label = label, calls = entry.calls, ms = entry.ms } end
    Profiler.totals = {}
    if #rows == 0 then return nil end
    table.sort(rows, function(a, b)
        if a.ms ~= b.ms then return a.ms > b.ms end
        return a.calls > b.calls
    end)
    local parts = {}
    for i = 1, math.min(limit, #rows) do
        parts[#parts + 1] = ("%s %dx %.0f ms"):format(rows[i].label, rows[i].calls, rows[i].ms)
    end
    return table.concat(parts, " | ")
end

---Logs a summary every interval
---@param interval_ms integer
function Profiler.StartSummaries(interval_ms)
    LoopInGameThreadWithDelay(interval_ms, function()
        local line = Profiler.Summary(16)
        if line then Logger:info(("[PERF] Last %ds: %s"):format(interval_ms // 1000, line)) end
    end)
end

return Profiler

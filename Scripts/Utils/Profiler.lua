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
    Profiler.Report(label, t0)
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

return Profiler

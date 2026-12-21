---One mod-owned timer for short delays.
---UE4SS keeps a list of delayed actions that its engine-tick hook walks every frame. A release of hundreds of
---items made the mod add hundreds of them from inside other timer callbacks (loot cards, take-backs, traps),
---and twice UE4SS then threw "Ref was not function" and removed that hook, which stopped every timer in the mod.
---Install() replaces ExecuteWithDelay with a queue run by one loop that is never cancelled, so UE4SS's list
---stays the same however many delays the mod asks for.
---@class Later
local Later = {}

---Milliseconds between runs of the queue
Later.STEP_MS = 50

---Milliseconds since the loop started, advanced by Run
Later.now = 0
---@type { due: number, fn: function }[]
Later.tasks = {}
---True while queued callbacks run (they are on the game thread already)
Later.inGameThread = false
Later.installed = false

---Runs `fn` on the game thread after about `ms` milliseconds
---@param ms number
---@param fn function
function Later.After(ms, fn)
    table.insert(Later.tasks, { due = Later.now + (tonumber(ms) or 0), fn = fn })
end

---Advances the clock one step and runs what is due; a callback that queues more waits for a later run
function Later.Run()
    Later.now = Later.now + Later.STEP_MS
    if Later.tasks[1] == nil then return end -- nothing queued: no tables built 20 times a second
    local due, kept = {}, {}
    for _, task in ipairs(Later.tasks) do
        if task.due <= Later.now then table.insert(due, task) else table.insert(kept, task) end
    end
    Later.tasks = kept
    Later.inGameThread = true
    for _, task in ipairs(due) do
        local ok, err = pcall(task.fn)
        if not ok and Logger then Logger:error("Delayed call failed: " .. tostring(err)) end
    end
    Later.inGameThread = false
end

---Starts the loop and routes ExecuteWithDelay through it. ExecuteInGameThread called from a queued callback
---runs at once (it is already on the game thread), so a delay doesn't add a second UE4SS action either.
function Later.Install()
    if Later.installed then return end
    Later.installed = true
    local runInGameThread = ExecuteInGameThread
    ExecuteWithDelay = function(ms, fn) Later.After(ms, fn) end
    ExecuteInGameThread = function(fn)
        if Later.inGameThread then return fn() end
        return runInGameThread(fn)
    end
    LoopInGameThreadWithDelay(Later.STEP_MS, Later.Run)
end

return Later

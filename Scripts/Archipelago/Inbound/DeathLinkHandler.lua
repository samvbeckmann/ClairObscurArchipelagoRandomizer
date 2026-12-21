local Dump = require("Utils.TableHelpers").Dump
---@class DeathLinkHandler
local DeathLinkHandler = {}

---Handle a bounce data
---This is the main entry point called by the EventDispatcher
---Filter and process the data ensuring is a correct format before handle death link
---@param bounceData any Array of items received from server
function DeathLinkHandler:Handle(bounceData)
    local json = bounceData
    if type(json) == "string" then
        json = JSON.decode(json)
    end

    local tags = json.tags
    local data = json.data

    if not tags or not data then
        return
    end

    for _, tag in ipairs(tags) do
        if tag == "DeathLink" then
            self:HandleDeathLink(data)
            return
        end
    end
end

---Handle death link (if a player with the tag "DeathLink" dies)
---@param data table<string, any> The death link data
function DeathLinkHandler:HandleDeathLink(data)
    if not Archipelago then return end

    if data.source == Archipelago.slot then
        return
    end

    self:ShowInFeed(data.source, data.cause, false)

    if not Archipelago:CanReceiveDeathLink() then
        local last = Archipelago:LastDeathLinkInSeconds()
        Logger:info("Receiving deathlink but the last one was in " .. last .. " seconds, aborting it...")
        return
    end

    Archipelago.wasDeathLinked = true
    local currentDeathLink = data.time

    Logger:info("DeathLink received: " .. Dump(data))
    Logger:info("Last received at: " .. Archipelago.lastDeathLink)

    if data.cause == nil then
        data.cause = data.source
    end

    -- wasDeathLinked stays set until it's applied, so a second death link can't stack on a waiting one
    Archipelago.lastDeathLink = currentDeathLink
    self:Apply(data.cause, { waited = 0, readyPolls = 0 })
end

---Shows a death link in the on-screen feed. A UI failure never stops the death link itself.
---@param source string|nil
---@param cause string|nil
---@param is_self boolean
function DeathLinkHandler:ShowInFeed(source, cause, is_self)
    local ok, err = pcall(function()
        ClientBP:PushToLogger(require("Archipelago.Inbound.FeedText").DeathLink(source, cause, is_self))
    end)
    if not ok then Logger:warn("Death link not shown in the feed: " .. tostring(err)) end
end

DeathLinkHandler.POLL_MS = 500
DeathLinkHandler.MAX_WAIT_MS = 60000
---Polls in a row the battle must be "ready" before it's abandoned, so the intro has settled
DeathLinkHandler.READY_POLLS = 2

---What to do with a death link, given the battle phase and how long it has waited.
---Abandoning a battle that is still loading (or already ending) softlocks the game,
---so those wait. Once there's no battle, or after waiting too long, it applies the exploration penalty.
---@param phase "none"|"loading"|"ready"|"ending"
---@param wait { waited: integer, readyPolls: integer }
---@return "kill"|"explore"|"wait"
function DeathLinkHandler.Action(phase, wait)
    if phase == "none" then return "explore" end
    if wait.waited >= DeathLinkHandler.MAX_WAIT_MS then return "explore" end
    if phase == "ready" and wait.readyPolls + 1 >= DeathLinkHandler.READY_POLLS then return "kill" end
    return "wait"
end

---Apply the death link now or wait for the battle to be in a state that can take it
---@param cause string
---@param wait { waited: integer, readyPolls: integer }
function DeathLinkHandler:Apply(cause, wait)
    local phase = Battle and Battle:Phase() or "none"
    local action = DeathLinkHandler.Action(phase, wait)
    if phase ~= "none" and (wait.waited == 0 or action ~= "wait") and Battle and Battle.lastState then
        Logger:debug("DeathLink battle state (" .. phase .. " -> " .. action .. "): " .. Dump(Battle.lastState))
    end

    if action == "wait" then
        if wait.waited == 0 then
            Logger:info("DeathLink waiting for the battle (" .. phase .. "): " .. cause)
        end
        local nextWait = {
            waited = wait.waited + self.POLL_MS,
            readyPolls = phase == "ready" and wait.readyPolls + 1 or 0,
        }
        ExecuteWithDelay(self.POLL_MS, function()
            ExecuteInGameThread(function()
                local ok, err = pcall(self.Apply, self, cause, nextWait)
                if not ok then
                    Logger:error("DeathLink failed: " .. tostring(err))
                    Archipelago.wasDeathLinked = false
                end
            end)
        end)
        return
    end

    if action == "kill" then
        Logger:info("DeathLink during battle: " .. cause)
        if Characters then
            Characters:KillAll()
        end
    else
        if phase ~= "none" then
            Logger:warn("DeathLink gave up waiting for the battle (" .. phase .. ")")
        end
        Logger:info("DeathLink outside battle: " .. cause)
        if Inventory then
            Inventory:RemoveConsumable()
        end
        if Characters then
            Characters:SetHPAll(1)
        end
    end

    Archipelago.wasDeathLinked = false
end

return DeathLinkHandler
---Fades each line of the on-screen Archipelago feed out, then removes it, LIFETIME seconds after it appears.
---The console widget (WBP_ModConsole) keeps lines until it's full. New lines are followed as UE4SS builds them
---(NotifyOnNewObject): searching all objects for them crashed UE4SS during level streaming before.
---@class FeedFade
local FeedFade = {}

FeedFade.CLASS = "/Game/Mods/ClairObscurRandomizer/UI/Widget/WBP_ConsoleLine.WBP_ConsoleLine_C"
---Seconds a line stays on screen
FeedFade.LIFETIME = 20
---Seconds of fading at the end of that
FeedFade.FADE = 0.5
---Seconds per Tick (it runs in the 100 ms item loop)
FeedFade.STEP = 0.1

---Feed clock, in seconds since the mod started, advanced by Tick
FeedFade.clock = 0
---@type { widget: UObject, born: number }[]
FeedFade.lines = {}
FeedFade.watching = false
---Birth time for the next line built: a replayed message keeps its own age
---@type number|nil
FeedFade.nextBorn = nil

---Opacity of a line this old, or nil once it should be gone
---@param age number
---@return number|nil
function FeedFade.Opacity(age)
    if age >= FeedFade.LIFETIME then return nil end
    local left = FeedFade.LIFETIME - age
    if left < FeedFade.FADE then return left / FeedFade.FADE end
    return 1
end

---Whether a message pushed at `born` should still be shown
---@param born number
---@return boolean
function FeedFade:IsFresh(born)
    return FeedFade.Opacity(self.clock - born) ~= nil
end

---Starts following new feed lines. Safe to call again; retries until UE4SS accepts it.
function FeedFade:Watch()
    if self.watching then return end
    local ok = pcall(NotifyOnNewObject, self.CLASS, function(widget)
        local named, name = pcall(function() return widget:GetFName():ToString() end)
        if named and type(name) == "string" and name:find("^Default__") then return end
        table.insert(self.lines, { widget = widget, born = self.nextBorn or self.clock })
    end)
    self.watching = ok
end

---@param widget UObject
---@return boolean
local function IsLive(widget)
    local ok, valid = pcall(function() return widget:IsValid() end)
    return ok and valid == true
end

---Advances the clock and fades or removes the lines that are old enough
function FeedFade:Tick()
    self.clock = self.clock + self.STEP
    local kept = {}
    for _, line in ipairs(self.lines) do
        if IsLive(line.widget) then
            local opacity = FeedFade.Opacity(self.clock - line.born)
            if opacity == nil then
                pcall(function() line.widget:RemoveFromParent() end)
            else
                if opacity < 1 then pcall(function() line.widget:SetRenderOpacity(opacity) end) end
                table.insert(kept, line)
            end
        end
    end
    self.lines = kept
end

return FeedFade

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

---Seconds the feed takes to slide up when a new line appears at the bottom
FeedFade.SLIDE = 0.2
---Milliseconds between slide frames
FeedFade.FRAME_MS = 16
---lines are the ones still fading in, each with its own progress
---{ box: UObject, lines: { widget: UObject, t: number }[], from: number, t: number }|nil
FeedFade.slide = nil
FeedFade.slideLoop = nil

---Ease-out for the slide: fast first, settling at the end
---@param t number 0..1
---@return number
function FeedFade.Ease(t)
    if t >= 1 then return 1 end
    if t <= 0 then return 0 end
    return 1 - (1 - t) ^ 3
end

---Feed offset (px, positive is down) at progress t of a slide that started at `from`
---@param from number
---@param t number
---@return number
function FeedFade.Offset(from, t)
    return from * (1 - FeedFade.Ease(t))
end

---Height of a line widget, or nil when it can't be measured
---@param widget UObject
---@return number|nil
local function LineHeight(widget)
    local ok, size = pcall(function()
        widget:ForceLayoutPrepass()
        return widget:GetDesiredSize()
    end)
    if not ok or size == nil then return nil end
    local h = tonumber(size.Y)
    if h == nil or h <= 0 then return nil end
    return h
end

---Draws one frame of the slide; ends it once it's done
function FeedFade:SlideFrame()
    local slide = self.slide
    if slide == nil then return true end
    -- A level change destroys the feed, even mid-slide. pcall doesn't catch a call on a destroyed object: it crashes
    if not IsLive(slide.box) then
        self.slide = nil
        return true
    end
    local step = self.FRAME_MS / 1000 / self.SLIDE
    slide.t = math.min(1, slide.t + step)
    local offset = FeedFade.Offset(slide.from, slide.t)
    local ok = pcall(function() slide.box:SetRenderTranslation({ X = 0.0, Y = offset }) end)
    local fading = {}
    for _, line in ipairs(slide.lines) do
        line.t = ok and math.min(1, line.t + step) or 1
        if IsLive(line.widget) then
            pcall(function() line.widget:SetRenderOpacity(FeedFade.Ease(line.t)) end)
            if line.t < 1 then table.insert(fading, line) end
        end
    end
    slide.lines = fading
    if not ok or slide.t >= 1 then
        self.slide = nil
        return true
    end
    return false
end

---Slides the feed up into place after a new line was added at the bottom (call right after adding it).
---The layout has already pushed the older lines up: the feed is first moved down by the new line's height, so they
---start where they were, then eases back to where it now belongs.
function FeedFade:SlideIn()
    local newest = self.lines[#self.lines]
    if newest == nil or newest.born ~= self.clock or #self.lines < 2 then return end
    if not IsLive(newest.widget) then return end
    local ok, box = pcall(function() return newest.widget:GetParent():GetParent() end)
    if not ok or box == nil or not IsLive(box) then return end
    local h = LineHeight(newest.widget)
    if h == nil then return end
    if self.slide and not IsLive(self.slide.box) then self.slide = nil end -- the previous level's feed
    local current = self.slide and FeedFade.Offset(self.slide.from, self.slide.t) or 0
    -- Lines that arrived moments ago keep fading in: dropping them here left them invisible
    local lines = self.slide and self.slide.lines or {}
    table.insert(lines, { widget = newest.widget, t = 0 })
    self.slide = { box = box, lines = lines, from = current + h, t = 0 }
    pcall(function()
        box:SetRenderTranslation({ X = 0.0, Y = current + h })
        newest.widget:SetRenderOpacity(0.0)
    end)
    self:StartSlideLoop()
end

---Starts the frame loop once; it idles while no slide runs. It is never cancelled: cancelling a delayed action
---from its own callback made UE4SS drop its whole engine-tick hook ("Ref was not function"), which stopped
---every timer in the mod (item loop, server poll, Escape to Continent) after a large release.
function FeedFade:StartSlideLoop()
    if self.slideLoop ~= nil then return end
    self.slideLoop = LoopInGameThreadWithDelay(self.FRAME_MS, function()
        if self.slide == nil then return end
        local ok = pcall(self.SlideFrame, self)
        if not ok then self.slide = nil end
    end)
end

return FeedFade

local Runner = require("runner")
local FeedFade = require("Game.FeedFade")

local test, check, equal = Runner.test, Runner.check, Runner.equal

test("a feed line is opaque, then fades over its last seconds, then goes", function()
    equal(FeedFade.Opacity(0), 1, "new line")
    equal(FeedFade.Opacity(19.4), 1, "before the fade")
    check(math.abs(FeedFade.Opacity(19.75) - 0.5) < 1e-9, "halfway through the fade")
    check(FeedFade.Opacity(20) == nil, "gone at 20 s")
end)

test("Tick fades and removes lines by age, and drops dead widgets", function()
    local function widget()
        local w = { valid = true, removed = false, opacity = 1 }
        function w:IsValid() return self.valid end
        function w:RemoveFromParent() self.removed = true end
        function w:SetRenderOpacity(o) self.opacity = o end
        return w
    end
    local old, fading, dead = widget(), widget(), widget()
    dead.valid = false
    FeedFade.clock = 100
    FeedFade.lines = { { widget = old, born = 80 }, { widget = fading, born = 80.35 }, { widget = dead, born = 99 } }
    FeedFade:Tick() -- clock 100.1
    check(old.removed, "the 20 s old line stayed")
    check(not fading.removed and fading.opacity < 1, "the 19.75 s old line didn't fade")
    equal(#FeedFade.lines, 1, "removed and dead lines are still followed")
    check(FeedFade:IsFresh(95) and not FeedFade:IsFresh(70), "IsFresh is off")
    FeedFade.lines, FeedFade.clock = {}, 0
end)

test("the slide eases from the start offset to zero", function()
    equal(FeedFade.Offset(-30, 0), -30, "starts at the new line's height")
    equal(FeedFade.Offset(-30, 1), 0, "ends in place")
    local mid = FeedFade.Offset(-30, 0.5)
    check(mid > -15 and mid < 0, "ease-out covers most of the way by halfway")
end)

test("a slide frame moves the box and fades the new line in, then stops", function()
    local box = { t = nil }
    function box:SetRenderTranslation(v) self.t = v.Y end
    local line = { op = nil }
    function line:IsValid() return true end
    function line:SetRenderOpacity(o) self.op = o end
    FeedFade.slide = { box = box, line = line, from = -20, t = 0 }
    local done = FeedFade:SlideFrame()
    check(not done and box.t < 0 and box.t > -20 and line.op > 0, "first frame")
    for _ = 1, 20 do done = FeedFade:SlideFrame() if done then break end end
    check(done and box.t == 0 and line.op == 1 and FeedFade.slide == nil, "slide didn't finish in place")
end)

test("the slide loop starts once and is never cancelled", function()
    local started, cancelled = 0, 0
    local savedLoop, savedCancel = LoopInGameThreadWithDelay, CancelDelayedAction
    local tick
    LoopInGameThreadWithDelay = function(_, fn) started = started + 1; tick = fn; return 7 end
    CancelDelayedAction = function() cancelled = cancelled + 1 end
    FeedFade.slideLoop, FeedFade.slide = nil, nil
    FeedFade:StartSlideLoop()
    FeedFade:StartSlideLoop()
    local box = { SetRenderTranslation = function() end }
    FeedFade.slide = { box = box, line = nil, from = -20, t = 0 }
    for _ = 1, 30 do tick() end
    tick()
    check(started == 1 and cancelled == 0 and FeedFade.slide == nil, "loop restarted or cancelled")
    LoopInGameThreadWithDelay, CancelDelayedAction = savedLoop, savedCancel
    FeedFade.slideLoop = nil
end)

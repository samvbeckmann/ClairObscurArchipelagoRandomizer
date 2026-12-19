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

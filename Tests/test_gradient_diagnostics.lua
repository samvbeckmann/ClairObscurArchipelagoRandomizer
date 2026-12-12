local Runner = require("runner")
local Diagnostics = require("Game.GradientDiagnostics")

local test, check, equal = Runner.test, Runner.check, Runner.equal

test("an unknown item is logged once and asks for a new report", function()
    Diagnostics.unknown_items, Diagnostics.reported = {}, true
    Diagnostics:OnItemAdded("Quest_SomeUnlock", { Potion = "Consumable" })
    check(Diagnostics.unknown_items.Quest_SomeUnlock, "unknown item not remembered")
    check(not Diagnostics.reported, "report not re-armed")
    Diagnostics.reported = true
    Diagnostics:OnItemAdded("Quest_SomeUnlock", {})
    check(Diagnostics.reported, "re-armed twice for the same item")
end)

test("a known item is ignored", function()
    Diagnostics.unknown_items, Diagnostics.reported = {}, true
    Diagnostics:OnItemAdded("Potion", { Potion = "Consumable" })
    equal(next(Diagnostics.unknown_items), nil)
    check(Diagnostics.reported, "known item re-armed the report")
end)

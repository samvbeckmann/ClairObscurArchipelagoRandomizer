local Runner = require("runner")
local ItemsHandler = require("Archipelago.Inbound.ItemsHandler")

local test, equal = Runner.test, Runner.equal

local function Batch(first, last)
    local items = {}
    for index = first, last do
        items[#items + 1] = { item = 1000 + index, index = index, player = 0 }
    end
    return items
end

test("a resync while the first batch is still queued adds nothing", function()
    ItemsHandler.queue = {}
    equal(ItemsHandler:Enqueue(Batch(0, 11)), 12)
    equal(ItemsHandler:Enqueue(Batch(0, 11)), 0)
    equal(#ItemsHandler.queue, 12)
end)

test("a resync only adds the items not queued yet", function()
    ItemsHandler.queue = {}
    ItemsHandler:Enqueue(Batch(0, 4))
    equal(ItemsHandler:Enqueue(Batch(0, 7)), 3)
    equal(#ItemsHandler.queue, 8)
    equal(ItemsHandler.queue[8].index, 7)
end)

test("the same index twice in one batch is queued once", function()
    ItemsHandler.queue = {}
    equal(ItemsHandler:Enqueue({ { item = 1, index = 3 }, { item = 1, index = 3 } }), 1)
end)

test("items already drained can be queued again (a reload may need them back)", function()
    ItemsHandler.queue = {}
    ItemsHandler:Enqueue(Batch(0, 2))
    ItemsHandler.queue = {}
    equal(ItemsHandler:Enqueue(Batch(0, 2)), 3)
end)

test("nothing is drained while a new save waits for its setup", function()
    local saved_runtime, saved_ap = RuntimeState, Archipelago
    RuntimeState = { needs_new_game_setup = true }
    Archipelago = { CanReceiveItems = function() return true end }
    ItemsHandler.queue = {}
    ItemsHandler:Enqueue(Batch(0, 2))

    ItemsHandler:Drain()

    equal(#ItemsHandler.queue, 3)
    RuntimeState, Archipelago = saved_runtime, saved_ap
    ItemsHandler.queue = {}
end)

test("received items wait while a cutscene plays", function()
    local saved_client, saved_ap, saved_state, saved_battle = ClientBP, Archipelago, RuntimeState, Battle
    Battle = { Phase = function() return "none" end }
    local playing = true
    RuntimeState = { needs_new_game_setup = false }
    local processed = 0
    ClientBP = { IsPlayingCinematic = function() return playing end }
    Archipelago = { CanReceiveItems = function() return true end }
    local saved_process = ItemsHandler.ProcessItem
    ItemsHandler.ProcessItem = function() processed = processed + 1 end
    ItemsHandler.queue = {}
    ItemsHandler:Enqueue(Batch(0, 1))
    ItemsHandler:Drain()
    equal(processed, 0, "an item was granted during the cutscene")
    playing = false
    ItemsHandler:Drain()
    equal(processed, 2, "the items were not granted after the cutscene")
    ItemsHandler.ProcessItem = saved_process
    ClientBP, Archipelago, RuntimeState, Battle = saved_client, saved_ap, saved_state, saved_battle
end)

test("received items wait until a battle is over", function()
    local saved_client, saved_ap, saved_state, saved_battle = ClientBP, Archipelago, RuntimeState, Battle
    local phase = "loading"
    Battle = { Phase = function() return phase end }
    RuntimeState = { needs_new_game_setup = false }
    ClientBP = { IsPlayingCinematic = function() return false end }
    Archipelago = { CanReceiveItems = function() return true end }
    local processed = 0
    local saved_process = ItemsHandler.ProcessItem
    ItemsHandler.ProcessItem = function() processed = processed + 1 end
    ItemsHandler.queue = {}
    ItemsHandler:Enqueue(Batch(0, 1))
    ItemsHandler:Drain()
    phase = "ready"
    ItemsHandler:Drain()
    equal(processed, 0, "an item was granted during the battle")
    phase = "none"
    ItemsHandler:Drain()
    equal(processed, 2, "the items were not granted after the battle")
    ItemsHandler.ProcessItem = saved_process
    ClientBP, Archipelago, RuntimeState, Battle = saved_client, saved_ap, saved_state, saved_battle
end)

local Runner = require("runner")
local FeedText = require("Archipelago.Inbound.FeedText")

local test, equal = Runner.test, Runner.equal

local lookup = {
    self_slot = 2,
    player = function(slot) return ({ [1] = "Alice", [2] = "Mal" })[slot] end,
    item = function(id) return ({ [10] = "Hookshot", [11] = "Rupee", [12] = "Bomb Trap", [13] = "Shield" })[id] end,
    location = function(id) return ({ [20] = "Chest <1>" })[id] end,
}

test("a sent item uses player, item and location colours", function()
    local parts = {
        { type = "player_id", text = "2" }, { text = " sent " },
        { type = "item_id", text = "10", player = 1, flags = 1 }, { text = " to " },
        { type = "player_id", text = "1" }, { text = " (" },
        { type = "location_id", text = "20", player = 2 }, { text = ")" },
    }
    equal(FeedText.Build(parts, lookup),
        "<CurrentPlayer>Mal</> sent <Progressive>Hookshot</> to <OtherPlayer>Alice</> (<Location>Chest &lt;1&gt;</>)",
        "wrong text")
end)

test("item colours follow the flags", function()
    equal(FeedText.ItemStyle(0), "Filler", "filler")
    equal(FeedText.ItemStyle(2), "Useful", "useful")
    equal(FeedText.ItemStyle(4), "Trap", "trap")
    equal(FeedText.ItemStyle(3), "Progressive", "progression wins over useful")
    equal(FeedText.ItemStyle(nil), "Filler", "no flags")
end)

test("entrances, names and colour parts are styled; unknown colours stay plain", function()
    local parts = {
        { type = "entrance_name", text = "Cave" }, { text = " " },
        { type = "color", color = "red", text = "Danger" }, { text = " " },
        { type = "color", color = "bold", text = "plain" },
    }
    equal(FeedText.Build(parts, lookup), "<Entrance>Cave</> <Trap>Danger</> plain", "wrong text")
end)

test("a death link styles the source inside the cause", function()
    equal(FeedText.DeathLink("Alice", "Alice fell in a pit", false),
        "<Trap>Death Link</> <OtherPlayer>Alice</> fell in a pit", "source in cause")
    equal(FeedText.DeathLink("Alice", "boom", false), "<Trap>Death Link</> <OtherPlayer>Alice</>: boom", "source not in cause")
    equal(FeedText.DeathLink("Mal", nil, true), "<Trap>Death Link</> <CurrentPlayer>Mal</> died", "no cause, self")
end)

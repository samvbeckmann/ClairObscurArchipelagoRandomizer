local Runner = require("runner")
local Journals = require("Game.Journals")

local test, check, equal = Runner.test, Runner.check, Runner.equal

local TYPES = { Journal_Exp84 = "Journal", Journal_Aline = "Journal", LancelierFoot = "Monoco Foot" }

test("a journal pickup is a check only with the option on", function()
    check(Journals.IsCheck("Journal_Exp84", TYPES, true), "journal not sent")
    check(not Journals.IsCheck("Journal_Exp84", TYPES, false), "journal sent with the option off")
    check(not Journals.IsCheck("LancelierFoot", TYPES, true), "a foot counted as a journal")
    check(not Journals.IsCheck("Unknown_Item", TYPES, true), "an unknown item counted as a journal")
end)

test("a sync sends the journals held that were not sent yet", function()
    local held = { Journal_Exp84 = true, Journal_Aline = true }
    local sent = Journals.ToSend({ "Journal_Aline", "Journal_Exp81", "Journal_Exp84" },
        function(item) return held[item] == true end, { Journal_Aline = true })
    equal(table.concat(sent, ","), "Journal_Exp84", "wrong journals sent")
end)

test("every journal in the data is a journal location", function()
    local items, locations = JSON.read_file("data/items.json"), JSON.read_file("data/locations.json")
    local journal_locations = {}
    for _, location in ipairs(locations) do
        if location.type == "Journal" then journal_locations[location.internal_name] = true end
    end
    local count = 0
    for _, item in ipairs(items) do
        if item.type == "Journal" then
            count = count + 1
            check(journal_locations[item.internal_name], "no location for " .. item.internal_name)
        end
    end
    equal(count, 49, "wrong number of journals")
end)

test("Old Lumiere's story completing gives Journal 58 once no cutscene plays, and sends it", function()
    local saved = { E = ExecuteWithDelay, C = ClientBP, A = Archipelago, I = Inventory, O = Options, L = Logger }
    local pending, cinematic, held, sent = {}, true, {}, {}
    ExecuteWithDelay = function(_, fn) table.insert(pending, fn) end
    ClientBP = { IsPlayingCinematic = function() return cinematic end }
    Archipelago = { CanReceiveItems = function() return true end, IsConnected = function() return true end,
                    SendLocationCheck = function(_, name) table.insert(sent, name) end }
    Inventory = { HasItem = function(_, item) return held[item] == true end,
                  AddItem = function(_, item) held[item] = true end }
    Options = { IsEnabled = function() return true end }
    Logger = { info = function() end, error = function() end }
    local function tick() local fns = pending; pending = {}; for _, fn in ipairs(fns) do fn() end end

    Journals:OnObjective("10_OldLumiere", false)
    equal(#pending, 0, "an unfinished step gave the journal")
    Journals:OnObjective("10_OldLumiere", true)
    tick()
    check(not held.Journal_Exp58, "given during a cutscene")
    cinematic = false
    tick()
    check(held.Journal_Exp58, "journal not given")
    equal(table.concat(sent, ","), "Journal_Exp58", "check not sent")
    Journals:OnObjective("10_OldLumiere", true)
    tick()
    equal(#sent, 1, "given twice")

    ExecuteWithDelay, ClientBP, Archipelago, Inventory, Options, Logger = saved.E, saved.C, saved.A, saved.I, saved.O, saved.L
    Journals.sent = {}
end)

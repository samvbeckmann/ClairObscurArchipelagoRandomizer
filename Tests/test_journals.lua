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

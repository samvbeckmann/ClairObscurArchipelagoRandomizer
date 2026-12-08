local Runner = require("runner")
local BattleHooks = require("Hooks.IndividualHooks.BattleHooks")

local test, equal = Runner.test, Runner.equal

---Wraps a value the way UE4SS passes hook params
local function Param(value)
    return { get = function() return value end }
end

---Fake Archipelago global that counts death links sent
local function FakeArchipelago(deathLink)
    local fake = { death_link = deathLink, sent = {} }
    function fake:IsInitialized() return true end
    function fake:SendDeathLink(msg) table.insert(self.sent, msg) end
    return fake
end

local function FakeBattleManager(canSendReserve)
    return { CanSendReserveTeam = function() return canSendReserve end }
end

local function WithArchipelago(deathLink, fn)
    local previous = Archipelago
    Archipelago = FakeArchipelago(deathLink)
    local ok, err = pcall(fn, Archipelago)
    Archipelago = previous
    if not ok then error(err, 0) end
end


test("party wipe without a reserve team sends a death link", function()
    WithArchipelago(true, function(ap)
        BattleHooks:OnPartyWipe()(Param(FakeBattleManager(false)))
        equal(#ap.sent, 1)
    end)
end)

test("party wipe with a reserve team available waits for the answer", function()
    WithArchipelago(true, function(ap)
        BattleHooks:OnPartyWipe()(Param(FakeBattleManager(true)))
        equal(#ap.sent, 0)
    end)
end)

test("declining the reserve team sends a death link", function()
    WithArchipelago(true, function(ap)
        BattleHooks:OnPartyWipe()(Param(FakeBattleManager(true)))
        BattleHooks:OnReserveTeamResponse()(Param(FakeBattleManager(true)), Param(false))
        equal(#ap.sent, 1)
        equal(ap.sent[1], BattleHooks.PARTY_WIPE_CAUSE)
    end)
end)

test("sending the reserve team is not a death until it is wiped too", function()
    WithArchipelago(true, function(ap)
        BattleHooks:OnPartyWipe()(Param(FakeBattleManager(true)))
        BattleHooks:OnReserveTeamResponse()(Param(FakeBattleManager(true)), Param(true))
        equal(#ap.sent, 0)

        -- reserve team wiped: no more reserve to send
        BattleHooks:OnPartyWipe()(Param(FakeBattleManager(false)))
        equal(#ap.sent, 1)
    end)
end)

test("nothing is sent when death link is off", function()
    WithArchipelago(false, function(ap)
        BattleHooks:OnPartyWipe()(Param(FakeBattleManager(false)))
        BattleHooks:OnReserveTeamResponse()(Param(FakeBattleManager(true)), Param(false))
        equal(#ap.sent, 0)
    end)
end)

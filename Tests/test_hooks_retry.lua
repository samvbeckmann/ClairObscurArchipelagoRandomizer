local Runner = require("runner")
local test, equal = Runner.test, Runner.equal

---Runs fn with Hooks.index loaded over fakes: ChestHooks and BattleHooks register one hook each
local function with_hooks(fn)
    local names = { "Chest", "Battle", "Save", "Quest", "Location", "Character", "Inventory", "UI", "Other", "Shop", "Cosmetic" }
    local fake = { broken = false, live = 0, attempts = 0, clock = 0 }
    local old, loaded = {}, { "Hooks.index", "Hooks.IndividualHooks.CapacityHook" }
    for _, name in ipairs(names) do table.insert(loaded, "Hooks.IndividualHooks." .. name .. "Hooks") end
    for _, name in ipairs(loaded) do old[name] = package.loaded[name]; package.loaded[name] = { Register = function() end } end
    package.loaded["Hooks.index"] = nil
    package.loaded["Hooks.IndividualHooks.ChestHooks"] = { Register = function(_, manager)
        manager:Register("/Game/A.A_C:F", function() end, "A")
    end }
    package.loaded["Hooks.IndividualHooks.BattleHooks"] = { Register = function(_, manager)
        manager:Register("/Game/B.B_C:F", function() end, "B")
    end }
    local globals = { RegisterHook, UnregisterHook, LootCards, Options, os.clock }
    RegisterHook = function(path)
        if path:find("/B%.") then
            fake.attempts = fake.attempts + 1
            if fake.broken then error("no UFunction with the specified name was found") end
        end
        fake.live = fake.live + 1
        return 1, 2
    end
    UnregisterHook = function() fake.live = fake.live - 1 end
    LootCards = { Register = function() end }
    Options = { IsEnabled = function() return false end }
    os.clock = function() return fake.clock end
    local ok, err = pcall(function() fn(require("Hooks.index"), fake) end)
    RegisterHook, UnregisterHook, LootCards, Options, os.clock = table.unpack(globals, 1, 5)
    for _, name in ipairs(loaded) do package.loaded[name] = old[name] end
    if not ok then error(err, 0) end
end

test("hooks that can't be registered yet are tried again, never half registered", function()
    with_hooks(function(hooks, fake)
        fake.broken = true
        hooks:Register()
        equal(fake.live, 0, "some hooks were left registered")
        hooks:Tick()
        equal(fake.attempts, 1, "tried again at once")
        fake.broken, fake.clock = false, 10
        hooks:Tick(); hooks:Tick()
        equal(fake.live, 2)
        equal(fake.attempts, 2, "registered again after it worked")
    end)
end)

test("disconnecting stops the retries, and retries don't go on forever", function()
    with_hooks(function(hooks, fake)
        fake.broken = true
        hooks:Register()
        hooks:Unregister()
        fake.clock = 10; hooks:Tick()
        equal(fake.attempts, 1, "tried again after disconnecting")
        hooks:Register()
        for i = 1, 100 do fake.clock = 10 + i * 10; hooks:Tick() end
        equal(fake.attempts, 16)
    end)
end)

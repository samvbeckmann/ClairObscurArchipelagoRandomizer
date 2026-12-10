local PickupLooks = require("Game.PickupLooks")

---@class DebugCommands
local DebugCommands = {}

function DebugCommands:DebugFunction1()
    Save:SaveGame()
end

function DebugCommands:DebugFunction2()
    Archipelago:Sync()
end

---Ctrl+F3: show the next pickup look on the nearest pickup
function DebugCommands:DebugFunction3()
    PickupLooks:CycleNearest()
end

---Ctrl+F4: log every pickup look
function DebugCommands:DebugFunction4()
    PickupLooks:DumpTable()
end

function DebugCommands:ToggleConsole()
    ClientBP:ToggleConsole()
end

function DebugCommands:RegisterKeybinds()
    RegisterKeyBind(Key.F1, { ModifierKey.CONTROL }, function()
        ExecuteInGameThread(function()
            self:DebugFunction1()
        end)
    end)

    RegisterKeyBind(Key.F2, { ModifierKey.CONTROL }, function()
        ExecuteInGameThread(function()
            self:DebugFunction2()
        end)
    end)

    RegisterKeyBind(Key.F3, { ModifierKey.CONTROL }, function()
        ExecuteInGameThread(function()
            self:DebugFunction3()
        end)
    end)

    RegisterKeyBind(Key.F4, { ModifierKey.CONTROL }, function()
        ExecuteInGameThread(function()
            self:DebugFunction4()
        end)
    end)

    RegisterKeyBind(Key.F5, { ModifierKey.CONTROL }, function()
        ExecuteInGameThread(function()
            self:ToggleConsole()
        end)
    end)
end


return DebugCommands
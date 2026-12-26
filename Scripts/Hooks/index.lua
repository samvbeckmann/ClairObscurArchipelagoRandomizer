local HookManager    = require "Hooks.Core.HookManager"
local ChestHook      = require "Hooks.IndividualHooks.ChestHooks"
local BattleHooks    = require "Hooks.IndividualHooks.BattleHooks"
local SaveHooks      = require "Hooks.IndividualHooks.SaveHooks"
local QuestHooks     = require "Hooks.IndividualHooks.QuestHooks"
local LocationHooks  = require "Hooks.IndividualHooks.LocationHooks"
local CharacterHooks = require "Hooks.IndividualHooks.CharacterHooks"
local InventoryHooks = require "Hooks.IndividualHooks.InventoryHooks"
local UIHooks        = require "Hooks.IndividualHooks.UIHooks"
local CapacityHook   = require "Hooks.IndividualHooks.CapacityHook"
local OtherHooks     = require "Hooks.IndividualHooks.OtherHooks"
local ShopHooks      = require "Hooks.IndividualHooks.ShopHooks"
local CosmeticHooks  = require "Hooks.IndividualHooks.CosmeticHooks"


local Hooks = {}

local hookManager = nil

-- A hook fails when the game hasn't loaded its class yet, which connecting right at launch could run into
local RETRY_SECONDS = 2
local MAX_TRIES = 15
local retryAt = nil
local tries = 0

---@private
function Hooks:RegisterAll()
    ChestHook:Register(hookManager)
    BattleHooks:Register(hookManager)
    SaveHooks:Register(hookManager)
    QuestHooks:Register(hookManager)
    LocationHooks:Register(hookManager)
    CharacterHooks:Register(hookManager)
    InventoryHooks:Register(hookManager)
    LootCards:Register(hookManager)
    UIHooks:Register(hookManager)
    CapacityHook:Register(hookManager)

    if Options:IsEnabled("shopsanity") then
        ShopHooks:Register(hookManager)
    elseif Options:IsEnabled("cosmetic_shuffle") then
        CosmeticHooks:Register(hookManager)
    end
end

---Registers every hook, all or none: after a failure, Tick tries again
---@private
function Hooks:Try()
    tries = tries + 1
    retryAt = nil
    Logger:info("Registering hooks...")
    hookManager = HookManager:New({ logger = Logger })
    local ok, err = pcall(self.RegisterAll, self)
    if ok then
        Logger:info("Hooks registered successfully")
        return
    end

    hookManager:UnregisterAll()
    hookManager = nil
    if tries < MAX_TRIES then
        Logger:warn("Registering the hooks failed, trying again: " .. tostring(err))
        retryAt = os.clock() + RETRY_SECONDS
    else
        Logger:error("Registering the hooks failed: " .. tostring(err))
    end
end

function Hooks:Register()
    if hookManager then
        Logger:warn("Hooks already registered")
        return
    end
    tries = 0
    self:Try()
end

---Tries again after a failure. Call regularly while connected.
function Hooks:Tick()
    if retryAt ~= nil and os.clock() >= retryAt then self:Try() end
end


---Unregister all hooks
function Hooks:Unregister()
    retryAt = nil
    if not hookManager then return end

    hookManager:UnregisterAll()
    hookManager = nil

    Logger:info("All hooks unregistered")
end

return Hooks
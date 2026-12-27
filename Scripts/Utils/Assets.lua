---Finds game assets by path without searching every object.
---UE4SS's StaticFindObject checks every object of the game, like FindFirstOf: slow, and it can crash UE4SS while
---the world map streams areas in and out. The engine's asset registry looks an asset up by name instead, which is
---how UE4SS's own BPModLoaderMod finds this mod's Blueprints.
---Only assets already in memory are returned: GetAsset loads a missing one and waits for it, and doing that from a
---dialogue hook froze the game for good.
---@class Assets
local Assets = {}

---Objects that live for the whole session, by path
---@type table<string, UObject>
Assets.kept = {}

Assets.REGISTRY = "/Script/AssetRegistry.Default__AssetRegistryHelpers"
Assets.WIDGET_LIBRARY = "/Script/UMG.Default__WidgetBlueprintLibrary"

---Everything Library is asked for in play
Assets.LIBRARIES = {
    Assets.REGISTRY,
    Assets.WIDGET_LIBRARY,
    "/Script/Engine.Default__GameplayStatics",
    "/Game/jRPGTemplate/Blueprints/Basics/FL_jRPG_CustomFunctionLibrary.Default__FL_jRPG_CustomFunctionLibrary_C",
}

---@param object UObject|nil
local function valid(object)
    return object ~= nil and object:IsValid()
end

---A function library or other object that is never destroyed: searched for once, then kept
---@param path string
---@return UObject|nil
function Assets.Library(path)
    local object = Assets.kept[path]
    if valid(object) then return object end
    object = StaticFindObject(path)
    if not valid(object) then return nil end
    Assets.kept[path] = object
    return object
end

---Does the searches of Library up front, at the main menu where nothing streams
function Assets.Warm()
    for _, path in ipairs(Assets.LIBRARIES) do
        if Assets.Library(path) == nil then Logger:warn("Not found: " .. path) end
    end
end

---An asset by path ("/Game/Folder/Name.Name"), or nil when it isn't loaded
---@param path string
---@return UObject|nil
function Assets.Find(path)
    local package, name = path:match("^(.+)%.([^%.]+)$")
    local registry = Assets.Library(Assets.REGISTRY) ---@cast registry UAssetRegistryHelpers
    if package and registry then
        local ok, asset = pcall(function()
            local data = { PackageName = FName(package), AssetName = FName(name) }
            if not registry:IsAssetLoaded(data) then return nil end
            return registry:GetAsset(data)
        end)
        if ok then return valid(asset) and asset or nil end
        Logger:warnOnce("asset registry", "Asset registry lookup failed, searching instead: " .. tostring(asset))
    end
    local asset = StaticFindObject(path)
    return valid(asset) and asset or nil
end

return Assets

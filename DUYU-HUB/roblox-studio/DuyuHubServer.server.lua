-- DUYU HUB - Server-side configuration bridge
-- Install this Script in ServerScriptService.
-- Enable Game Settings > Security > Allow HTTP Requests.
-- This script reads public, enabled configuration rows from Supabase.
-- It does not load or execute remote Lua code.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Players = game:GetService("Players")

local Config = require(script.Parent:WaitForChild("DuyuHubConfig"))

local function ensureChild(parent, className, name)
    local child = parent:FindFirstChild(name)
    if child and child.ClassName ~= className then
        child:Destroy()
        child = nil
    end
    if not child then
        child = Instance.new(className)
        child.Name = name
        child.Parent = parent
    end
    return child
end

local remotes = ensureChild(ReplicatedStorage, "Folder", "DuyuHubRemotes")
local getConfigFunction = ensureChild(remotes, "RemoteFunction", "GetConfig")
local configUpdatedEvent = ensureChild(remotes, "RemoteEvent", "ConfigUpdated")
local featureToggleEvent = ensureChild(remotes, "RemoteEvent", "FeatureToggleRequested")
local featureRequestedBindable = ensureChild(ServerStorage, "BindableEvent", "DuyuHubFeatureRequested")

local snapshot = {
    settings = { hub_name = "DUYU HUB", version = "1.0.0", announcement = "Waiting for configuration..." },
    categories = {},
    features = {},
}

local lastSnapshotJson = ""
local lastToggleAt = {}

local function fetchTable(tableName, query)
    local baseUrl = string.gsub(Config.SUPABASE_URL or "", "/+$", "")
    local publishableKey = Config.SUPABASE_PUBLISHABLE_KEY or ""

    assert(string.match(baseUrl, "^https://") ~= nil, "Set SUPABASE_URL in DuyuHubConfig")
    assert(publishableKey ~= "" and not string.find(publishableKey, "YOUR_", 1, true),
        "Set SUPABASE_PUBLISHABLE_KEY in DuyuHubConfig")

    local response = HttpService:RequestAsync({
        Url = baseUrl .. "/rest/v1/" .. tableName .. "?" .. query,
        Method = "GET",
        Headers = {
            apikey = publishableKey,
            Authorization = "Bearer " .. publishableKey,
            Accept = "application/json",
        },
    })

    if not response.Success then
        error("Supabase request failed (" .. tostring(response.StatusCode) .. "): " .. tostring(response.Body))
    end

    return HttpService:JSONDecode(response.Body)
end

local function fetchSnapshot()
    local settingsRows = fetchTable("app_settings", "select=hub_name,version,announcement&id=eq.1&limit=1")
    local categories = fetchTable("categories", "select=id,name,description,icon,sort_order&order=sort_order.asc")
    local features = fetchTable("features", "select=id,name,description,config_key,enabled,category_id&enabled=eq.true&order=created_at.asc")

    return {
        settings = settingsRows[1] or { hub_name = "DUYU HUB", version = "1.0.0", announcement = "" },
        categories = categories or {},
        features = features or {},
    }
end

local function refreshConfiguration()
    local ok, newSnapshot = pcall(fetchSnapshot)
    if not ok then
        warn("[DUYU HUB] Config refresh failed: " .. tostring(newSnapshot))
        return
    end

    local encoded = HttpService:JSONEncode(newSnapshot)
    if encoded ~= lastSnapshotJson then
        snapshot = newSnapshot
        lastSnapshotJson = encoded
        configUpdatedEvent:FireAllClients(snapshot)
        print("[DUYU HUB] Configuration synchronized.")
    end
end

getConfigFunction.OnServerInvoke = function(_player)
    return snapshot
end

featureToggleEvent.OnServerEvent:Connect(function(player, configKey, enabled)
    if type(configKey) ~= "string" or type(enabled) ~= "boolean" then
        return
    end

    local now = os.clock()
    local previous = lastToggleAt[player.UserId] or 0
    if now - previous < 0.15 then
        return
    end
    lastToggleAt[player.UserId] = now

    local allowed = false
    for _, feature in ipairs(snapshot.features) do
        if feature.config_key == configKey and feature.enabled == true then
            allowed = true
            break
        end
    end

    if not allowed then
        return
    end

    -- Notify only your own game code. No remote Lua is executed.
    featureRequestedBindable:Fire(player, configKey, enabled)
end)

Players.PlayerRemoving:Connect(function(player)
    lastToggleAt[player.UserId] = nil
end)

refreshConfiguration()

local refreshInterval = math.max(10, tonumber(Config.REFRESH_INTERVAL_SECONDS) or 30)
task.spawn(function()
    while true do
        task.wait(refreshInterval)
        refreshConfiguration()
    end
end)

--[[
DUYU HUB - SINGLE SCRIPT INSTALLER v1.1
Use this one file in Roblox Studio Command Bar for an experience you own/manage.
It installs a server Script and a client LocalScript automatically.
It does NOT run in executors or inject into other Roblox experiences.
It never downloads or executes Lua code from a website; only JSON configuration is fetched.
]]

local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local StarterPlayer = game:GetService("StarterPlayer")
local StarterPlayerScripts = StarterPlayer:WaitForChild("StarterPlayerScripts")

-- EDIT THESE TWO VALUES BEFORE RUNNING.
local DUYU_CONFIG = {
    SUPABASE_URL = "https://xvfjqcasuxetquvtpilk.supabase.co",
    SUPABASE_PUBLISHABLE_KEY = "PASTE_YOUR_SUPABASE_PUBLISHABLE_KEY_HERE",
    REFRESH_INTERVAL_SECONDS = 30,
}

if RunService:IsRunning() then
    error("[DUYU HUB] Stop Play mode first, then run the installer from Studio Edit mode.")
end

if type(DUYU_CONFIG.SUPABASE_URL) ~= "string"
    or not string.match(DUYU_CONFIG.SUPABASE_URL, "^https://")
    or type(DUYU_CONFIG.SUPABASE_PUBLISHABLE_KEY) ~= "string"
    or DUYU_CONFIG.SUPABASE_PUBLISHABLE_KEY == ""
    or string.find(DUYU_CONFIG.SUPABASE_PUBLISHABLE_KEY, "PASTE_", 1, true) then
    error("[DUYU HUB] Enter your Supabase URL and Publishable/anon key in DUYU_CONFIG first.")
end

local function luaQuote(value)
    return string.format("%q", tostring(value))
end

local configBlock = "local Config = {\n"
    .. "    SUPABASE_URL = " .. luaQuote(DUYU_CONFIG.SUPABASE_URL) .. ",\n"
    .. "    SUPABASE_PUBLISHABLE_KEY = " .. luaQuote(DUYU_CONFIG.SUPABASE_PUBLISHABLE_KEY) .. ",\n"
    .. "    REFRESH_INTERVAL_SECONDS = " .. tostring(math.max(10, tonumber(DUYU_CONFIG.REFRESH_INTERVAL_SECONDS) or 30)) .. ",\n"
    .. "}";

local serverSourceTemplate = [==[-- DUYU HUB - Server-side configuration bridge
-- Install this Script in ServerScriptService.
-- Enable Game Settings > Security > Allow HTTP Requests.
-- This script reads public, enabled configuration rows from Supabase.
-- It does not load or execute remote Lua code.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Players = game:GetService("Players")

__DUYU_CONFIG__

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
]==];
local serverSource, replacements = string.gsub(serverSourceTemplate, "__DUYU_CONFIG__", function()
    return configBlock
end, 1)

if replacements ~= 1 then
    error("[DUYU HUB] Could not prepare server configuration. No scripts were installed.")
end

local clientSource = [==[-- DUYU HUB - Roblox Studio client UI
-- Install this LocalScript in StarterPlayer > StarterPlayerScripts.
-- UI and toggles are a safe front-end for your own Roblox experience.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local remotes = ReplicatedStorage:WaitForChild("DuyuHubRemotes")
local getConfigFunction = remotes:WaitForChild("GetConfig")
local configUpdatedEvent = remotes:WaitForChild("ConfigUpdated")
local featureToggleEvent = remotes:WaitForChild("FeatureToggleRequested")

local COLORS = {
    background = Color3.fromRGB(10, 10, 11),
    panel = Color3.fromRGB(17, 17, 19),
    panel2 = Color3.fromRGB(23, 23, 26),
    panel3 = Color3.fromRGB(31, 31, 35),
    stroke = Color3.fromRGB(48, 48, 53),
    text = Color3.fromRGB(244, 244, 246),
    muted = Color3.fromRGB(145, 145, 153),
    green = Color3.fromRGB(100, 220, 145),
}

local snapshot = {
    settings = { hub_name = "DUYU HUB", version = "1.0.0", announcement = "" },
    categories = {},
    features = {},
}

local selectedCategory = "all"
local enabledState = {}
local gui, main, categoryList, featureList, searchBox, statusLabel, titleLabel, brandLabel
local categoryLayout, featureLayout
local render

local function create(className, properties, parent)
    local object = Instance.new(className)
    for property, value in pairs(properties or {}) do
        object[property] = value
    end
    object.Parent = parent
    return object
end

local function round(parent, radius)
    create("UICorner", { CornerRadius = UDim.new(0, radius or 10) }, parent)
end

local function outline(parent, color)
    create("UIStroke", {
        Color = color or COLORS.stroke,
        Thickness = 1,
        Transparency = 0.15,
    }, parent)
end

local function textLabel(parent, text, size, color, font)
    return create("TextLabel", {
        BackgroundTransparency = 1,
        Text = text or "",
        TextColor3 = color or COLORS.text,
        TextSize = size or 13,
        Font = font or Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Center,
    }, parent)
end

local function clearDynamic(container)
    for _, child in ipairs(container:GetChildren()) do
        if child:IsA("TextButton") or child:IsA("Frame") or child:IsA("TextLabel") then
            child:Destroy()
        end
    end
end

local function currentCategoryName()
    if selectedCategory == "all" then
        return "All Features"
    end
    for _, category in ipairs(snapshot.categories) do
        if tostring(category.id) == tostring(selectedCategory) then
            return tostring(category.name or "Category")
        end
    end
    return "All Features"
end

local function makeCategoryButton(label, categoryId)
    local selected = tostring(selectedCategory) == tostring(categoryId)
    local button = create("TextButton", {
        Name = "Category_" .. tostring(categoryId),
        Size = UDim2.new(1, -8, 0, 36),
        BackgroundColor3 = selected and COLORS.panel3 or COLORS.panel,
        BorderSizePixel = 0,
        Text = "  " .. label,
        TextColor3 = selected and COLORS.text or COLORS.muted,
        TextSize = 12,
        Font = Enum.Font.GothamMedium,
        TextXAlignment = Enum.TextXAlignment.Left,
        AutoButtonColor = true,
    }, categoryList)
    round(button, 8)
    button.Activated:Connect(function()
        selectedCategory = categoryId
        if render then render() end
    end)
end

local function makeToggle(parent, feature)
    local key = tostring(feature.config_key or feature.id)
    local isEnabled = enabledState[key] == true

    local button = create("TextButton", {
        Name = "Toggle_" .. key,
        Size = UDim2.fromOffset(48, 25),
        BackgroundColor3 = isEnabled and COLORS.green or COLORS.panel3,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = true,
    }, parent)
    round(button, 14)

    local knob = create("Frame", {
        Size = UDim2.fromOffset(19, 19),
        Position = isEnabled and UDim2.new(1, -22, 0, 3) or UDim2.new(0, 3, 0, 3),
        BackgroundColor3 = Color3.fromRGB(250, 250, 250),
        BorderSizePixel = 0,
    }, button)
    round(knob, 12)

    button.Activated:Connect(function()
        local nextValue = not (enabledState[key] == true)
        enabledState[key] = nextValue
        button.BackgroundColor3 = nextValue and COLORS.green or COLORS.panel3
        knob:TweenPosition(
            nextValue and UDim2.new(1, -22, 0, 3) or UDim2.new(0, 3, 0, 3),
            Enum.EasingDirection.Out,
            Enum.EasingStyle.Quad,
            0.12,
            true
        )
        featureToggleEvent:FireServer(key, nextValue)
    end)
end

local function renderCategories()
    clearDynamic(categoryList)
    makeCategoryButton("All Features", "all")
    for _, category in ipairs(snapshot.categories or {}) do
        makeCategoryButton(tostring(category.icon or "•") .. "  " .. tostring(category.name or "Category"), category.id)
    end
    categoryList.CanvasSize = UDim2.new(0, 0, 0, categoryLayout.AbsoluteContentSize.Y + 8)
end

local function renderFeatures()
    clearDynamic(featureList)

    local query = string.lower(searchBox.Text or "")
    local shown = 0

    for _, feature in ipairs(snapshot.features or {}) do
        local belongs = selectedCategory == "all"
            or tostring(feature.category_id) == tostring(selectedCategory)
        local searchable = string.lower(tostring(feature.name or "") .. " " .. tostring(feature.description or ""))
        local matches = query == "" or string.find(searchable, query, 1, true) ~= nil

        if belongs and matches then
            shown += 1

            local row = create("Frame", {
                Name = "FeatureRow",
                Size = UDim2.new(1, -8, 0, 68),
                BackgroundColor3 = COLORS.panel2,
                BorderSizePixel = 0,
            }, featureList)
            round(row, 10)
            outline(row)

            local name = textLabel(row, tostring(feature.name or "Untitled"), 13, COLORS.text, Enum.Font.GothamSemibold)
            name.Position = UDim2.fromOffset(14, 9)
            name.Size = UDim2.new(1, -92, 0, 22)

            local description = textLabel(row, tostring(feature.description or "DUYU HUB setting"), 10, COLORS.muted)
            description.Position = UDim2.fromOffset(14, 34)
            description.Size = UDim2.new(1, -92, 0, 18)
            description.TextTruncate = Enum.TextTruncate.AtEnd

            local toggleHolder = create("Frame", {
                BackgroundTransparency = 1,
                Size = UDim2.fromOffset(50, 30),
                Position = UDim2.new(1, -64, 0.5, -15),
            }, row)
            makeToggle(toggleHolder, feature)
        end
    end

    if shown == 0 then
        local empty = textLabel(featureList, "No features found.", 12, COLORS.muted)
        empty.Size = UDim2.new(1, -10, 0, 48)
    end

    featureList.CanvasSize = UDim2.new(0, 0, 0, featureLayout.AbsoluteContentSize.Y + 10)
    titleLabel.Text = currentCategoryName()
end

render = function()
    renderCategories()
    renderFeatures()
end

local function applySnapshot(newSnapshot)
    if type(newSnapshot) ~= "table" then
        return
    end

    snapshot = newSnapshot
    snapshot.settings = snapshot.settings or {}
    snapshot.categories = snapshot.categories or {}
    snapshot.features = snapshot.features or {}

    local validKeys = {}
    for _, feature in ipairs(snapshot.features) do
        local key = tostring(feature.config_key or feature.id)
        validKeys[key] = true
        if enabledState[key] == nil then
            enabledState[key] = false
        end
    end

    for key in pairs(enabledState) do
        if not validKeys[key] then
            enabledState[key] = nil
        end
    end

    brandLabel.Text = string.upper(tostring(snapshot.settings.hub_name or "DUYU HUB"))
    statusLabel.Text = "SYNCED  •  v" .. tostring(snapshot.settings.version or "1.0.0")
    render()
end

local function buildInterface()
    gui = create("ScreenGui", {
        Name = "DuyuHubGui",
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    }, playerGui)

    local opener = create("TextButton", {
        Name = "DuyuHubOpen",
        Size = UDim2.fromOffset(44, 44),
        Position = UDim2.new(0, 18, 0.5, -22),
        BackgroundColor3 = COLORS.panel2,
        BorderSizePixel = 0,
        Text = "D",
        TextColor3 = COLORS.text,
        TextSize = 20,
        Font = Enum.Font.GothamBlack,
    }, gui)
    round(opener, 14)
    outline(opener, COLORS.stroke)

    main = create("Frame", {
        Name = "Main",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.new(0.92, 0, 0.78, 0),
        BackgroundColor3 = COLORS.background,
        BorderSizePixel = 0,
    }, gui)
    round(main, 14)
    outline(main, COLORS.stroke)
    create("UISizeConstraint", {
        MinSize = Vector2.new(320, 320),
        MaxSize = Vector2.new(900, 620),
    }, main)

    local topbar = create("Frame", {
        Size = UDim2.new(1, 0, 0, 58),
        BackgroundColor3 = COLORS.panel,
        BorderSizePixel = 0,
    }, main)
    round(topbar, 14)

    brandLabel = textLabel(topbar, "DUYU HUB", 16, COLORS.text, Enum.Font.GothamBlack)
    brandLabel.Position = UDim2.fromOffset(18, 5)
    brandLabel.Size = UDim2.fromOffset(180, 27)

    statusLabel = textLabel(topbar, "CONNECTING...", 9, COLORS.green, Enum.Font.GothamBold)
    statusLabel.Position = UDim2.fromOffset(19, 31)
    statusLabel.Size = UDim2.fromOffset(220, 17)

    local close = create("TextButton", {
        Size = UDim2.fromOffset(32, 32),
        Position = UDim2.new(1, -44, 0, 13),
        BackgroundColor3 = COLORS.panel3,
        BorderSizePixel = 0,
        Text = "×",
        TextColor3 = COLORS.text,
        TextSize = 20,
        Font = Enum.Font.Gotham,
    }, topbar)
    round(close, 8)

    local sidebar = create("Frame", {
        Position = UDim2.fromOffset(0, 58),
        Size = UDim2.new(0, 164, 1, -58),
        BackgroundColor3 = COLORS.panel,
        BorderSizePixel = 0,
    }, main)

    local categoryHeading = textLabel(sidebar, "CATEGORIES", 9, COLORS.muted, Enum.Font.GothamBold)
    categoryHeading.Position = UDim2.fromOffset(14, 13)
    categoryHeading.Size = UDim2.new(1, -24, 0, 20)

    categoryList = create("ScrollingFrame", {
        Position = UDim2.fromOffset(8, 39),
        Size = UDim2.new(1, -16, 1, -48),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = COLORS.stroke,
        CanvasSize = UDim2.new(0, 0, 0, 0),
    }, sidebar)
    categoryLayout = create("UIListLayout", {
        Padding = UDim.new(0, 6),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, categoryList)

    local content = create("Frame", {
        Position = UDim2.fromOffset(176, 70),
        Size = UDim2.new(1, -190, 1, -84),
        BackgroundTransparency = 1,
    }, main)

    titleLabel = textLabel(content, "All Features", 18, COLORS.text, Enum.Font.GothamBold)
    titleLabel.Position = UDim2.fromOffset(0, 0)
    titleLabel.Size = UDim2.new(1, 0, 0, 28)

    local subtitle = textLabel(content, "Manage your DUYU HUB options.", 10, COLORS.muted)
    subtitle.Position = UDim2.fromOffset(0, 28)
    subtitle.Size = UDim2.new(1, 0, 0, 18)

    searchBox = create("TextBox", {
        Position = UDim2.fromOffset(0, 55),
        Size = UDim2.new(1, 0, 0, 36),
        BackgroundColor3 = COLORS.panel2,
        BorderSizePixel = 0,
        PlaceholderText = "Search features...",
        PlaceholderColor3 = COLORS.muted,
        Text = "",
        TextColor3 = COLORS.text,
        TextSize = 11,
        Font = Enum.Font.Gotham,
        ClearTextOnFocus = false,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, content)
    round(searchBox, 8)
    outline(searchBox)

    featureList = create("ScrollingFrame", {
        Position = UDim2.fromOffset(0, 101),
        Size = UDim2.new(1, 0, 1, -105),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = COLORS.stroke,
        CanvasSize = UDim2.new(0, 0, 0, 0),
    }, content)
    featureLayout = create("UIListLayout", {
        Padding = UDim.new(0, 8),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, featureList)

    opener.Activated:Connect(function()
        main.Visible = not main.Visible
    end)
    close.Activated:Connect(function()
        main.Visible = false
    end)
    searchBox:GetPropertyChangedSignal("Text"):Connect(renderFeatures)
end

buildInterface()

configUpdatedEvent.OnClientEvent:Connect(function(newSnapshot)
    applySnapshot(newSnapshot)
end)

local ok, initialSnapshot = pcall(function()
    return getConfigFunction:InvokeServer()
end)

if ok then
    applySnapshot(initialSnapshot)
else
    statusLabel.Text = "CONFIG LOAD FAILED"
    warn("[DUYU HUB] Could not load config: " .. tostring(initialSnapshot))
end
]==];

local function installScript(parent, className, name, source)
    local existing = parent:FindFirstChild(name)
    if existing and existing.ClassName ~= className then
        existing:Destroy()
        existing = nil
    end

    local target = existing or Instance.new(className)
    target.Name = name
    target.Disabled = true
    target.Source = source
    target.Parent = parent
    target.Disabled = false
    return target
end

local ok, result = pcall(function()
    local server = installScript(
        ServerScriptService,
        "Script",
        "DuyuHubServer",
        serverSource
    )
    local client = installScript(
        StarterPlayerScripts,
        "LocalScript",
        "DuyuHubClient",
        clientSource
    )
    return { server = server, client = client }
end)

if not ok then
    error("[DUYU HUB] Installer failed: " .. tostring(result)
        .. "\nCheck that you ran this in Roblox Studio Command Bar, not inside a game Script.")
end

print("[DUYU HUB] Single Script installation completed.")
print("[DUYU HUB] Installed: ServerScriptService/DuyuHubServer")
print("[DUYU HUB] Installed: StarterPlayer/StarterPlayerScripts/DuyuHubClient")
print("[DUYU HUB] Next: enable Allow HTTP Requests, then press Play and inspect Output.")
print("[DUYU HUB] Re-running this installer updates the two installed scripts.")

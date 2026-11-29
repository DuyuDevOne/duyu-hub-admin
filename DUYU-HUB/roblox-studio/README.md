# DUYU HUB Roblox Studio integration

This folder contains a safe Roblox Studio UI and configuration bridge for experiences you own or manage. It does not inject into other experiences, bypass protections, execute remote code, or provide exploit features.

## Files

- DuyuHubConfig.lua: ModuleScript with Supabase Project URL and Publishable key.
- DuyuHubServer.server.lua: Script that reads public, enabled configuration rows from Supabase and exposes validated remotes.
- DuyuHubClient.client.lua: LocalScript that creates the DUYU HUB dark interface.

## Installation

1. Open your own experience in Roblox Studio.
2. In Game Settings > Security, enable Allow HTTP Requests.
3. Under ServerScriptService, create a ModuleScript named DuyuHubConfig.
4. Paste DuyuHubConfig.lua into that ModuleScript.
5. Copy the Project URL and Publishable/anon key from DUYU-HUB/config.js into the matching values in DuyuHubConfig. Use only the public Publishable/anon key. Never use a Secret/service_role key.
6. Under ServerScriptService, create a Script named DuyuHubServer and paste DuyuHubServer.server.lua into it.
7. Under StarterPlayer > StarterPlayerScripts, create a LocalScript and paste DuyuHubClient.client.lua into it.
8. Start a Studio test session.

## Configuration behavior

- The server reads app_settings, categories, and only features with enabled = true.
- It refreshes the public configuration every 30 seconds by default.
- Admin changes are sent to connected clients after the next refresh.
- The Roblox client toggle is a per-session request; it does not change the Admin-controlled enabled value in Supabase.
- The server validates requested config keys against currently enabled rows before notifying your own game code.

## Connecting your own game behavior

The server creates a server-only BindableEvent in ServerStorage named DuyuHubFeatureRequested. Your own server scripts may listen to it and implement only game-specific actions that are appropriate for your own experience.

Example listener (place in a separate Script in ServerScriptService):

local ServerStorage = game:GetService("ServerStorage")
local featureEvent = ServerStorage:WaitForChild("DuyuHubFeatureRequested")

featureEvent.Event:Connect(function(player, configKey, enabled)
    print(player.Name, configKey, enabled)
    -- Add your own validated behavior for your own Roblox experience here.
end)

Do not dynamically load or execute Lua source from a website. Keep gameplay logic in reviewed Roblox Studio scripts that you control.

## Troubleshooting

- HTTP 403/401: verify the Project URL and Publishable key; confirm Supabase features and categories SELECT policies allow public reads as configured by the DUYU HUB SQL schema.
- No categories/features: confirm the SQL schema and seed categories were run in Supabase.
- UI says CONFIG LOAD FAILED: check Studio Output for DUYU HUB errors and confirm Allow HTTP Requests is enabled.
- Admin changes appear late: default polling interval is 30 seconds. Change REFRESH_INTERVAL_SECONDS in the ModuleScript if needed (minimum enforced interval is 10 seconds).

## Security

A Publishable/anon key is not a password. Supabase Row Level Security must remain enabled. Do not put passwords, private tokens, service-role keys, or sensitive game settings in public configuration.

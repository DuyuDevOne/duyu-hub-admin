# DUYU HUB — Single Script Edition

## One file to install

Download/open **[DuyuHub_SingleScript_Installer.lua](./DuyuHub_SingleScript_Installer.lua)**. This is the only Lua file you need to copy and run manually.

### Important platform detail

Roblox separates server and client responsibilities:
- `HttpService:RequestAsync()` is available to experience servers, not LocalScripts.
- Interactive `GuiButton.Activated` events are client-side.

For that reason, a single runtime Script cannot securely perform both jobs. The installer is one self-contained Lua file that automatically creates/updates the required server Script and client LocalScript in your own Roblox experience. You do not need to create or paste those scripts separately.

This package is for Roblox experiences you own or are authorized to manage. It is not an executor script and does not inject into, bypass protections in, or modify other people's experiences.

## Install

1. Open your own experience in Roblox Studio.
2. Stop Play/Test mode and switch to Edit mode.
3. In the installer file, edit the `DUYU_CONFIG` block:
   - `SUPABASE_URL`: your project URL.
   - `SUPABASE_PUBLISHABLE_KEY`: your Supabase Publishable key (or legacy anon key).
   - Never use a Supabase Secret or `service_role` key.
4. Copy the entire installer file.
5. In Studio, open **View → Command Bar**.
6. Paste the installer into the Command Bar and run it.
7. The installer creates/updates:
   - `ServerScriptService/DuyuHubServer`
   - `StarterPlayer/StarterPlayerScripts/DuyuHubClient`
8. In **Experience Settings → Security**, enable **Allow HTTP Requests**.
9. Press Play and inspect View → Output for `[DUYU HUB] Configuration synchronized.`

The installer can be run again after you update it; it replaces the two generated scripts by name.

## Sync and behavior

- The server reads `app_settings`, `categories`, and enabled rows from `features`.
- It refreshes configuration every 30 seconds by default (minimum 10 seconds).
- Changes made in the Admin website appear in active game sessions after the next successful poll.
- The Roblox toggle is a per-player session request; it does not change the Admin-controlled `features.enabled` field.
- The server validates each requested `config_key` against the currently enabled feature list and sends a BindableEvent to your own server code.
- No Lua source code is downloaded or dynamically executed.

## Troubleshooting

- **401/403:** verify the project URL/key and Supabase public SELECT RLS policies.
- **CONFIG LOAD FAILED:** confirm Allow HTTP Requests is enabled and inspect Output for the HTTP status.
- **No categories/features:** confirm `supabase-schema.sql` was run and that the rows exist.
- **Changes appear late:** the default refresh period is 30 seconds.

## Security

Keep RLS enabled. A Publishable/anon key is intended for client-visible applications but is not a secret; database permissions must be enforced by RLS. Never put passwords, service-role keys, private tokens, or sensitive game settings into public configuration.

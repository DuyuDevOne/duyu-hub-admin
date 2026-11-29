# DUYU HUB — Admin Console v1.0

Dark dashboard for managing DUYU HUB configuration. The site is static and can be hosted on GitHub Pages; Supabase provides authentication, database storage, Row Level Security, and Realtime updates.

## Included
- Admin login through Supabase Auth
- Dashboard statistics
- Create, edit, delete categories
- Create, edit, delete and enable/disable feature configuration entries
- Hub name, version, description and announcement settings
- Supabase Realtime subscriptions
- GitHub Pages-ready relative asset paths

## Important scope
This project is a configuration/admin dashboard and safe integration foundation. It does not include executor injection, exploit code, anti-cheat bypasses, or gameplay automation. A Roblox client integration should only be used for experiences you own/control and should use supported Roblox development APIs.

## 1. Create Supabase project
1. Create a project at https://supabase.com.
2. Open **Project Settings → API** and copy the Project URL and anon/publishable key.
3. Open **SQL Editor**, paste `supabase-schema.sql`, and run it.
4. Open **Authentication → Users**, create your administrator account.
5. Copy that user's UID, then run the final `insert into public.profiles...` statement in the SQL file after replacing `YOUR_AUTH_USER_UUID`.
6. In Authentication settings, disable public sign-ups if you only want manually-created admin accounts.

## 2. Configure the website
Edit `config.js`:
```js
export const SUPABASE_URL = "https://YOUR_PROJECT.supabase.co";
export const SUPABASE_ANON_KEY = "YOUR_ANON_OR_PUBLISHABLE_KEY";
```
Use only the anon/publishable key. Never put the `service_role` key in browser code or GitHub.

## 3. Test locally
Because ES modules are used, serve the folder through a local static server (do not open `index.html` as a file URL).
For example, with Python installed:
```bash
python -m http.server 8000
```
Then open http://localhost:8000.

## 4. Publish with GitHub Pages
1. Create a GitHub repository, e.g. `duyu-hub-admin`.
2. Upload the contents of this folder to the repository root.
3. Open **Settings → Pages**.
4. Under **Build and deployment**, select **Deploy from a branch**.
5. Select branch `main`, folder `/ (root)`, then Save.
6. Wait for GitHub Pages to publish the site.

## 5. Realtime behavior
The admin dashboard subscribes to changes in `categories`, `features`, and `app_settings`. Changes made from another authorized admin session appear in the dashboard automatically. A Roblox-side client is not included in this safe starter; do not assume a static GitHub Pages site itself is a secure API.

## Security checklist
- Keep RLS enabled.
- Keep `service_role` secret.
- Grant `profiles.is_admin=true` only to trusted Auth users.
- Disable public signups if not needed.
- Do not store passwords, executor keys, private tokens, or secrets in feature `config`.
- Review policies before exposing any additional data.

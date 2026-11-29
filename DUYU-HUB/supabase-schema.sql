-- DUYU HUB database schema
-- Run in Supabase SQL Editor. Never expose the service_role key in the website.

create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  is_admin boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.categories (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  description text not null default '',
  icon text not null default '✦',
  sort_order integer not null default 0,
  created_at timestamptz not null default now()
);

create table if not exists public.features (
  id uuid primary key default gen_random_uuid(),
  category_id uuid references public.categories(id) on delete restrict,
  name text not null,
  description text not null default '',
  config_key text not null unique,
  enabled boolean not null default false,
  config jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.app_settings (
  id integer primary key check (id = 1),
  hub_name text not null default 'DUYU HUB',
  version text not null default '1.0.0',
  description text not null default '',
  announcement text not null default '',
  updated_at timestamptz not null default now()
);

insert into public.app_settings (id) values (1) on conflict (id) do nothing;

create or replace function public.touch_updated_at()
returns trigger language plpgsql as $$
begin new.updated_at = now(); return new; end;
$$;

drop trigger if exists features_touch_updated_at on public.features;
create trigger features_touch_updated_at before update on public.features
for each row execute function public.touch_updated_at();

drop trigger if exists settings_touch_updated_at on public.app_settings;
create trigger settings_touch_updated_at before update on public.app_settings
for each row execute function public.touch_updated_at();

create or replace function public.is_duyu_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.profiles
    where id = auth.uid() and is_admin = true
  );
$$;

alter table public.profiles enable row level security;
alter table public.categories enable row level security;
alter table public.features enable row level security;
alter table public.app_settings enable row level security;

drop policy if exists "Admins read profiles" on public.profiles;
create policy "Admins read profiles" on public.profiles
for select to authenticated using (public.is_duyu_admin());

drop policy if exists "Admins manage categories" on public.categories;
create policy "Admins manage categories" on public.categories
for all to authenticated using (public.is_duyu_admin()) with check (public.is_duyu_admin());

drop policy if exists "Public read categories" on public.categories;
create policy "Public read categories" on public.categories
for select to anon, authenticated using (true);

drop policy if exists "Admins manage features" on public.features;
create policy "Admins manage features" on public.features
for all to authenticated using (public.is_duyu_admin()) with check (public.is_duyu_admin());

drop policy if exists "Public read enabled features" on public.features;
create policy "Public read enabled features" on public.features
for select to anon, authenticated using (enabled = true);

drop policy if exists "Admins manage settings" on public.app_settings;
create policy "Admins manage settings" on public.app_settings
for all to authenticated using (public.is_duyu_admin()) with check (public.is_duyu_admin());

drop policy if exists "Public read settings" on public.app_settings;
create policy "Public read settings" on public.app_settings
for select to anon, authenticated using (true);

-- Enable Realtime for tables used by the dashboard.
do $$ begin
  alter publication supabase_realtime add table public.categories;
exception when duplicate_object then null; when others then
  if sqlerrm not like '%already member%' then raise; end if;
end $$;
do $$ begin
  alter publication supabase_realtime add table public.features;
exception when duplicate_object then null; when others then
  if sqlerrm not like '%already member%' then raise; end if;
end $$;
do $$ begin
  alter publication supabase_realtime add table public.app_settings;
exception when duplicate_object then null; when others then
  if sqlerrm not like '%already member%' then raise; end if;
end $$;

-- Seed some starter categories (safe configuration groups, not cheat implementations).
insert into public.categories(name,description,icon,sort_order) values
('Main','Cấu hình chung của Hub','⌂',1),
('Farm','Nhóm cấu hình Farm','✦',2),
('Player','Cài đặt nhân vật','♙',3),
('Teleport','Điểm đến do game của bạn định nghĩa','⌖',4),
('Misc','Các tùy chọn khác','◈',5)
on conflict (name) do nothing;

-- After creating your admin account in Supabase Authentication, run this:
-- Replace the UUID with the user's Auth UID:
-- insert into public.profiles(id,is_admin) values ('YOUR_AUTH_USER_UUID', true)
-- on conflict (id) do update set is_admin = true;

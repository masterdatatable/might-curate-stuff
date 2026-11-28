-- might curate stuff idk: database setup
-- Run this once in Supabase: Dashboard -> SQL Editor -> New query -> paste -> Run.
-- Safe to run again: it only creates things that don't exist yet and replaces policies.

-- ---------- People ----------
-- One row per signed-in person, filled in automatically from their Google account.
-- The very first person to sign in becomes the owner (can delete anything).
create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  name text not null default 'Someone',
  avatar_url text,
  is_owner boolean not null default false,
  created_at timestamptz not null default now()
);

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer set search_path = public
as $$
begin
  insert into public.profiles (id, name, avatar_url, is_owner)
  values (
    new.id,
    coalesce(new.raw_user_meta_data ->> 'full_name', new.raw_user_meta_data ->> 'name', split_part(new.email, '@', 1), 'Someone'),
    new.raw_user_meta_data ->> 'avatar_url',
    not exists (select 1 from public.profiles)
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

create or replace function public.is_owner()
returns boolean
language sql stable
security definer set search_path = public
as $$
  select coalesce((select is_owner from public.profiles where id = auth.uid()), false);
$$;

-- ---------- Picks ----------
create table if not exists public.picks (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  title text not null check (char_length(title) between 1 and 120),
  url text not null check (url ~* '^https://' and char_length(url) <= 2000),
  category text not null check (category in ('movie','tv','book','article','music','podcast','video','place','food','product','app','other')),
  why text not null check (char_length(why) between 1 and 600),
  rating smallint check (rating between 1 and 5),
  details jsonb not null default '{}'::jsonb,
  ai_fields text[] not null default '{}'
);
create index if not exists picks_created_at_idx on public.picks (created_at desc);

-- ---------- Reactions (like / tried) ----------
create table if not exists public.reactions (
  pick_id uuid not null references public.picks (id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  kind text not null check (kind in ('like', 'tried')),
  created_at timestamptz not null default now(),
  primary key (pick_id, user_id, kind)
);

-- ---------- Comments ----------
create table if not exists public.comments (
  id uuid primary key default gen_random_uuid(),
  pick_id uuid not null references public.picks (id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  text text not null check (char_length(text) between 1 and 500),
  created_at timestamptz not null default now()
);

-- ---------- Security rules ----------
alter table public.profiles enable row level security;
alter table public.picks enable row level security;
alter table public.reactions enable row level security;
alter table public.comments enable row level security;

-- Anyone with the link can browse.
drop policy if exists "read profiles" on public.profiles;
create policy "read profiles" on public.profiles for select using (true);
drop policy if exists "read picks" on public.picks;
create policy "read picks" on public.picks for select using (true);
drop policy if exists "read reactions" on public.reactions;
create policy "read reactions" on public.reactions for select using (true);
drop policy if exists "read comments" on public.comments;
create policy "read comments" on public.comments for select using (true);

-- Signed-in people add their own things only.
drop policy if exists "add own pick" on public.picks;
create policy "add own pick" on public.picks for insert to authenticated with check (user_id = auth.uid());
drop policy if exists "add own reaction" on public.reactions;
create policy "add own reaction" on public.reactions for insert to authenticated with check (user_id = auth.uid());
drop policy if exists "add own comment" on public.comments;
create policy "add own comment" on public.comments for insert to authenticated with check (user_id = auth.uid());

-- Edit only your own pick.
drop policy if exists "edit own pick" on public.picks;
create policy "edit own pick" on public.picks for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Delete your own things; the owner can delete any pick or comment.
drop policy if exists "delete pick" on public.picks;
create policy "delete pick" on public.picks for delete to authenticated using (user_id = auth.uid() or public.is_owner());
drop policy if exists "remove own reaction" on public.reactions;
create policy "remove own reaction" on public.reactions for delete to authenticated using (user_id = auth.uid());
drop policy if exists "delete comment" on public.comments;
create policy "delete comment" on public.comments for delete to authenticated using (user_id = auth.uid() or public.is_owner());

-- Keep updated_at fresh.
create or replace function public.touch_updated_at()
returns trigger language plpgsql as $$
begin new.updated_at = now(); return new; end;
$$;
drop trigger if exists picks_touch on public.picks;
create trigger picks_touch before update on public.picks
  for each row execute function public.touch_updated_at();

-- ---------- Display names (also in 002_profile_names.sql) ----------
-- People can change only the name on their own profile, never is_owner.
alter table public.profiles drop constraint if exists profiles_name_len;
alter table public.profiles add constraint profiles_name_len check (char_length(btrim(name)) between 1 and 40) not valid;
revoke update on public.profiles from anon, authenticated;
grant update (name) on public.profiles to authenticated;
drop policy if exists "edit own profile" on public.profiles;
create policy "edit own profile" on public.profiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

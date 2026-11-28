-- might curate stuff idk: saves, notifications, replies, collections, member approval and more.
-- Run once in Supabase: Dashboard -> SQL Editor -> New query -> paste -> Run.
-- Safe to run again.

-- ============ Site settings (owner tools) ============
create table if not exists public.site_settings (
  id int primary key default 1 check (id = 1),
  require_approval boolean not null default false
);
-- Member approval is off: anyone who signs in can post. (Set require_approval = true here to switch it on.)
insert into public.site_settings (id, require_approval) values (1, false) on conflict (id) do nothing;
alter table public.site_settings enable row level security;
drop policy if exists "read settings" on public.site_settings;
create policy "read settings" on public.site_settings for select using (true);
drop policy if exists "owner edits settings" on public.site_settings;
create policy "owner edits settings" on public.site_settings for update to authenticated
  using (public.is_owner()) with check (public.is_owner());

-- ============ Member approval ============
-- Everyone who has already joined is approved the first time this runs.
do $$
begin
  if not exists (select 1 from information_schema.columns
                 where table_schema = 'public' and table_name = 'profiles' and column_name = 'approved') then
    alter table public.profiles add column approved boolean not null default false;
    update public.profiles set approved = true;
  end if;
end $$;

create or replace function public.is_member()
returns boolean language sql stable security definer set search_path = public as $$
  select auth.uid() is not null and (
    coalesce((select approved or is_owner from public.profiles where id = auth.uid()), false)
    or not coalesce((select require_approval from public.site_settings where id = 1), false)
  );
$$;

-- Only the owner can approve people; nobody can make themselves owner from the site.
grant update (name, approved) on public.profiles to authenticated;
drop policy if exists "owner manages members" on public.profiles;
create policy "owner manages members" on public.profiles for update to authenticated
  using (public.is_owner()) with check (public.is_owner());

create or replace function public.guard_profile_update()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null then
    if new.approved is distinct from old.approved and not public.is_owner() then
      raise exception 'Only the owner can approve members';
    end if;
    if new.is_owner is distinct from old.is_owner then
      raise exception 'The owner flag can only be changed in the SQL editor';
    end if;
    if new.id <> auth.uid() and new.name is distinct from old.name then
      raise exception 'You can only change your own name';
    end if;
  end if;
  return new;
end;
$$;
drop trigger if exists profiles_guard on public.profiles;
create trigger profiles_guard before update on public.profiles
  for each row execute function public.guard_profile_update();

-- ============ Posts: a question to think about, and hiding ============
alter table public.picks add column if not exists question text;
alter table public.picks drop constraint if exists picks_question_len;
alter table public.picks add constraint picks_question_len check (question is null or char_length(question) <= 300);
alter table public.picks add column if not exists hidden boolean not null default false;

drop policy if exists "read picks" on public.picks;
create policy "read picks" on public.picks for select
  using (not hidden or user_id = auth.uid() or public.is_owner());
drop policy if exists "add own pick" on public.picks;
create policy "add own pick" on public.picks for insert to authenticated
  with check (user_id = auth.uid() and public.is_member());
drop policy if exists "owner moderates picks" on public.picks;
create policy "owner moderates picks" on public.picks for update to authenticated
  using (public.is_owner()) with check (public.is_owner());

-- ============ Reactions (♥ like, ✅ tried): members only ============
drop policy if exists "add own reaction" on public.reactions;
create policy "add own reaction" on public.reactions for insert to authenticated
  with check (user_id = auth.uid() and public.is_member());

-- ============ Comments: replies, editing, members only ============
alter table public.comments add column if not exists parent_id uuid references public.comments (id) on delete cascade;
alter table public.comments add column if not exists edited_at timestamptz;
drop policy if exists "add own comment" on public.comments;
create policy "add own comment" on public.comments for insert to authenticated
  with check (user_id = auth.uid() and public.is_member());
revoke update on public.comments from anon, authenticated;
grant update (text, edited_at) on public.comments to authenticated;
drop policy if exists "edit own comment" on public.comments;
create policy "edit own comment" on public.comments for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- ============ Saved for later (private to each person) ============
create table if not exists public.saves (
  user_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  pick_id uuid not null references public.picks (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, pick_id)
);
alter table public.saves enable row level security;
drop policy if exists "read own saves" on public.saves;
create policy "read own saves" on public.saves for select to authenticated using (user_id = auth.uid());
drop policy if exists "add own save" on public.saves;
create policy "add own save" on public.saves for insert to authenticated with check (user_id = auth.uid());
drop policy if exists "remove own save" on public.saves;
create policy "remove own save" on public.saves for delete to authenticated using (user_id = auth.uid());

-- ============ Collections ============
create table if not exists public.collections (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  name text not null check (char_length(btrim(name)) between 1 and 60),
  description text check (description is null or char_length(description) <= 300),
  created_at timestamptz not null default now()
);
create table if not exists public.collection_items (
  collection_id uuid not null references public.collections (id) on delete cascade,
  pick_id uuid not null references public.picks (id) on delete cascade,
  added_at timestamptz not null default now(),
  primary key (collection_id, pick_id)
);
alter table public.collections enable row level security;
alter table public.collection_items enable row level security;
drop policy if exists "read collections" on public.collections;
create policy "read collections" on public.collections for select using (true);
drop policy if exists "add own collection" on public.collections;
create policy "add own collection" on public.collections for insert to authenticated
  with check (owner_id = auth.uid() and public.is_member());
drop policy if exists "edit own collection" on public.collections;
create policy "edit own collection" on public.collections for update to authenticated
  using (owner_id = auth.uid()) with check (owner_id = auth.uid());
drop policy if exists "delete collection" on public.collections;
create policy "delete collection" on public.collections for delete to authenticated
  using (owner_id = auth.uid() or public.is_owner());
drop policy if exists "read collection items" on public.collection_items;
create policy "read collection items" on public.collection_items for select using (true);
drop policy if exists "add to own collection" on public.collection_items;
create policy "add to own collection" on public.collection_items for insert to authenticated
  with check (exists (select 1 from public.collections c where c.id = collection_id and c.owner_id = auth.uid()));
drop policy if exists "remove from collection" on public.collection_items;
create policy "remove from collection" on public.collection_items for delete to authenticated
  using (public.is_owner() or exists (select 1 from public.collections c where c.id = collection_id and c.owner_id = auth.uid()));

-- ============ Notifications (the 🔔) ============
create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  actor_id uuid references public.profiles (id) on delete cascade,
  kind text not null check (kind in ('comment', 'reply', 'mention', 'like', 'tried', 'join', 'approved')),
  pick_id uuid references public.picks (id) on delete cascade,
  comment_id uuid references public.comments (id) on delete cascade,
  created_at timestamptz not null default now(),
  read_at timestamptz
);
create index if not exists notifications_user_idx on public.notifications (user_id, created_at desc);
alter table public.notifications enable row level security;
drop policy if exists "read own notifications" on public.notifications;
create policy "read own notifications" on public.notifications for select to authenticated using (user_id = auth.uid());
drop policy if exists "mark own notifications" on public.notifications;
create policy "mark own notifications" on public.notifications for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
drop policy if exists "clear own notifications" on public.notifications;
create policy "clear own notifications" on public.notifications for delete to authenticated using (user_id = auth.uid());
revoke insert, update on public.notifications from anon, authenticated;
grant update (read_at) on public.notifications to authenticated;
-- Notifications are only ever created by the triggers below.

create or replace function public.notify_comment()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  post_author uuid;
  parent_author uuid;
begin
  select user_id into post_author from public.picks where id = new.pick_id;
  if new.parent_id is not null then
    select user_id into parent_author from public.comments where id = new.parent_id;
  end if;
  if post_author is not null and post_author <> new.user_id then
    insert into public.notifications (user_id, actor_id, kind, pick_id, comment_id)
    values (post_author, new.user_id, 'comment', new.pick_id, new.id);
  end if;
  if parent_author is not null and parent_author <> new.user_id and parent_author is distinct from post_author then
    insert into public.notifications (user_id, actor_id, kind, pick_id, comment_id)
    values (parent_author, new.user_id, 'reply', new.pick_id, new.id);
  end if;
  -- @mentions: "@" followed by someone's display name.
  insert into public.notifications (user_id, actor_id, kind, pick_id, comment_id)
  select p.id, new.user_id, 'mention', new.pick_id, new.id
  from public.profiles p
  where p.id <> new.user_id
    and p.id is distinct from post_author
    and p.id is distinct from parent_author
    and position('@' || lower(p.name) in lower(new.text)) > 0;
  return new;
end;
$$;
drop trigger if exists comments_notify on public.comments;
create trigger comments_notify after insert on public.comments
  for each row execute function public.notify_comment();

create or replace function public.notify_reaction()
returns trigger language plpgsql security definer set search_path = public as $$
declare post_author uuid;
begin
  select user_id into post_author from public.picks where id = new.pick_id;
  if post_author is not null and post_author <> new.user_id then
    delete from public.notifications
      where user_id = post_author and actor_id = new.user_id and pick_id = new.pick_id and kind = new.kind;
    insert into public.notifications (user_id, actor_id, kind, pick_id)
    values (post_author, new.user_id, new.kind, new.pick_id);
  end if;
  return new;
end;
$$;
drop trigger if exists reactions_notify on public.reactions;
create trigger reactions_notify after insert on public.reactions
  for each row execute function public.notify_reaction();

create or replace function public.notify_approved()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.approved and not old.approved then
    insert into public.notifications (user_id, actor_id, kind) values (new.id, auth.uid(), 'approved');
  end if;
  return new;
end;
$$;
drop trigger if exists profiles_notify_approved on public.profiles;
create trigger profiles_notify_approved after update on public.profiles
  for each row execute function public.notify_approved();

-- New sign-ups: the first person is the owner; the owner gets a notification when someone joins.
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  first_user boolean := not exists (select 1 from public.profiles);
  open_door boolean := not coalesce((select require_approval from public.site_settings where id = 1), false);
begin
  insert into public.profiles (id, name, avatar_url, is_owner, approved)
  values (
    new.id,
    coalesce(new.raw_user_meta_data ->> 'full_name', new.raw_user_meta_data ->> 'name', split_part(new.email, '@', 1), 'Someone'),
    new.raw_user_meta_data ->> 'avatar_url',
    first_user,
    first_user or open_door
  )
  on conflict (id) do nothing;
  if not first_user then
    insert into public.notifications (user_id, actor_id, kind)
    select id, new.id, 'join' from public.profiles where is_owner;
  end if;
  return new;
end;
$$;

-- ============ Delete my account ============
create or replace function public.delete_my_account()
returns void language plpgsql security definer set search_path = public, auth as $$
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  if public.is_owner() then raise exception 'The owner account can''t be deleted from the site'; end if;
  delete from auth.users where id = auth.uid();
end;
$$;
revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;

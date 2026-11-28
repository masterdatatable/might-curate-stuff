-- might curate stuff idk: let people change their own display name.
-- Run once in Supabase: Dashboard -> SQL Editor -> New query -> paste -> Run.
-- People can update ONLY the name column of ONLY their own profile (never is_owner).

alter table public.profiles drop constraint if exists profiles_name_len;
alter table public.profiles add constraint profiles_name_len check (char_length(btrim(name)) between 1 and 40) not valid;

revoke update on public.profiles from anon, authenticated;
grant update (name) on public.profiles to authenticated;

drop policy if exists "edit own profile" on public.profiles;
create policy "edit own profile" on public.profiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

-- might curate stuff idk: movies and TV shows can be shared without a link.
-- Run once in Supabase: Dashboard -> SQL Editor -> New query -> paste -> Run. Safe to run again.

alter table public.picks alter column url drop not null;

-- The old rule ("url must start with https://") came from schema.sql and was named automatically.
alter table public.picks drop constraint if exists picks_url_check;
alter table public.picks drop constraint if exists picks_url_https;
alter table public.picks add constraint picks_url_https
  check (url is null or (url ~* '^https://' and char_length(url) <= 2000));

-- Every other category still needs a link.
alter table public.picks drop constraint if exists picks_url_required;
alter table public.picks add constraint picks_url_required
  check (url is not null or category in ('movie', 'tv'));

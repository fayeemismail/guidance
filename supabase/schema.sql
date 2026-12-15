-- Run this in the Supabase SQL Editor for the Tamam project.
-- Auth credentials remain in Supabase Auth; this table contains only profile data.
create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  display_name text check (char_length(display_name) <= 80),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.profiles enable row level security;

-- New Supabase projects do not give the app access to tables by default. The
-- policies below still limit each person to their own rows.
grant select, insert, update on public.profiles to authenticated;

drop policy if exists "Users can read their own profile" on public.profiles;
create policy "Users can read their own profile"
  on public.profiles for select to authenticated
  using ((select auth.uid()) = id);

drop policy if exists "Users can create their own profile" on public.profiles;
create policy "Users can create their own profile"
  on public.profiles for insert to authenticated
  with check ((select auth.uid()) = id);

drop policy if exists "Users can update their own profile" on public.profiles;
create policy "Users can update their own profile"
  on public.profiles for update to authenticated
  using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);

-- Create a profile row for each newly registered account. The app also stores
-- display_name in Auth user metadata so the greeting can work without a query.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer set search_path = ''
as $$
begin
  insert into public.profiles (id, display_name)
  values (new.id, nullif(new.raw_user_meta_data ->> 'display_name', ''))
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_user();

-- Prayer history is account-scoped. Unchecking a prayer is stored as a row
-- with is_completed=false so offline unchecks can sync as tombstones.
create table if not exists public.prayer_checkins (
  user_id uuid not null references auth.users (id) on delete cascade,
  local_date date not null,
  prayer_key text not null check (prayer_key in ('fajr', 'dhuhr', 'asr', 'maghrib', 'isha')),
  is_completed boolean not null,
  updated_at_utc timestamptz not null,
  primary key (user_id, local_date, prayer_key)
);

alter table public.prayer_checkins enable row level security;

grant select, insert, update on public.prayer_checkins to authenticated;

drop policy if exists "Users can read their own prayer history" on public.prayer_checkins;
create policy "Users can read their own prayer history"
  on public.prayer_checkins for select to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "Users can insert their own prayer history" on public.prayer_checkins;
create policy "Users can insert their own prayer history"
  on public.prayer_checkins for insert to authenticated
  with check ((select auth.uid()) = user_id);

drop policy if exists "Users can update their own prayer history" on public.prayer_checkins;
create policy "Users can update their own prayer history"
  on public.prayer_checkins for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

-- Lets a signed-in user delete their own account from the app. Profile and
-- prayer history rows are removed by their "on delete cascade" references.
create or replace function public.delete_own_account()
returns void
language sql
security definer set search_path = ''
as $$
  delete from auth.users where id = (select auth.uid());
$$;

revoke execute on function public.delete_own_account() from public, anon;
grant execute on function public.delete_own_account() to authenticated;

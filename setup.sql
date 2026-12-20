-- REESE CONSULTING LLC: database setup, step 1
-- Paste ALL of this into Supabase > SQL Editor > New query, then click Run.
-- Safe to run once. It creates people (profiles) and cars, with privacy rules.

-- 1) TABLES ---------------------------------------------------------------
create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text,
  name text,
  phone text,
  role text not null default 'host' check (role in ('host','admin')),
  created_at timestamptz not null default now()
);

create table public.cars (
  id uuid primary key default gen_random_uuid(),
  host_id uuid not null references public.profiles(id) on delete cascade,
  name text not null,
  plate text,
  size text not null default 'Sedan' check (size in ('Sedan','SUV')),
  addr text,
  spot text,
  lockbox text,
  gps text,
  instructions text,
  eyes text not null default 'off' check (eyes in ('off','once','every')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- 2) PRIVACY SWITCH (Row Level Security) -----------------------------------
alter table public.profiles enable row level security;
alter table public.cars enable row level security;

-- 3) HELPER: is the person signed in an admin (Chance)? -------------------
create function public.is_admin() returns boolean
language sql security definer stable set search_path = public as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'admin')
$$;

-- 4) When someone signs up, automatically create their profile ------------
create function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, email, name)
  values (new.id, new.email, coalesce(new.raw_user_meta_data->>'name', ''));
  return new;
end $$;
revoke execute on function public.handle_new_user() from public, anon, authenticated;

create trigger on_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_user();

-- 5) WHAT SIGNED-IN PEOPLE ARE ALLOWED TO DO -------------------------------
grant select on public.profiles to authenticated;
grant update (name, phone) on public.profiles to authenticated;   -- they can NOT change their own role
grant select, insert, update, delete on public.cars to authenticated;

create policy "see own profile" on public.profiles
  for select to authenticated using (id = auth.uid());
create policy "admin sees all profiles" on public.profiles
  for select to authenticated using (public.is_admin());
create policy "edit own profile" on public.profiles
  for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

create policy "host sees own cars" on public.cars
  for select to authenticated using (host_id = auth.uid());
create policy "host adds own cars" on public.cars
  for insert to authenticated with check (host_id = auth.uid());
create policy "host edits own cars" on public.cars
  for update to authenticated using (host_id = auth.uid()) with check (host_id = auth.uid());
create policy "host removes own cars" on public.cars
  for delete to authenticated using (host_id = auth.uid());

create policy "admin sees all cars" on public.cars
  for select to authenticated using (public.is_admin());
create policy "admin edits all cars" on public.cars
  for update to authenticated using (public.is_admin()) with check (true);

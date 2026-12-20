-- REESE CONSULTING LLC: database setup, step 2 (bookings, schedule settings, email sync)
-- Paste ALL of this into Supabase > SQL Editor > New query, then click Run. Run it once.

-- 1) Cars get a "location key" so the schedule knows when two cars are in the same lot
--    without ever showing one host another host's address.
alter table public.cars
  add column loc text generated always as (md5(lower(trim(coalesce(addr,''))))) stored;

-- 2) Chance's schedule settings (one row) ------------------------------------
create table public.settings (
  id int primary key default 1 check (id = 1),
  start_min int not null default 480,      -- 8:00 AM, in minutes after midnight
  end_min int not null default 1080,       -- 6:00 PM
  sedan_min int not null default 45,
  suv_min int not null default 60,
  buffer_min int not null default 15,
  drive_min int not null default 15,       -- estimate between two different locations
  open_dows int[] not null default '{1,2,3,4,5}'   -- 0=Sun ... 6=Sat
);
insert into public.settings (id) values (1);

create table public.blackouts (
  day date primary key,
  reason text
);

-- 3) Bookings ------------------------------------------------------------------
create table public.bookings (
  id uuid primary key default gen_random_uuid(),
  car_id uuid not null references public.cars(id) on delete cascade,
  host_id uuid not null references public.profiles(id) on delete cascade,
  day date not null,
  earliest int not null check (earliest between 0 and 1440),   -- car is ready / back at
  deadline int not null,                                        -- guest picks it up at
  mins int not null default 45,                                 -- work minutes, set by the server
  loc text,
  status text not null default 'scheduled' check (status in ('scheduled','done','cancelled')),
  notes text,
  created_at timestamptz not null default now(),
  check (deadline > earliest)
);
create index bookings_day_idx on public.bookings (day, status);

alter table public.settings enable row level security;
alter table public.blackouts enable row level security;
alter table public.bookings enable row level security;

-- 4) The server fills in host, location and work minutes (hosts can't fake them) --
create function public.booking_prep() returns trigger
language plpgsql security definer set search_path = public as $$
declare c record; s record;
begin
  select * into c from public.cars where id = new.car_id;
  select * into s from public.settings where id = 1;
  new.host_id := c.host_id;
  new.loc := c.loc;
  new.mins := (case when c.size = 'SUV' then s.suv_min else s.sedan_min end)
              + (case when c.eyes <> 'off' then 5 else 0 end);
  return new;
end $$;
revoke execute on function public.booking_prep() from public, anon, authenticated;

create trigger booking_prep_trg
before insert or update of day, earliest, deadline on public.bookings
for each row execute function public.booking_prep();

-- 5) A privacy-safe view of a day, so the booking form can check what fits.
--    It shows only anonymous numbers, never names or addresses.
create function public.day_slots(d date)
returns table (id uuid, loc text, mins int, earliest int, deadline int)
language sql security definer stable set search_path = public as $$
  select id, loc, mins, earliest, deadline from public.bookings
  where day = d and status = 'scheduled'
$$;
revoke execute on function public.day_slots(date) from public, anon;
grant execute on function public.day_slots(date) to authenticated;

-- 6) Who can do what ---------------------------------------------------------------
grant select on public.settings, public.blackouts to authenticated;
grant update on public.settings to authenticated;
grant insert, delete on public.blackouts to authenticated;
grant select on public.bookings to authenticated;
grant insert (car_id, day, earliest, deadline, notes) on public.bookings to authenticated;
grant update (day, earliest, deadline, status, notes) on public.bookings to authenticated;

create policy "everyone signed in reads settings" on public.settings for select to authenticated using (true);
create policy "admin edits settings" on public.settings for update to authenticated using (public.is_admin()) with check (public.is_admin());

create policy "everyone signed in reads blackouts" on public.blackouts for select to authenticated using (true);
create policy "admin adds blackouts" on public.blackouts for insert to authenticated with check (public.is_admin());
create policy "admin removes blackouts" on public.blackouts for delete to authenticated using (public.is_admin());

create policy "host sees own bookings" on public.bookings for select to authenticated using (host_id = auth.uid());
create policy "host books own cars" on public.bookings for insert to authenticated with check (host_id = auth.uid());
create policy "host changes own bookings" on public.bookings for update to authenticated
  using (host_id = auth.uid() and status = 'scheduled')
  with check (host_id = auth.uid() and status in ('scheduled','cancelled'));
create policy "admin sees all bookings" on public.bookings for select to authenticated using (public.is_admin());
create policy "admin changes all bookings" on public.bookings for update to authenticated using (public.is_admin()) with check (true);

-- 7) Keep the email on the profile in sync when someone confirms a new email -------
create function public.sync_email() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update public.profiles set email = new.email where id = new.id;
  return new;
end $$;
revoke execute on function public.sync_email() from public, anon, authenticated;

create trigger on_auth_user_email_change
after update of email on auth.users
for each row when (old.email is distinct from new.email)
execute function public.sync_email();

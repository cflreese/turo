-- REESE CONSULTING LLC: database setup, step 3 (turns: timer, report, learned times)

-- 1) Learned times (from Chance's real turns) --------------------------------------
alter table public.settings
  add column sedan_learned int,
  add column suv_learned int,
  add column sedan_learned_n int not null default 0,
  add column suv_learned_n int not null default 0,
  add column use_learned boolean not null default true;

-- One place that works out how many work-minutes a car needs
create function public.compute_mins(p_car uuid) returns int
language sql security definer stable set search_path = public as $$
  select (case when c.size = 'SUV'
            then (case when s.use_learned and s.suv_learned is not null then s.suv_learned else s.suv_min end)
            else (case when s.use_learned and s.sedan_learned is not null then s.sedan_learned else s.sedan_min end) end)
         + (case when c.eyes <> 'off' then 5 else 0 end)
  from public.cars c, public.settings s where c.id = p_car and s.id = 1
$$;
revoke execute on function public.compute_mins(uuid) from public, anon, authenticated;

create or replace function public.booking_prep() returns trigger
language plpgsql security definer set search_path = public as $$
declare c record;
begin
  select * into c from public.cars where id = new.car_id;
  new.host_id := c.host_id;
  new.loc := c.loc;
  new.mins := public.compute_mins(new.car_id);
  return new;
end $$;

create function public.recalc_scheduled() returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'admin only'; end if;
  update public.bookings set mins = public.compute_mins(car_id)
  where status = 'scheduled' and day >= current_date;
end $$;
revoke execute on function public.recalc_scheduled() from public, anon;
grant execute on function public.recalc_scheduled() to authenticated;

grant update (sedan_learned, suv_learned, sedan_learned_n, suv_learned_n, use_learned) on public.settings to authenticated;

-- 2) Bookings can now be "working" ---------------------------------------------------
alter table public.bookings drop constraint bookings_status_check;
alter table public.bookings add constraint bookings_status_check
  check (status in ('scheduled','working','done','cancelled'));

-- 3) Turns: one row per turn, with the timer and the report ---------------------------------
create table public.turns (
  id uuid primary key default gen_random_uuid(),
  booking_id uuid not null unique references public.bookings(id) on delete cascade,
  car_id uuid not null references public.cars(id) on delete cascade,
  host_id uuid not null references public.profiles(id) on delete cascade,
  day date not null,
  size text,
  status text not null default 'working' check (status in ('working','done','hold')),
  started_at timestamptz not null default now(),
  finished_at timestamptz,
  budget_mins int,            -- what the schedule expected when the timer started
  planned_start int,          -- when the plan said it would start (minutes after midnight)
  actual_mins int,            -- what it really took
  base_mins int,              -- actual minus the extra tasks, used to learn
  flags text[] not null default '{}',
  tasks jsonb not null default '[]',
  charges jsonb not null default '[]',
  fuel text, odo text, gas numeric, wash numeric, paid_with text, parked_at text, notes text,
  timeline jsonb not null default '[]',
  created_at timestamptz not null default now()
);
create index turns_day_idx on public.turns (day);
alter table public.turns enable row level security;

grant select, insert, update on public.turns to authenticated;
create policy "host sees own turns" on public.turns for select to authenticated using (host_id = auth.uid());
create policy "admin sees all turns" on public.turns for select to authenticated using (public.is_admin());
create policy "admin starts turns" on public.turns for insert to authenticated with check (public.is_admin());
create policy "admin updates turns" on public.turns for update to authenticated using (public.is_admin()) with check (public.is_admin());

-- 4) Security tightening found during testing ---------------------------------------------
drop policy "admin changes all bookings" on public.bookings;
create policy "admin changes all bookings" on public.bookings for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
drop policy "admin edits all cars" on public.cars;
create policy "admin edits all cars" on public.cars for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
revoke update on public.cars from authenticated;
grant update (name, plate, size, addr, spot, lockbox, gps, instructions, eyes, updated_at) on public.cars to authenticated;

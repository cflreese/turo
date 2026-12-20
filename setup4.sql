-- REESE CONSULTING LLC: database setup, step 4 (turn photos + private storage). Already applied.
alter table public.turns add column keep boolean not null default false;
create table public.turn_photos (
  id uuid primary key default gen_random_uuid(),
  turn_id uuid not null references public.turns(id) on delete cascade,
  host_id uuid not null references public.profiles(id) on delete cascade,
  path text not null unique,
  tag text not null default 'turn',
  created_at timestamptz not null default now()
);
create index turn_photos_turn_idx on public.turn_photos (turn_id);
alter table public.turn_photos enable row level security;
grant select, insert, delete on public.turn_photos to authenticated;
create policy "host sees own photos" on public.turn_photos for select to authenticated using (host_id = auth.uid());
create policy "admin sees all photos" on public.turn_photos for select to authenticated using (public.is_admin());
create policy "admin adds photos" on public.turn_photos for insert to authenticated with check (public.is_admin());
create policy "admin removes photos" on public.turn_photos for delete to authenticated using (public.is_admin());
create function public.keep_photos(p_turn uuid, p_keep boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not (public.is_admin() or exists (select 1 from public.turns where id = p_turn and host_id = auth.uid())) then
    raise exception 'not allowed';
  end if;
  update public.turns set keep = p_keep where id = p_turn;
end $$;
revoke execute on function public.keep_photos(uuid, boolean) from public, anon;
grant execute on function public.keep_photos(uuid, boolean) to authenticated;
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('turn-photos', 'turn-photos', false, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;
create policy "admin uploads turn photos" on storage.objects for insert to authenticated with check (bucket_id = 'turn-photos' and public.is_admin());
create policy "admin reads turn photos" on storage.objects for select to authenticated using (bucket_id = 'turn-photos' and public.is_admin());
create policy "admin deletes turn photos" on storage.objects for delete to authenticated using (bucket_id = 'turn-photos' and public.is_admin());
create policy "host reads own turn photos" on storage.objects for select to authenticated
  using (bucket_id = 'turn-photos' and exists (select 1 from public.turn_photos p where p.path = name and p.host_id = auth.uid()));

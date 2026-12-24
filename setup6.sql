-- Pre-trip photos (applied to Supabase 2026-12-24). Record only.
alter table public.requests drop constraint requests_kind_check;
alter table public.requests add constraint requests_kind_check check (kind = any (array['shop','runner','photos','special','change','intake','diag','pretrip']));
alter table public.requests add column if not exists trip_day date, add column if not exists trip_min integer, add column if not exists addon_pretrip boolean not null default false;
alter table public.settings add column if not exists price_pretrip numeric not null default 20, add column if not exists pretrip_cars integer not null default 3, add column if not exists price_pretrip_addon numeric not null default 5;
-- Also updated: request_complete (pretrip group pricing and add-on line), _apply_prices and schedule_price_change (now allow price_diag, price_diag_min and the three pre-trip settings). See Supabase migrations pretrip_photos and price_change_new_prices.

-- request_combine / request_combine_propose / request_combine_answer and requests.combine_prop were applied live
-- (see Supabase migrations request_combine, request_combine_propose, request_combine_clear_prop)

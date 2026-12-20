-- Step 5: in-app alerts (already applied through the Supabase connector as "step5_notifications").
-- Table public.notifications (RLS: users see/mark-read their own; admin can insert).
-- Triggers: new/changed/cancelled booking -> alert to admins; turn started/finished/on hold -> alert to the host.
-- The "can't be ready before pick-up" alert is inserted by the admin's browser with a dedupe_key.
-- See the Supabase migration history for the exact SQL.

-- Step 6 (applied via connector): launch hardening
--  * revoked public/anon execute on is_admin, day_slots, keep_photos, recalc_scheduled; revoked rls_auto_enable from all API roles
--  * revoked TRUNCATE/REFERENCES/TRIGGER from anon+authenticated on all public tables; anon has no table access
--  * profiles.terms_at (when a host agreed to terms), update granted to the user
--  * policy "admin adds cars for hosts" (insert, is_admin())

-- Step 7 (applied via connector): invoices
--  tables/columns: invoices, turns.invoice_id, profiles.paused, settings.price_sedan/price_suv/pay_info
--  functions: create_invoice, invoice_credit, invoice_paid, invoice_returned, invoice_void, invoice_reminders (pg_cron daily 14:00 UTC), booking_pause_check trigger

-- Step 8 (applied via connector): requests (shop run, runner, listing photos, special)
--  table requests; settings.price_shop_block/price_mile/price_runner_min/price_photos
--  functions: request_decide, request_complete, request_cancel; triggers requests_before/requests_after; create_invoice now includes completed requests

-- Step 9 (applied via connector): messages (one thread per host), offers (Chance proposes another time), change requests (requests.kind='change', requests.urgent)
--  functions: offer_make, offer_answer; request_decide/request_before updated

-- Step 10 (applied via connector): timer pause (turns.paused_at, turns.paused_secs), known damage (car_damage + alerts)

-- Step 11 (applied via connector): damage-photos private bucket + policies, car_damage.photo_path, day_slots includes accepted shop runs as anonymous fixed blocks

-- Step 12 (applied via connector): richer booking: cars.tasks (+ _due_tasks/due_tasks, compute_mins adds due task minutes), bookings.fuel/heads_up/en_route_at, booking_en_route()

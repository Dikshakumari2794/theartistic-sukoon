-- ============================================================
-- The Artistic Sukoon — Milestone Escrow for Custom Orders
-- Run this in Supabase Dashboard -> SQL Editor -> New query
-- Safe to run multiple times.
--
-- What this does:
--   1. Admin can set a "Quoted Price" on a custom order request.
--   2. Buyer pays that full amount via Razorpay once quoted — the
--      payment is confirmed and shown to the buyer as "safe with
--      the platform" (payment_status = 'Paid').
--   3. As the artist works on it, the admin marks two milestones:
--      - Sketch submitted (50% progress, with a photo the buyer can see)
--      - Final artwork dispatched (100% progress)
--   The buyer sees all of this as a simple progress timeline on
--   my-orders.html, which is what builds their trust that the
--   payment is "held safely" and released in stages.
-- ============================================================

alter table public.custom_orders
    add column if not exists quoted_price numeric;

alter table public.custom_orders
    add column if not exists payment_status text default 'Not Required';
    -- values used: 'Not Required' | 'Awaiting Payment' | 'Paid'

alter table public.custom_orders
    add column if not exists razorpay_order_id text;

alter table public.custom_orders
    add column if not exists razorpay_payment_id text;

alter table public.custom_orders
    add column if not exists sketch_image_path text;

alter table public.custom_orders
    add column if not exists sketch_submitted_at timestamptz;

alter table public.custom_orders
    add column if not exists dispatched_at timestamptz;

-- These new columns are covered by whatever SELECT policy already
-- lets a buyer (matched by email) and the admin read this table —
-- Postgres row-level security does not restrict individual columns,
-- so nothing else needs to change there. The actual payment
-- confirmation is written by the "verify-custom-order-payment" Edge
-- Function using the service role (same pattern as the other
-- payment flows on this site), not by the browser directly.

-- ---------- STORAGE BUCKET: custom-order-sketches (PUBLIC) ----------
-- Admin uploads a progress-sketch photo here for the buyer to see.
insert into storage.buckets (id, name, public, file_size_limit)
values ('custom-order-sketches', 'custom-order-sketches', true, 10485760) -- 10 MB
on conflict (id) do nothing;

drop policy if exists "Public can view custom order sketches" on storage.objects;
drop policy if exists "Admin can upload custom order sketches" on storage.objects;
drop policy if exists "Admin can delete custom order sketches" on storage.objects;

create policy "Public can view custom order sketches"
on storage.objects for select
to anon, authenticated
using (bucket_id = 'custom-order-sketches');

create policy "Admin can upload custom order sketches"
on storage.objects for insert
to authenticated
with check (
    bucket_id = 'custom-order-sketches'
    and exists (select 1 from public.admin_users where user_id = auth.uid())
);

create policy "Admin can delete custom order sketches"
on storage.objects for delete
to authenticated
using (
    bucket_id = 'custom-order-sketches'
    and exists (select 1 from public.admin_users where user_id = auth.uid())
);

-- ============================================================
-- Done. After running this:
-- 1. Deploy the new "verify-custom-order-payment" Edge Function
--    (see edge-functions/verify-custom-order-payment/index.ts)
--    the same way you deployed the others — via Supabase Dashboard
--    -> Edge Functions -> New Function -> paste the code -> Deploy.
--    Give it the SAME environment secrets as your other functions
--    (SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, SUPABASE_ANON_KEY,
--    RAZORPAY_KEY_ID, RAZORPAY_KEY_SECRET).
-- 2. In admin.html -> a custom order -> set a Quoted Price, upload
--    a sketch when ready, and mark it Dispatched when it ships.
-- ============================================================

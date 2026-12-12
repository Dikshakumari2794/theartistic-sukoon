-- ============================================================
-- The Artistic Sukoon — Shiprocket Courier Integration
-- Run this in Supabase Dashboard -> SQL Editor -> New query
-- Safe to run multiple times.
-- ============================================================

alter table public.artwork_orders add column if not exists courier_status text default 'Not Booked';
alter table public.artwork_orders add column if not exists shiprocket_order_id text;
alter table public.artwork_orders add column if not exists shiprocket_shipment_id text;
alter table public.artwork_orders add column if not exists awb_code text;
alter table public.artwork_orders add column if not exists courier_name text;
alter table public.artwork_orders add column if not exists tracking_url text;
alter table public.artwork_orders add column if not exists shipping_pincode text;
alter table public.artwork_orders add column if not exists shipping_city text;
alter table public.artwork_orders add column if not exists shipping_state text;

-- ============================================================
-- After running this, also do the following OUTSIDE SQL:
--
-- 1. In Supabase Dashboard -> Edge Functions -> Secrets, add:
--      SHIPROCKET_EMAIL             (the API user email you created)
--      SHIPROCKET_PASSWORD          (the API user password)
--      SHIPROCKET_PICKUP_LOCATION   (the exact Pickup Address
--                                    nickname shown in Shiprocket,
--                                    e.g. "work" — must match exactly,
--                                    including capitalisation)
--
-- 2. Deploy the new "book-courier-pickup" Edge Function with the
--    same secrets (SUPABASE_URL, SUPABASE_ANON_KEY,
--    SUPABASE_SERVICE_ROLE_KEY) as the other functions already use.
--
-- 3. In admin.html, once an order's status is "Payment Verified",
--    a new "Book Courier Pickup" box appears where you can confirm/
--    edit the pincode, city and state, then click "Book Pickup with
--    Shiprocket". This creates the order inside Shiprocket — you
--    still need to open the Shiprocket dashboard afterwards to pick
--    a courier and schedule the actual pickup (AWB assignment).
-- ============================================================

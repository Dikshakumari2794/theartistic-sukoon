-- Prevents an original (one-of-a-kind) artwork from being sold to two
-- different buyers at the same time.

alter table public.artworks
  add column if not exists is_sold boolean not null default false;

-- verify-razorpay-payment (an Edge Function) needs to read and flip
-- this column using the service-role key once a payment is verified.
grant select, update on public.artworks to service_role;

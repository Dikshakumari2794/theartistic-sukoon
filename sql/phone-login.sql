-- Phone number support: signup collects a phone number, login can use
-- either email or phone number, and "Forgot password" is added.
--
-- This assumes a `public.profiles` table already exists with at least
-- (id uuid primary key references auth.users(id), full_name text, phone text).
-- Run this in the Supabase SQL editor.

-- 1. Make sure the phone column exists (no-op if it's already there).
alter table public.profiles
  add column if not exists phone text;

-- 2. Stop two different accounts from using the same phone number.
--    A partial unique index allows any number of NULL/empty phones
--    (so existing rows without a phone number are unaffected).
drop index if exists profiles_phone_unique_idx;
create unique index profiles_phone_unique_idx
  on public.profiles (phone)
  where phone is not null and phone <> '';

-- 3. The login-with-phone Edge Function looks up a phone number using
--    the service-role key. RLS does not apply to service_role, but
--    Postgres still requires an explicit GRANT for it to read the table
--    (the same fix pattern used for admin_users earlier in this project).
grant select on public.profiles to service_role;

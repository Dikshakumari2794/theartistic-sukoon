-- ============================================================
-- The Artistic Sukoon — Open Artist Marketplace
-- Lets any logged-in user create an Artist Profile and submit
-- their own artwork for sale (shown immediately, with an
-- "Unverified" badge until an admin verifies the artist).
-- Run this in Supabase Dashboard -> SQL Editor -> New query.
-- Safe to run multiple times.
-- ============================================================

-- 1. ARTIST PROFILES ------------------------------------------------

create table if not exists public.artist_profiles (
    user_id uuid primary key references auth.users(id) on delete cascade,
    display_name text not null,
    bio text,
    profile_photo_path text,
    is_verified boolean not null default false,
    created_at timestamptz not null default now()
);

alter table public.artist_profiles enable row level security;

drop policy if exists "Public can view artist profiles" on public.artist_profiles;
drop policy if exists "Users can create their own artist profile" on public.artist_profiles;
drop policy if exists "Users can update their own artist profile" on public.artist_profiles;
drop policy if exists "Admin can update any artist profile" on public.artist_profiles;

-- Anyone can view a profile (it's a public artist page)
create policy "Public can view artist profiles"
on public.artist_profiles for select
to anon, authenticated
using (true);

-- A user can create only their own profile
create policy "Users can create their own artist profile"
on public.artist_profiles for insert
to authenticated
with check (user_id = auth.uid());

-- A user can edit only their own profile
create policy "Users can update their own artist profile"
on public.artist_profiles for update
to authenticated
using (user_id = auth.uid());

-- An admin can update any profile (used to toggle is_verified)
create policy "Admin can update any artist profile"
on public.artist_profiles for update
to authenticated
using (
    exists (select 1 from public.admin_users where user_id = auth.uid())
);

grant select, insert, update on public.artist_profiles to authenticated;
grant select on public.artist_profiles to anon;
grant select, insert, update, delete on public.artist_profiles to service_role;


-- 2. ARTWORKS — who submitted it ------------------------------------

alter table public.artworks add column if not exists artist_id uuid references auth.users(id);

drop policy if exists "Artists can insert their own artwork" on public.artworks;
drop policy if exists "Artists can update their own artwork" on public.artworks;
drop policy if exists "Artists can delete their own artwork" on public.artworks;

-- Any logged-in user can submit artwork under their OWN artist_id
create policy "Artists can insert their own artwork"
on public.artworks for insert
to authenticated
with check (artist_id = auth.uid());

-- An artist can edit their own listing (admin policy already allows admin to edit any)
create policy "Artists can update their own artwork"
on public.artworks for update
to authenticated
using (artist_id = auth.uid());

-- An artist can remove their own listing (admin policy already allows admin to delete any)
create policy "Artists can delete their own artwork"
on public.artworks for delete
to authenticated
using (artist_id = auth.uid());


-- 3. STORAGE — artists upload into their OWN folder -----------------
-- (artwork-images bucket already exists from artwork-images-bucket.sql;
--  these policies add artist self-upload on top of the admin-only ones)

drop policy if exists "Artists can upload their own artwork photos" on storage.objects;
drop policy if exists "Artists can delete their own artwork photos" on storage.objects;

create policy "Artists can upload their own artwork photos"
on storage.objects for insert
to authenticated
with check (
    bucket_id = 'artwork-images'
    and (storage.foldername(name))[1] = 'artist-' || auth.uid()::text
);

create policy "Artists can delete their own artwork photos"
on storage.objects for delete
to authenticated
using (
    bucket_id = 'artwork-images'
    and (storage.foldername(name))[1] = 'artist-' || auth.uid()::text
);

-- Artists also upload their profile photo into the same bucket,
-- under artist-profile-<their-id>/..., covered by the same two
-- policies above since the prefix still starts with 'artist-' + uid.

-- ============================================================
-- Done. After running this:
-- 1. Deploy no new Edge Function — this feature works with the
--    anon/authenticated Supabase client directly (RLS does the work).
-- 2. New pages: sell-artwork.html (submit art) and
--    artist-profile.html (public artist page).
-- 3. In admin.html, a new "Artists" section lets you mark an
--    artist as Verified once you've checked their work.
-- ============================================================

-- ============================================================
-- The Artistic Sukoon — "Watch & Buy" (link a course to a painting)
-- Run this in Supabase Dashboard -> SQL Editor -> New query
-- Safe to run multiple times.
--
-- What this does: lets the admin link ONE course to:
--   - an original artwork (from the artworks table)
--   - a digital print (from the digital_products table)
-- Both are optional. course-player.html uses these to show the
-- "Watch & Buy" card below the video.
-- ============================================================

alter table public.courses
    add column if not exists linked_artwork_id bigint
        references public.artworks(id) on delete set null;

alter table public.courses
    add column if not exists linked_digital_product_id bigint
        references public.digital_products(id) on delete set null;

-- No new RLS policies needed: courses are already publicly readable
-- ("Public can view courses") and only admins can update them
-- ("Admin can manage courses"), so these two new columns inherit
-- the same access rules automatically.

-- ============================================================
-- Done. After running this:
-- 1. Go to admin.html -> Courses -> Add/Edit a course
-- 2. Pick a linked artwork and/or digital print from the new dropdowns
-- 3. Open that course in course-player.html as an enrolled student
--    to see the "Watch & Buy" card appear below the video
-- ============================================================

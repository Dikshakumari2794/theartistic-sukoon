-- ============================================================
-- The Artistic Sukoon — "Verified Student Artist" badge
-- Run this in Supabase Dashboard -> SQL Editor -> New query
-- Safe to run multiple times.
--
-- What this does: lets a logged-in student tick off each lesson of
-- a course they're enrolled in as "completed". When every lesson of
-- at least one enrolled course is ticked, they've earned the
-- "Verified Student Artist" badge (shown on the Home dashboard,
-- course-player.html, and profile.html).
-- ============================================================

create table if not exists public.course_lesson_progress (
    id bigint generated always as identity primary key,
    user_id uuid not null,
    course_id bigint not null references public.courses(id) on delete cascade,
    video_id bigint not null references public.course_videos(id) on delete cascade,
    completed_at timestamptz default now(),
    unique (user_id, video_id)
);

alter table public.course_lesson_progress enable row level security;

drop policy if exists "Student can view own lesson progress" on public.course_lesson_progress;
drop policy if exists "Student can mark own lesson progress" on public.course_lesson_progress;
drop policy if exists "Student can unmark own lesson progress" on public.course_lesson_progress;
drop policy if exists "Admin can view all lesson progress" on public.course_lesson_progress;

create policy "Student can view own lesson progress"
on public.course_lesson_progress for select
to authenticated
using (user_id = auth.uid());

create policy "Student can mark own lesson progress"
on public.course_lesson_progress for insert
to authenticated
with check (user_id = auth.uid());

create policy "Student can unmark own lesson progress"
on public.course_lesson_progress for delete
to authenticated
using (user_id = auth.uid());

create policy "Admin can view all lesson progress"
on public.course_lesson_progress for select
to authenticated
using (exists (select 1 from public.admin_users where user_id = auth.uid()));

grant select, insert, delete on public.course_lesson_progress to authenticated;
grant select, insert, update, delete on public.course_lesson_progress to service_role;
grant usage, select on all sequences in schema public to authenticated, service_role;

-- ============================================================
-- Done. No manual admin step needed after this — the badge is
-- earned automatically the moment a student finishes every lesson
-- of any one enrolled course.
-- ============================================================

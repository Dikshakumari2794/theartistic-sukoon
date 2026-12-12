-- ============================================================
-- Fix: service_role (used by Edge Functions) could not read
-- admin_users, causing "permission denied for table admin_users"
-- when book-courier-pickup tried to verify the caller is an admin.
-- Run this once in Supabase Dashboard -> SQL Editor -> New query.
-- ============================================================

grant select, insert, update, delete on public.admin_users to service_role;

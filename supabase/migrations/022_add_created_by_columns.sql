-- HADI SMS: 022 — add missing created_by columns the app reads.
--
-- Bug (2026-12-08, reported by Noor with screenshot): Classes screen
-- fails with "column classes.created_by does not exist" (Postgres 42703).
-- class_screen.dart selects created_by, but no migration ever added that
-- column to public.classes. main_wrapper.dart also falls back to
-- schools.created_by, which never existed either (that query is inside
-- try/catch, so login still worked via profiles.school_id).
--
-- Fix is additive only (ADD COLUMN IF NOT EXISTS) and safe to re-run.
-- RLS policies on classes use school_id + profiles, not created_by,
-- so no policy change is needed. No app rebuild is needed: the
-- existing APK works as soon as the column exists.
-- Backfill uses each school's principal_id so existing rows get a value.

alter table public.classes
  add column if not exists created_by uuid references auth.users(id) on delete set null;

alter table public.schools
  add column if not exists created_by uuid references auth.users(id) on delete set null;

update public.schools
  set created_by = principal_id
  where created_by is null and principal_id is not null;

update public.classes c
  set created_by = s.principal_id
  from public.schools s
  where c.school_id = s.id
    and c.created_by is null
    and s.principal_id is not null;

-- HADI SMS: 018 — fix infinite recursion in profiles RLS policy.
--
-- BUG (found 2026-11-29 by the school-isolation test): policy
-- "profiles_school_admin_read" from 007_phase3_school_crud.sql subqueries
-- public.profiles inside a policy ON public.profiles itself. Postgres
-- raises 42P17 "infinite recursion detected in policy for relation
-- profiles", so every authenticated read/write that touches profiles,
-- schools or students fails — including normal app login data access.
--
-- FIX: recreate the same policy (own profile, or same-school profiles for
-- principal/staff/school_admin) using only security-definer helpers that
-- already exist live: public.get_my_school_id() (000_foundation.sql) and
-- private.is_school_admin() (000_foundation.sql, already used by the
-- policies in 012_school_work_phase_1.sql). Security-definer helpers read
-- profiles without re-entering this policy, so the recursion is gone.
-- The role gate from 007 is preserved (principal/staff, plus school_admin
-- which private.is_school_admin() also covers).
--
-- STATUS: APPLIED 2026-11-30 via Supabase dashboard SQL Editor (project
-- hadi-sms, ref tfntmrkvtrbxsxrzahoy) on Noor's go-ahead, together with
-- missing grants: grant select, insert, update, delete on all tables in
-- schema public to authenticated; grant usage, select on all sequences
-- in schema public to authenticated; (profiles had no grant at all —
-- 014's grant list omitted it, so reads failed 403 after the recursion
-- fix until grants were added).
-- School-isolation test PASSED 2026-11-30 with the two test accounts
-- (hadijadoon39+schoola@gmail.com / hadijadoon39+schoolb@gmail.com):
-- School A cannot see School B's students and vice versa; cross-insert
-- blocked by RLS (403).
-- NEVER apply 013_bank_accounts.sql (skipped by design).

drop policy if exists "profiles_school_admin_read" on public.profiles;
create policy "profiles_school_admin_read"
on public.profiles
for select to authenticated
using (
  id = auth.uid()
  or (
    school_id = public.get_my_school_id()
    and (select private.is_school_admin())
  )
);
